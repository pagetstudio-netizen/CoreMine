import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';
import 'admin_transaction_search.dart';
import 'admin_user_id.dart';
import 'admin_user_profile_sheet.dart';

class AdminDepositsTab extends StatefulWidget {
  const AdminDepositsTab({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<AdminDepositsTab> createState() => _AdminDepositsTabState();
}

class _AdminDepositsTabState extends State<AdminDepositsTab> {
  String _search = '';
  late Future<List<RechargeRow>> _pending;
  late Future<List<RechargeRow>> _approved;
  late Future<List<RechargeRow>> _rejected;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<List<RechargeRow>> _load(String status) async {
    final result = await SupaFlow.client.rpc('admin_search_recharges',
        params: {'p_status': status, 'p_search': _search});
    return (result as List)
        .map((row) => RechargeRow(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  void _reload() {
    setState(() {
      _pending = _load('pending');
      _approved = _load('approved');
      _rejected = _load('rejected');
    });
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _decide(RechargeRow row, bool approve) async {
    final confirmed = await _confirm(
      approve ? 'Valider le dépôt' : 'Rejeter le dépôt',
      approve
          ? 'Confirme que le paiement a été reçu. Le solde du client sera crédité.'
          : 'Le dépôt sera rejeté et aucun montant ne sera crédité.',
    );
    if (!confirmed) return;

    try {
      await SupaFlow.client.rpc(
        'admin_decide_recharge',
        params: {'p_num': row.num, 'p_approve': approve},
      );
      _reload();
      widget.onChanged();
      _message(approve ? 'Dépôt validé.' : 'Dépôt rejeté.');
    } catch (_) {
      _message('Action impossible. Actualise la liste et réessaie.');
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _date(DateTime? date) => date == null
      ? 'Date inconnue'
      : date.toLocal().toString().substring(0, 16);

  String _statusLabel(String status) => switch (status) {
        'pending' => 'En attente',
        'approved' => 'Validé',
        _ => 'Rejeté',
      };

  Color _statusColor(String status) => switch (status) {
        'pending' => const Color(0xFF9B702D),
        'approved' => const Color(0xFF24744D),
        _ => const Color(0xFFB54745),
      };

  Widget _list(Future<List<RechargeRow>> future, String status) =>
      FutureBuilder<List<RechargeRow>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AdminEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Dépôts indisponibles',
              message: 'Vérifiez votre connexion puis réessayez.',
              action: OutlinedButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting ||
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return AdminEmptyState(
              icon: status == 'pending'
                  ? Icons.hourglass_empty
                  : status == 'approved'
                      ? Icons.check_circle_outline
                      : Icons.block_outlined,
              title: _search.isNotEmpty ? 'Aucun dépôt trouvé' : status == 'pending'
                  ? 'Aucun dépôt en attente'
                  : status == 'approved'
                      ? 'Aucun dépôt validé'
                      : 'Aucun dépôt rejeté',
              message: _search.isNotEmpty
                  ? 'Essaie un autre identifiant, e-mail, téléphone ou compte.'
                  : 'Les nouvelles demandes apparaîtront ici.',
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                final legacy = (row.requestVersion ?? 1) < 2;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Dépôt #${row.num}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: adminInk,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${row.montant ?? 0} F',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: adminInk,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  const SizedBox(width: 10),
                                  AdminBadge(
                                    label: _statusLabel(status),
                                    color: _statusColor(status),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text('Réseau : ${row.reseau ?? '—'}'),
                          const SizedBox(height: 10),
                          Text(
                            'Compte : ${row.numeroCompte?.isNotEmpty == true ? row.numeroCompte : 'non fourni'}',
                          ),
                          const SizedBox(height: 10),
                          Text('Demande : ${_date(row.createdAt)}'),
                          if (row.id != null) ...[
                            const SizedBox(height: 10),
                            AdminUserId(
                              userId: row.id!,
                              onOpen: () => showAdminUserProfile(context, row.id!),
                            ),
                          ],
                          if (legacy) ...[
                            const SizedBox(height: 10),
                            const Text(
                              'Ancienne demande : vérifie manuellement le paiement avant validation.',
                              style: TextStyle(
                                color: Color(0xFF8A5C16),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (status == 'pending') ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed: () => _decide(row, true),
                                  icon: const Icon(Icons.check),
                                  label: const Text('Valider le dépôt'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _decide(row, false),
                                  icon: const Icon(Icons.close),
                                  label: const Text('Rejeter'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Column(
          children: [
            AdminTransactionSearch(onSearch: (value) {
              _search = value;
              _reload();
            }),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(icon: Icon(Icons.hourglass_top), text: 'En attente'),
                  Tab(icon: Icon(Icons.check_circle_outline), text: 'Validés'),
                  Tab(icon: Icon(Icons.block_outlined), text: 'Rejetés'),
                ],
              ),
            ),
            const Divider(height: 1, color: adminBorder),
            Expanded(
              child: TabBarView(
                children: [
                  _list(_pending, 'pending'),
                  _list(_approved, 'approved'),
                  _list(_rejected, 'rejected'),
                ],
              ),
            ),
          ],
        ),
      );
}

class AdminWithdrawalsTab extends StatefulWidget {
  const AdminWithdrawalsTab({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<AdminWithdrawalsTab> createState() => _AdminWithdrawalsTabState();
}

class _AdminWithdrawalsTabState extends State<AdminWithdrawalsTab> {
  String _search = '';
  late Future<List<RetraitRow>> _pending;
  late Future<List<RetraitRow>> _approved;
  late Future<List<RetraitRow>> _rejected;
  bool? _withdrawalsEnabled;
  bool _savingWithdrawalSetting = false;

  @override
  void initState() {
    super.initState();
    _reload();
    _loadWithdrawalSetting();
  }

  Future<void> _loadWithdrawalSetting() async {
    try {
      final enabled =
          await SupaFlow.client.rpc('withdrawals_enabled') as bool? ?? false;
      if (mounted) setState(() => _withdrawalsEnabled = enabled);
    } catch (_) {
      if (mounted) setState(() => _withdrawalsEnabled = false);
    }
  }

  Future<void> _setWithdrawalSetting(bool enabled) async {
    final confirmed = await _confirm(
      enabled ? 'Activer les retraits' : 'Désactiver les retraits',
      enabled
          ? 'Les utilisateurs pourront envoyer de nouvelles demandes.'
          : 'Aucune nouvelle demande ne pourra être envoyée tant que les retraits restent désactivés.',
    );
    if (!confirmed) return;
    setState(() => _savingWithdrawalSetting = true);
    try {
      await SupaFlow.client.rpc(
        'admin_set_withdrawals_enabled',
        params: {'p_enabled': enabled},
      );
      if (mounted) {
        setState(() => _withdrawalsEnabled = enabled);
        _message(enabled
            ? 'Les retraits sont activés.'
            : 'Les retraits sont désactivés.');
      }
    } catch (_) {
      _message('Impossible de modifier le statut des retraits.');
      await _loadWithdrawalSetting();
    } finally {
      if (mounted) setState(() => _savingWithdrawalSetting = false);
    }
  }

  Future<List<RetraitRow>> _load(String status) async {
    final result = await SupaFlow.client.rpc('admin_search_withdrawals',
        params: {'p_status': status, 'p_search': _search});
    return (result as List)
        .map((row) => RetraitRow(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  void _reload() {
    setState(() {
      _pending = _load('pending');
      _approved = _load('approved');
      _rejected = _load('rejected');
    });
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _decide(RetraitRow row, String action) async {
    final gross = row.montant ?? 0;
    final fee = row.frais ?? (gross * 0.10).round();
    final net = row.montantNet ?? gross - fee;
    final paid = action == 'paid';
    final confirmed = await _confirm(
      paid ? 'Confirmer le paiement' : 'Rejeter le retrait',
      paid
          ? 'Confirme que $net F ont été envoyés. Le montant brut réservé restera débité.'
          : 'Le retrait sera rejeté et les $gross F réservés seront remboursés.',
    );
    if (!confirmed) return;

    try {
      await SupaFlow.client.rpc(
        'admin_decide_withdrawal',
        params: {'p_num': row.num, 'p_action': action},
      );
      _reload();
      widget.onChanged();
      _message(
          paid ? 'Retrait marqué comme payé.' : 'Retrait rejeté et remboursé.');
    } catch (_) {
      _message('Action impossible. Actualise la liste et réessaie.');
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _date(DateTime? date) => date == null
      ? 'Date inconnue'
      : date.toLocal().toString().substring(0, 16);

  String _statusLabel(String status) => switch (status) {
        'pending' => 'En attente',
        'approved' => 'Validé',
        _ => 'Rejeté',
      };

  Color _statusColor(String status) => switch (status) {
        'pending' => const Color(0xFF9B702D),
        'approved' => const Color(0xFF24744D),
        _ => const Color(0xFFB54745),
      };

  Widget _list(Future<List<RetraitRow>> future, String status) =>
      FutureBuilder<List<RetraitRow>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AdminEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Retraits indisponibles',
              message: 'Vérifiez votre connexion puis réessayez.',
              action: OutlinedButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting ||
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return AdminEmptyState(
              icon: status == 'pending'
                  ? Icons.hourglass_empty
                  : status == 'approved'
                      ? Icons.check_circle_outline
                      : Icons.block_outlined,
              title: _search.isNotEmpty ? 'Aucun retrait trouvé' : status == 'pending'
                  ? 'Aucun retrait en attente'
                  : status == 'approved'
                      ? 'Aucun retrait validé'
                      : 'Aucun retrait rejeté',
              message: _search.isNotEmpty
                  ? 'Essaie un autre identifiant, e-mail, téléphone ou compte.'
                  : 'Les nouvelles demandes apparaîtront ici.',
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                final gross = row.montant ?? 0;
                final fee = row.frais ?? (gross * 0.10).round();
                final net = row.montantNet ?? gross - fee;
                final reserved = row.soldeReserve == true;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Retrait #${row.num}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: adminInk,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$gross F',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: adminInk,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  const SizedBox(width: 10),
                                  AdminBadge(
                                    label: _statusLabel(status),
                                    color: _statusColor(status),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text('Méthode : ${row.methode ?? '—'}'),
                          const SizedBox(height: 10),
                          Text('Adresse : ${row.adresse ?? '—'}'),
                          const SizedBox(height: 10),
                          Text('Frais : $fee F · À envoyer : $net F'),
                          const SizedBox(height: 10),
                          Text('Demande : ${_date(row.createdAt)}'),
                          if (row.id != null) ...[
                            const SizedBox(height: 10),
                            AdminUserId(
                              userId: row.id!,
                              onOpen: () => showAdminUserProfile(context, row.id!),
                            ),
                          ],
                          if (!reserved && status == 'pending') ...[
                            const SizedBox(height: 10),
                            const Text(
                              'Le solde n’est pas marqué comme réservé. Décision bloquée.',
                              style: TextStyle(
                                color: Color(0xFFB54745),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (status == 'pending') ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed: reserved
                                      ? () => _decide(row, 'paid')
                                      : null,
                                  icon: const Icon(Icons.check),
                                  label: const Text('Confirmer le paiement'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: reserved
                                      ? () => _decide(row, 'reject')
                                      : null,
                                  icon: const Icon(Icons.close),
                                  label: const Text('Rejeter et rembourser'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Column(
          children: [
            AdminTransactionSearch(onSearch: (value) {
              _search = value;
              _reload();
            }),
            Card(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: SwitchListTile.adaptive(
                value: _withdrawalsEnabled ?? false,
                onChanged:
                    _withdrawalsEnabled == null || _savingWithdrawalSetting
                        ? null
                        : _setWithdrawalSetting,
                title: const Text('Demandes de retrait'),
                subtitle: Text(
                  _withdrawalsEnabled == null
                      ? 'Chargement du statut…'
                      : _withdrawalsEnabled!
                          ? 'Activées — les utilisateurs peuvent demander un retrait.'
                          : 'Désactivées — aucune nouvelle demande ne sera acceptée.',
                ),
                secondary: _savingWithdrawalSetting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _withdrawalsEnabled == true
                            ? Icons.lock_open_outlined
                            : Icons.lock_outline,
                      ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(icon: Icon(Icons.hourglass_top), text: 'En attente'),
                  Tab(icon: Icon(Icons.check_circle_outline), text: 'Validés'),
                  Tab(icon: Icon(Icons.block_outlined), text: 'Rejetés'),
                ],
              ),
            ),
            const Divider(height: 1, color: adminBorder),
            Expanded(
              child: TabBarView(
                children: [
                  _list(_pending, 'pending'),
                  _list(_approved, 'approved'),
                  _list(_rejected, 'rejected'),
                ],
              ),
            ),
          ],
        ),
      );
}
