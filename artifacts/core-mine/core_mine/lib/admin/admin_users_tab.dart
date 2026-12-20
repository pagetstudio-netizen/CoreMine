import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';
import 'admin_user_id.dart';
import 'admin_user_profile_sheet.dart';

class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  static const _roles = ['user', 'promoter', 'admin'];
  final TextEditingController _searchController = TextEditingController();
  final Map<String, Future<List<Map<String, dynamic>>>> _userFutures = {};
  Timer? _searchTimer;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _reloadUsers();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadUsers(String role) async {
    final search = _searchController.text.trim();
    final result = await SupaFlow.client.rpc(
      'admin_list_users',
      params: {
        'p_role': role,
        'p_search': search.isEmpty ? null : search,
      },
    );
    if (result is! List) {
      throw StateError('Invalid user list response');
    }
    return result
        .map((entry) => Map<String, dynamic>.from(entry as Map))
        .toList();
  }

  void _reloadUsers() {
    if (!mounted) return;
    setState(() {
      for (final role in _roles) {
        _userFutures[role] = _loadUsers(role);
      }
    });
  }

  void _onSearchChanged(String _) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), _reloadUsers);
  }

  String _amount(dynamic value) {
    final number = (value as num?)?.toDouble() ?? 0;
    return '${number.toStringAsFixed(number == number.roundToDouble() ? 0 : 2)} F';
  }

  String _roleName(String role) => switch (role) {
        'admin' => 'Administrateur',
        'promoter' => 'Promoteur',
        _ => 'Utilisateur',
      };

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  Future<void> _runAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action();
      _reloadUsers();
      widget.onChanged();
      _message(successMessage);
    } catch (_) {
      _message('Action impossible. Actualise la liste et réessaie.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _changeRole(Map<String, dynamic> user) async {
    var selectedRole = user['role'] as String? ?? 'user';
    final pinController = TextEditingController();
    String? pinError;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Modifier le rôle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedRole,
                decoration: const InputDecoration(
                  labelText: 'Rôle',
                  border: OutlineInputBorder(),
                ),
                items: _roles
                    .map(
                      (role) => DropdownMenuItem(
                        value: role,
                        child: Text(_roleName(role)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() {
                      selectedRole = value;
                      pinError = null;
                    });
                  }
                },
              ),
              if (selectedRole == 'admin') ...[
                const SizedBox(height: 14),
                TextField(
                  controller: pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: 'Code PIN administrateur (6 chiffres)',
                    hintText: 'Ex. 123456',
                    errorText: pinError,
                    border: const OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                final pin = pinController.text.trim();
                if (selectedRole == 'admin' &&
                    !RegExp(r'^\d{6}$').hasMatch(pin)) {
                  setDialogState(() {
                    pinError = 'Saisissez exactement 6 chiffres.';
                  });
                  return;
                }
                Navigator.pop(dialogContext, {
                  'role': selectedRole,
                  'pin': pin,
                });
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    pinController.dispose();
    if (result == null) return;
    final nextRole = result['role'] ?? 'user';
    final nextPin = result['pin'] ?? '';
    if (nextRole == user['role'] && nextRole != 'admin') return;

    await _runAction(
      () async => SupaFlow.client.rpc(
        'admin_change_user_role',
        params: {
          'p_user_id': user['id'],
          'p_role': nextRole,
          if (nextRole == 'admin') 'p_admin_pin': nextPin,
        },
      ),
      nextRole == 'admin'
          ? 'Administrateur nommé avec son code PIN à 6 chiffres.'
          : 'Rôle modifié.',
    );
  }

  Future<void> _adjustBalance(Map<String, dynamic> user) async {
    final deltaController = TextEditingController();
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Modifier le solde'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Solde actuel : ${_amount(user['solde'])}'),
                const SizedBox(height: 12),
                TextField(
                  controller: deltaController,
                  keyboardType: const TextInputType.numberWithOptions(
                      signed: true, decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Ajustement (ex. 500 ou -250)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Motif obligatoire',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Appliquer'),
              ),
            ],
          ),
        ) ??
        false;
    final delta = double.tryParse(
      deltaController.text.trim().replaceAll(',', '.'),
    );
    final reason = reasonController.text.trim();
    deltaController.dispose();
    reasonController.dispose();
    if (!confirmed) return;
    if (delta == null || delta == 0 || reason.isEmpty) {
      _message('Saisis un ajustement non nul et un motif.');
      return;
    }

    await _runAction(
      () async => SupaFlow.client.rpc(
        'admin_adjust_user_balance',
        params: {
          'p_user_id': user['id'],
          'p_delta': delta,
          'p_reason': reason,
        },
      ),
      'Solde modifié. L’ajustement positif est inclus dans revenu_auj.',
    );
  }

  Future<void> _assignProduct(Map<String, dynamic> user) async {
    try {
      final products = await ProduitsTable().queryRows(
        queryFn: (query) =>
            query.eq('disponibilite', true).order('montant', ascending: true),
      );
      if (!mounted) return;
      if (products.isEmpty) {
        _message('Aucun produit disponible.');
        return;
      }

      final selectedId = await showDialog<int>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Attribuer un produit sans débit'),
          children: products
              .map(
                (product) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogContext, product.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${product.nomProduits ?? 'Produit'} · ${product.montant ?? 0} F',
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      );
      if (selectedId == null) return;

      await _runAction(
        () async => SupaFlow.client.rpc(
          'admin_assign_product',
          params: {'p_user_id': user['id'], 'p_product_id': selectedId},
        ),
        'Produit attribué.',
      );
    } catch (_) {
      _message('Impossible de charger les produits disponibles.');
    }
  }

  Future<List<Map<String, dynamic>>> _loadUserProducts(String userId) async {
    final result = await SupaFlow.client.rpc(
      'admin_list_user_products',
      params: {'p_user_id': userId},
    );
    if (result is! List) {
      throw StateError('Invalid user products response');
    }
    return result
        .map((entry) => Map<String, dynamic>.from(entry as Map))
        .toList();
  }

  Future<bool> _removeUserProduct(
    Map<String, dynamic> user,
    Map<String, dynamic> product,
  ) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.remove_circle_outline, color: adminTeal),
            title: const Text('Retirer ce produit ?'),
            content: Text(
              '« ${product['nom'] ?? 'Produit'} » sera retiré du compte. '
              'Ses revenus futurs s’arrêteront et tout revenu arrivé à '
              'échéance mais non collecté sera perdu. Le montant de '
              '${_amount(product['montant'])} ne sera pas remboursé ; les '
              'revenus déjà versés ne seront pas repris.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB54745),
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Retirer le produit'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return false;

    final positionNum = (product['num'] as num?)?.toInt();
    if (positionNum == null) {
      _message('Ce produit ne peut pas être identifié.');
      return false;
    }

    await _runAction(
      () async => SupaFlow.client.rpc(
        'admin_remove_user_product',
        params: {
          'p_user_id': user['id'],
          'p_position_num': positionNum,
        },
      ),
      'Produit retiré. Aucun remboursement n’a été effectué.',
    );
    return true;
  }

  Future<void> _manageProducts(Map<String, dynamic> user) async {
    final userId = user['id']?.toString() ?? '';
    if (userId.isEmpty) {
      _message('Impossible d’identifier cet utilisateur.');
      return;
    }

    var productsFuture = _loadUserProducts(userId);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: adminCanvas,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final height = MediaQuery.sizeOf(context).height * 0.84;
          return SizedBox(
            height: height,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Produits de l’utilisateur',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color: adminInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              (user['email'] as String?)?.isNotEmpty == true
                                  ? user['email'] as String
                                  : 'Compte utilisateur',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: adminMuted),
                            ),
                            AdminUserId(
                              userId: userId,
                              onOpen: () =>
                                  showAdminUserProfile(sheetContext, userId),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: _working
                            ? null
                            : () async {
                                await _assignProduct(user);
                                if (sheetContext.mounted) {
                                  setSheetState(() {
                                    productsFuture = _loadUserProducts(userId);
                                  });
                                }
                              },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Attribuer'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: adminBorder),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: productsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return AdminEmptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Produits indisponibles',
                          message: 'Vérifiez la connexion puis réessayez.',
                          action: OutlinedButton.icon(
                            onPressed: () => setSheetState(() {
                              productsFuture = _loadUserProducts(userId);
                            }),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Réessayer'),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }

                      final products = snapshot.data!;
                      if (products.isEmpty) {
                        return AdminEmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'Aucun produit sur ce compte',
                          message:
                              'Attribuez un produit pour le voir apparaître ici.',
                          action: FilledButton.icon(
                            onPressed: _working
                                ? null
                                : () async {
                                    await _assignProduct(user);
                                    if (sheetContext.mounted) {
                                      setSheetState(() {
                                        productsFuture =
                                            _loadUserProducts(userId);
                                      });
                                    }
                                  },
                            icon: const Icon(Icons.add),
                            label: const Text('Attribuer un produit'),
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                        itemCount: products.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final product = products[index];
                          final expiresAt =
                              DateTime.tryParse('${product['expires_at']}');
                          final canCollect = expiresAt != null &&
                              !expiresAt.isAfter(DateTime.now());
                          final remaining = (product['temps'] as num?)?.toInt();
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: adminMint,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.memory_outlined,
                                      color: adminTeal,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product['nom']
                                                      ?.toString()
                                                      .isNotEmpty ==
                                                  true
                                              ? product['nom'].toString()
                                              : 'Produit sans nom',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                color: adminInk,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 7,
                                          children: [
                                            AdminBadge(
                                              label:
                                                  'Montant : ${_amount(product['montant'])}',
                                              color: adminTeal,
                                              icon: Icons
                                                  .account_balance_wallet_outlined,
                                            ),
                                            AdminBadge(
                                              label:
                                                  'Revenu : ${_amount(product['revenu'])}',
                                              color: const Color(0xFF9B702D),
                                              icon: Icons.trending_up,
                                            ),
                                          ],
                                        ),
                                        if (remaining != null) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            '$remaining période${remaining > 1 ? 's' : ''} restante${remaining > 1 ? 's' : ''}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(color: adminMuted),
                                          ),
                                        ],
                                        if (canCollect) ...[
                                          const SizedBox(height: 8),
                                          const AdminBadge(
                                            label: 'Revenu disponible',
                                            color: Color(0xFF24744D),
                                            icon: Icons.check_circle_outline,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: 'Retirer ce produit',
                                    onPressed: _working
                                        ? null
                                        : () async {
                                            final removed =
                                                await _removeUserProduct(
                                                    user, product);
                                            if (removed &&
                                                sheetContext.mounted) {
                                              setSheetState(() {
                                                productsFuture =
                                                    _loadUserProducts(userId);
                                              });
                                            }
                                          },
                                    style: IconButton.styleFrom(
                                      foregroundColor: const Color(0xFFB54745),
                                    ),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleBan(Map<String, dynamic> user) async {
    final banned = user['is_banned'] == true;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(banned ? 'Débannir le compte' : 'Bannir le compte'),
            content: Text(
              banned
                  ? 'L’utilisateur pourra se reconnecter après cette action.'
                  : 'L’utilisateur ne pourra plus ouvrir de nouvelle session.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(banned ? 'Débannir' : 'Bannir'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    await _runAction(
      () async => SupaFlow.client.rpc(
        'admin_set_user_banned',
        params: {'p_user_id': user['id'], 'p_banned': !banned},
      ),
      banned ? 'Compte débanni.' : 'Compte banni.',
    );
  }

  Future<void> _changePassword(Map<String, dynamic> user) async {
    final passwordController = TextEditingController();
    final confirmationController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    try {
      final password = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          var obscurePassword = true;
          return StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Modifier le mot de passe'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      maxLength: 72,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Nouveau mot de passe',
                        suffixIcon: IconButton(
                          onPressed: () => setDialogState(
                            () => obscurePassword = !obscurePassword,
                          ),
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        final password = value ?? '';
                        if (password.length < 8) {
                          return 'Saisis au moins 8 caractères.';
                        }
                        if (password.length > 72 ||
                            utf8.encode(password).length > 72) {
                          return 'Le mot de passe ne peut pas dépasser 72 octets.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: confirmationController,
                      obscureText: obscurePassword,
                      maxLength: 72,
                      decoration: const InputDecoration(
                        labelText: 'Confirmer le mot de passe',
                      ),
                      validator: (value) => value != passwordController.text
                          ? 'Les mots de passe ne correspondent pas.'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Les sessions existantes de cet utilisateur seront fermées.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () {
                    if (formKey.currentState?.validate() ?? false) {
                      Navigator.pop(dialogContext, passwordController.text);
                    }
                  },
                  child: const Text('Enregistrer'),
                ),
              ],
            ),
          );
        },
      );
      if (password == null) return;

      await _runAction(
        () async => SupaFlow.client.rpc(
          'admin_set_user_password',
          params: {'p_user_id': user['id'], 'p_password': password},
        ),
        'Mot de passe modifié. Les sessions existantes ont été fermées.',
      );
    } finally {
      passwordController.dispose();
      confirmationController.dispose();
    }
  }

  Future<void> _toggleWithdrawalBlocked(Map<String, dynamic> user) async {
    final blocked = user['withdrawal_blocked'] == true;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(
              blocked
                  ? 'Débloquer les retraits de cet utilisateur'
                  : 'Bloquer les retraits de cet utilisateur',
            ),
            content: Text(
              blocked
                  ? 'Cet utilisateur pourra à nouveau demander des retraits.'
                  : 'L’utilisateur recevra un message indiquant que son retrait a été bloqué et l’invitant à contacter le support client.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(blocked ? 'Débloquer' : 'Bloquer le retrait'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    await _runAction(
      () async => SupaFlow.client.rpc(
        'admin_set_withdrawal_blocked',
        params: {'p_user_id': user['id'], 'p_blocked': !blocked},
      ),
      blocked ? 'Retraits débloqués.' : 'Retraits bloqués pour ce compte.',
    );
  }

  Future<void> _toggleRequireReferral(Map<String, dynamic> user) async {
    final required = user['require_referral_for_withdrawal'] == true;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(
              required
                  ? 'Désactiver « Inviter un ami »'
                  : 'Activer « Inviter un ami »',
            ),
            content: Text(
              required
                  ? 'Cet utilisateur n’aura plus besoin d’un filleul investisseur pour retirer.'
                  : 'L’utilisateur devra inviter au moins une personne ayant effectué un dépôt validé et acheté un produit avant de pouvoir retirer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(required ? 'Désactiver' : 'Activer'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    await _runAction(
      () async => SupaFlow.client.rpc(
        'admin_set_require_referral',
        params: {'p_user_id': user['id'], 'p_required': !required},
      ),
      required
          ? 'Condition « Inviter un ami » désactivée.'
          : 'Condition « Inviter un ami » activée.',
    );
  }

  Future<void> _showPromoterTeam(Map<String, dynamic> user) async {
    final promoterId = user['id']?.toString() ?? '';
    if (promoterId.isEmpty) return;
    final searchController = TextEditingController();
    var levelFilter = 'all'; // all, lv1, lv2, investors

    Future<Map<String, dynamic>> loadTeam([String? search]) async {
      final result = await SupaFlow.client.rpc(
        'admin_promoter_team',
        params: {
          'p_promoter_id': promoterId,
          'p_search': search == null || search.trim().isEmpty
              ? null
              : search.trim(),
        },
      );
      return Map<String, dynamic>.from(result as Map);
    }

    var teamFuture = loadTeam();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: adminCanvas,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.88,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Équipe (${user['account_phone'] ?? user['telephone'] ?? 'Compte'})',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color: adminInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Niveau 1 et Niveau 2 · Investisseurs & commissions',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: adminMuted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TextField(
                    controller: searchController,
                    onSubmitted: (value) => setSheetState(() {
                      teamFuture = loadTeam(value);
                    }),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Rechercher par numéro, code ou ID…',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: () => setSheetState(() {
                          teamFuture = loadTeam(searchController.text);
                        }),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in const [
                          ('all', 'Tous'),
                          ('lv1', 'Niveau 1'),
                          ('lv2', 'Niveau 2'),
                          ('investors', 'Investisseurs'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(entry.$2),
                              selected: levelFilter == entry.$1,
                              onSelected: (_) =>
                                  setSheetState(() => levelFilter = entry.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: adminBorder),
                Expanded(
                  child: FutureBuilder<Map<String, dynamic>>(
                    future: teamFuture,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const AdminEmptyState(
                          icon: Icons.error_outline,
                          title: 'Équipe indisponible',
                          message: 'Impossible de charger les données de l’équipe.',
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final data = snapshot.data!;
                      final promoter = Map<String, dynamic>.from(
                        (data['promoter'] as Map?) ?? const {},
                      );
                      final summary = Map<String, dynamic>.from(
                        (data['summary'] as Map?) ?? const {},
                      );
                      final allMembers = ((data['members'] as List?) ?? const [])
                          .whereType<Map>()
                          .map((e) => Map<String, dynamic>.from(e))
                          .toList();
                      final filtered = allMembers.where((m) {
                        final lvl = (m['niveau'] as num?)?.toInt() ?? 0;
                        final invested = m['has_purchased_product'] == true ||
                            ((m['valeur_produits'] as num?)?.toDouble() ?? 0) >
                                0;
                        if (levelFilter == 'lv1') return lvl == 1;
                        if (levelFilter == 'lv2') return lvl == 2;
                        if (levelFilter == 'investors') return invested;
                        return true;
                      }).toList();

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              AdminBadge(
                                label:
                                    'Niv. 1 : ${summary['team_lv1_count'] ?? 0}',
                                color: adminTeal,
                              ),
                              AdminBadge(
                                label:
                                    'Niv. 2 : ${summary['team_lv2_count'] ?? 0}',
                                color: adminTeal,
                              ),
                              AdminBadge(
                                label:
                                    'Investisseurs : ${summary['investors_count'] ?? 0}',
                                color: const Color(0xFF24744D),
                              ),
                              AdminBadge(
                                label:
                                    'Investi : ${_amount(summary['team_total_investment'])}',
                                color: const Color(0xFF80611E),
                              ),
                              AdminBadge(
                                label:
                                    'Dépôts équipe : ${_amount(summary['team_total_deposits'])}',
                                color: const Color(0xFF80611E),
                              ),
                              AdminBadge(
                                label:
                                    'Commissions : ${_amount(promoter['total_commissions'])}',
                                color: const Color(0xFF24744D),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (filtered.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(
                                child: Text('Aucun membre pour ce filtre.'),
                              ),
                            )
                          else
                            for (final member in filtered)
                              Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              member['account_phone']
                                                      ?.toString() ??
                                                  member['telephone']
                                                      ?.toString() ??
                                                  'Compte',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: adminInk,
                                              ),
                                            ),
                                          ),
                                          AdminBadge(
                                            label:
                                                'Niveau ${member['niveau'] ?? '?'}',
                                            color: adminTeal,
                                          ),
                                          if (member['has_purchased_product'] ==
                                              true) ...[
                                            const SizedBox(width: 6),
                                            const AdminBadge(
                                              label: 'Investisseur',
                                              color: Color(0xFF24744D),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Code : ${member['code_invitation'] ?? '—'} · Dépôts : ${_amount(member['tt_recharge'])} · Produits : ${_amount(member['valeur_produits'])} (${member['products_count'] ?? 0})',
                                        style: const TextStyle(
                                          color: adminMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    searchController.dispose();
  }

  Future<void> _bulkCreditAccounts() async {
    List<ProduitsRow> products = const [];
    try {
      products = await ProduitsTable().queryRows(
        queryFn: (q) =>
            q.eq('disponibilite', true).order('montant', ascending: true),
      );
    } catch (_) {}
    if (!mounted) return;

    final phonesController = TextEditingController();
    final amountController = TextEditingController(text: '0');
    final reasonController = TextEditingController();
    var selectedRole = 'keep';
    int? selectedProductId;

    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Crédit et attribution en masse'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: phonesController,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText:
                            'Numéros de compte (un par ligne ou séparés par virgule)',
                        border: OutlineInputBorder(),
                        hintText: '90123456\n0197001122',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Montant à créditer (FCFA, 0 si aucun)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonController,
                      maxLength: 300,
                      decoration: const InputDecoration(
                        labelText: 'Motif obligatoire',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Rôle à appliquer',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'keep',
                          child: Text('Conserver le rôle actuel'),
                        ),
                        DropdownMenuItem(
                          value: 'user',
                          child: Text('Utilisateur'),
                        ),
                        DropdownMenuItem(
                          value: 'promoter',
                          child: Text('Promoteur'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedRole = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      value: selectedProductId,
                      decoration: const InputDecoration(
                        labelText: 'Produit offert (optionnel, sans commission)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Aucun produit'),
                        ),
                        ...products.map(
                          (p) => DropdownMenuItem<int?>(
                            value: p.id,
                            child: Text(
                              '${p.nomProduits ?? 'Produit'} · ${p.montant ?? 0} F',
                            ),
                          ),
                        ),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => selectedProductId = value),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Exécuter'),
                ),
              ],
            ),
          ),
        ) ??
        false;

    final rawPhones = phonesController.text
        .split(RegExp(r'[\s,;]+'))
        .map((e) => e.replaceAll(RegExp(r'[^0-9]'), '').trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final amountValue =
        double.tryParse(amountController.text.trim().replaceAll(',', '.')) ?? 0;
    final reason = reasonController.text.trim();
    phonesController.dispose();
    amountController.dispose();
    reasonController.dispose();

    if (!confirmed) return;
    if (rawPhones.isEmpty || reason.isEmpty) {
      _message('Saisis au moins un numéro de compte et un motif.');
      return;
    }

    if (_working) return;
    setState(() => _working = true);
    try {
      final result = await SupaFlow.client.rpc(
        'admin_bulk_credit_accounts',
        params: {
          'p_phones': rawPhones,
          'p_amount': amountValue,
          'p_reason': reason,
          'p_role': selectedRole,
          'p_product_id': selectedProductId,
        },
      );
      _reloadUsers();
      widget.onChanged();
      final count = (result is Map ? result['processed_count'] : null) ??
          rawPhones.length;
      _message('Opération en masse réussie sur $count compte(s).');
    } catch (error) {
      final text = error.toString();
      if (text.contains('users_not_found:')) {
        final missing = text.split('users_not_found:').last.split('"').first;
        _message('Compte(s) introuvable(s) : $missing');
      } else {
        _message('Impossible d’exécuter le crédit en masse.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _accountMetric({
    required String title,
    required String value,
    required IconData icon,
  }) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: adminCanvas,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: adminTeal),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: adminMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: adminInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _userCard(Map<String, dynamic> user) {
    final id = user['id']?.toString() ?? '';
    final isSelf = id == SupaFlow.client.auth.currentUser?.id;
    final role = user['role'] as String? ?? 'user';
    final banned = user['is_banned'] == true;
    final withdrawalBlocked = user['withdrawal_blocked'] == true;
    final requireReferral = user['require_referral_for_withdrawal'] == true;
    final accountPhone = (user['account_phone'] as String?)?.trim();
    final telephone = (user['telephone'] as String?)?.trim();
    final invitationCode = (user['code_invitation'] as String?)?.trim();
    final sponsorCode = (user['code_parrain'] as String?)?.trim();
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showAdminUserProfile(context, id),
        child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth < 560 ? 2 : 3;
          final metricWidth =
              (constraints.maxWidth - 32 - (columns - 1) * 8) / columns;
          final displayPhone = accountPhone?.isNotEmpty == true
              ? accountPhone!
              : telephone?.isNotEmpty == true
                  ? telephone!
                  : 'Compte utilisateur';
          final avatarLetter = displayPhone.isNotEmpty
              ? displayPhone.substring(0, 1).toUpperCase()
              : '?';

          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: adminMint,
                      foregroundColor: adminTeal,
                      child: Text(
                        avatarLetter,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayPhone,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: adminInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            if (invitationCode?.isNotEmpty == true ||
                                sponsorCode?.isNotEmpty == true) ...[
                              const SizedBox(height: 3),
                              Text(
                                'Code : ${invitationCode ?? '—'} · Parrain : ${sponsorCode?.isNotEmpty == true ? sponsorCode : 'Aucun'}',
                                style: const TextStyle(
                                  color: adminMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            AdminUserId(
                              userId: id,
                              onOpen: () => showAdminUserProfile(context, id),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: [
                        AdminBadge(
                          label: banned ? 'Banni' : _roleName(role),
                          color: banned
                              ? const Color(0xFFB54745)
                              : role == 'admin' || role == 'promoter'
                                  ? const Color(0xFF80611E)
                                  : adminTeal,
                          icon: banned
                              ? Icons.block
                              : role == 'admin'
                                  ? Icons.admin_panel_settings_outlined
                                  : role == 'promoter'
                                      ? Icons.campaign_outlined
                                      : Icons.person_outline,
                        ),
                        if (withdrawalBlocked)
                          const AdminBadge(
                            label: 'Retrait bloqué',
                            color: Color(0xFFB54745),
                            icon: Icons.money_off,
                          ),
                        if (requireReferral)
                          const AdminBadge(
                            label: 'Inviter un ami',
                            color: Color(0xFF9B702D),
                            icon: Icons.group_add_outlined,
                          ),
                      ],
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 15),
                  child: Divider(height: 1, color: adminBorder),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: metricWidth,
                      child: _accountMetric(
                        title: 'Solde',
                        value: _amount(user['solde']),
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                    ),
                    SizedBox(
                      width: metricWidth,
                      child: _accountMetric(
                        title: 'Revenu du jour',
                        value: _amount(user['revenu_auj']),
                        icon: Icons.trending_up,
                      ),
                    ),
                    SizedBox(
                      width: metricWidth,
                      child: _accountMetric(
                        title: 'Dépôts cumulés',
                        value: _amount(user['tt_recharge']),
                        icon: Icons.south_west,
                      ),
                    ),
                    SizedBox(
                      width: metricWidth,
                      child: _accountMetric(
                        title: 'Retraits cumulés',
                        value: _amount(user['tt_retrait']),
                        icon: Icons.north_east,
                      ),
                    ),
                    SizedBox(
                      width: metricWidth,
                      child: _accountMetric(
                        title: 'Revenus cumulés',
                        value: _amount(user['tt_revenu']),
                        icon: Icons.insights_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Actions sur le compte',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: adminMuted,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => showAdminUserProfile(context, id),
                      icon: const Icon(Icons.person_outline, size: 18),
                      label: const Text('Voir le profil'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showPromoterTeam(user),
                      icon: const Icon(Icons.groups_outlined, size: 18),
                      label: const Text('Équipe'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working || isSelf
                          ? null
                          : () => _changeRole(user),
                      icon: const Icon(Icons.badge_outlined, size: 18),
                      label: const Text('Rôle'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working ? null : () => _adjustBalance(user),
                      icon: const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18,
                      ),
                      label: const Text('Solde'),
                    ),
                    FilledButton.icon(
                      onPressed: _working ? null : () => _assignProduct(user),
                      icon: const Icon(Icons.add_box_outlined, size: 18),
                      label: const Text('Attribuer un produit'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working ? null : () => _manageProducts(user),
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: const Text('Gérer les produits'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working || isSelf
                          ? null
                          : () => _toggleWithdrawalBlocked(user),
                      icon: Icon(
                        withdrawalBlocked
                            ? Icons.check_circle_outline
                            : Icons.money_off,
                        size: 18,
                      ),
                      label: Text(
                        withdrawalBlocked
                            ? 'Débloquer retrait'
                            : 'Bloquer retrait',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working || isSelf
                          ? null
                          : () => _toggleRequireReferral(user),
                      icon: const Icon(Icons.group_add_outlined, size: 18),
                      label: Text(
                        requireReferral
                            ? 'Retirer Inviter un ami'
                            : 'Inviter un ami',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _working || isSelf ? null : () => _toggleBan(user),
                      icon: Icon(
                        banned ? Icons.lock_open : Icons.block,
                        size: 18,
                      ),
                      label: Text(banned ? 'Débannir' : 'Bannir'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _working ? null : () => _changePassword(user),
                      icon: const Icon(Icons.password, size: 18),
                      label: const Text('Changer le mot de passe'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }

  Widget _userList(String role) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _userFutures[role],
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const AdminEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Utilisateurs indisponibles',
              message: 'Vérifiez votre connexion puis réessayez.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final users = snapshot.data!;
          if (users.isEmpty) {
            return const AdminEmptyState(
              icon: Icons.person_search_outlined,
              title: 'Aucun utilisateur trouvé',
              message:
                  'Essayez une autre adresse e-mail ou un autre identifiant.',
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reloadUsers(),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              itemCount: users.length,
              itemBuilder: (context, index) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _userCard(users[index]),
                  ),
                ),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) => Theme(
        data: adminTheme(Theme.of(context)),
        child: DefaultTabController(
          length: 3,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: adminTeal,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.manage_accounts_outlined,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Gestion des utilisateurs',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: adminInk,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              const SizedBox(height: 3),
                                Text(
                                  'Comptes, accès, soldes et produits',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: adminMuted),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: _working ? null : _bulkCreditAccounts,
                            icon: const Icon(Icons.playlist_add, size: 18),
                            label: const Text('Crédit en masse'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText:
                              'Téléphone, code invitation, code parrain ou ID',
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Effacer la recherche',
                                onPressed: () {
                                  _searchController.clear();
                                  _reloadUsers();
                                },
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              const TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: 'Utilisateurs'),
                  Tab(text: 'Promoteurs'),
                  Tab(text: 'Administrateurs'),
                ],
              ),
              const Divider(height: 1, color: adminBorder),
              Expanded(
                child: TabBarView(
                  children: _roles.map(_userList).toList(),
                ),
              ),
            ],
          ),
        ),
      );
}
