import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/backend/supabase/supabase.dart';
import '/custom_code/site_transaction_reference.dart';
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
  late Future<List<Map<String, dynamic>>> _ppayBalances;

  @override
  void initState() {
    super.initState();
    _reload();
    _ppayBalances = _loadPPayBalances();
  }

  Future<List<Map<String, dynamic>>> _loadPPayBalances() async {
    final result = await SupaFlow.client.rpc('admin_ppay_country_balances');
    return (result as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  void _refreshPPayBalances() {
    setState(() => _ppayBalances = _loadPPayBalances());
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

  Future<void> _ppayAction(RechargeRow row, {required bool query}) async {
    try {
      final result = await SupaFlow.client.rpc(
        query ? 'admin_ppay_query_order' : 'admin_ppay_submit_order',
        params: {'p_type': 'deposit', 'p_num': row.num},
      );
      _reload();
      widget.onChanged();
      final data = result is Map ? Map<String, dynamic>.from(result) : {};
      _message(
        query
            ? 'Statut PPay : ${_ppayStatus(data['status']?.toString())}.'
            : 'Dépôt envoyé à PPay. Référence : ${data['provider_order_id'] ?? data['merchant_order_no'] ?? 'en attente'}.',
      );
    } catch (error) {
      final text = error.toString();
      _message(text.contains('ppay_credentials_missing')
          ? 'Identifiants PPay manquants pour ce pays.'
          : text.contains('ppay_customer_phone_invalid')
              ? 'Le numéro d’inscription ne respecte pas le format PPay de ce pays.'
              : text.contains('ppay_order_already_created')
                  ? 'La demande existe déjà chez PPay. Consultez son statut.'
                  : 'Action PPay impossible. Vérifiez la configuration et réessayez.');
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

  String _ppayStatus(String? status) => switch (status) {
        'paid' || '2' => 'payé',
        'failed' || '3' || '4' || '5' || '6' => 'échoué',
        'processing' || '7' => 'en traitement',
        'pending' || '0' || '1' => 'en attente',
        _ => 'inconnu',
      };

  Widget _ppayBalancesCard() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _ppayBalances,
        builder: (context, snapshot) {
          final rows = snapshot.data ?? const <Map<String, dynamic>>[];
          return Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Soldes PPay par pays',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualiser les soldes PPay',
                        onPressed: _refreshPPayBalances,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      rows.isEmpty)
                    const LinearProgressIndicator()
                  else if (snapshot.hasError)
                    const Text('Solde PPay indisponible. Vérifiez les identifiants.')
                  else if (rows.isEmpty)
                    const Text('Aucun pays PPay configuré dans la base.')
                  else
                    for (final row in rows)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                row['country_name']?.toString() ??
                                    row['country_iso']?.toString() ??
                                    'Pays',
                              ),
                            ),
                            Text(
                              row['status'] == 'available'
                                  ? 'Entrée ${row['collection_balance']} ${row['currency_symbol'] ?? ''} · Sortie ${row['payout_balance']} ${row['currency_symbol'] ?? ''}'
                                  : row['status'] == 'not_configured'
                                      ? 'Identifiants non configurés'
                                      : 'PPay indisponible',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      );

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
                  ? 'Essaie une autre référence, un identifiant, un e-mail, un téléphone ou un compte.'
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
                final ref = siteTransactionReference(
                  'DEP',
                  row.num,
                  storedReference: row.getField<String>('site_reference'),
                );
                final isPromoter = row.getField<String>('user_role') == 'promoter';
                final accountPhone = row.getField<String>('account_phone') ??
                    row.getField<String>('user_telephone');
                final invitationCode = row.getField<String>('code_invitation');
                final sponsorCode = row.getField<String>('code_parrain');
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
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Dépôt $ref',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: adminInk,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  if (isPromoter) ...[
                                    const SizedBox(width: 8),
                                    const AdminBadge(
                                      label: 'Promoteur',
                                      color: Color(0xFF80611E),
                                      icon: Icons.campaign_outlined,
                                    ),
                                  ],
                                ],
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
                          _AdminReferenceRow(
                            label: 'Référence',
                            value: ref,
                          ),
                          const SizedBox(height: 6),
                          _AdminReferenceRow(
                            label: 'Référence fournisseur',
                            value: row.ppayProviderOrderId,
                            onEdit: () async {
                              final saved = await _editProviderReference(
                                context,
                                kind: 'deposit',
                                num: row.num,
                                initialValue: row.ppayProviderOrderId,
                              );
                              if (saved) {
                                _reload();
                                widget.onChanged();
                              }
                            },
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Numéro du compte : ${accountPhone?.isNotEmpty == true ? accountPhone : (row.numeroCompte?.isNotEmpty == true ? row.numeroCompte : 'Non renseigné')}',
                          ),
                          if (invitationCode?.isNotEmpty == true ||
                              sponsorCode?.isNotEmpty == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Code invitation : ${invitationCode ?? '—'} · Code parrain : ${sponsorCode?.isNotEmpty == true ? sponsorCode : 'Aucun'}',
                              style: const TextStyle(color: adminMuted, fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text('Réseau : ${row.reseau ?? '—'}'),
                          if (row.reseau == 'PPay') ...[
                            const SizedBox(height: 8),
                            Text('Pays PPay : ${row.ppayCountryIso ?? row.getField<String>('pays') ?? '—'}'),
                            _AdminReferenceRow(
                              label: 'Référence marchand',
                              value: row.ppayMerchantOrderNo,
                              emptyText: 'pas encore envoyée',
                            ),
                            Text('Statut fournisseur : ${_ppayStatus(row.ppayState?.toString())}'),
                            if (row.ppayErrorMessage?.isNotEmpty == true)
                              Text('Détail PPay : ${row.ppayErrorMessage}'),
                          ],
                          if (row.numeroCompte?.isNotEmpty == true) ...[
                            const SizedBox(height: 8),
                            Text('Compte de dépôt : ${row.numeroCompte}'),
                          ],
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
                                if (row.reseau == 'PPay' &&
                                    row.ppayMerchantOrderNo == null)
                                  FilledButton.icon(
                                    onPressed: () =>
                                        _ppayAction(row, query: false),
                                    icon: const Icon(Icons.send),
                                    label: const Text('Envoyer à PPay'),
                                  ),
                                if (row.reseau == 'PPay' &&
                                    row.ppayMerchantOrderNo != null)
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _ppayAction(row, query: true),
                                    icon: const Icon(Icons.sync),
                                    label: const Text('Vérifier le statut PPay'),
                                  ),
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
            _ppayBalancesCard(),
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

  Future<void> _ppayAction(RetraitRow row, {required bool query}) async {
    try {
      final result = await SupaFlow.client.rpc(
        query ? 'admin_ppay_query_order' : 'admin_ppay_submit_order',
        params: {'p_type': 'withdrawal', 'p_num': row.num},
      );
      _reload();
      widget.onChanged();
      final data = result is Map ? Map<String, dynamic>.from(result) : {};
      _message(
        query
            ? 'Statut PPay : ${_ppayStatus(data['status']?.toString())}.'
            : 'Retrait envoyé à PPay. Référence : ${data['provider_order_id'] ?? data['merchant_order_no'] ?? 'en attente'}.',
      );
    } catch (error) {
      final text = error.toString();
      _message(text.contains('ppay_credentials_missing')
          ? 'Identifiants PPay manquants pour ce pays.'
          : text.contains('ppay_order_already_created')
              ? 'La demande existe déjà chez PPay. Consultez son statut.'
              : 'Action PPay impossible. Vérifiez le compte de retrait et la configuration.');
    }
  }

  String _ppayStatus(String? status) => switch (status) {
        'paid' || '2' => 'payé',
        'failed' || '3' || '4' || '5' || '6' => 'échoué',
        'processing' || '7' => 'en traitement',
        'pending' || '0' || '1' => 'en attente',
        _ => 'inconnu',
      };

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
                  ? 'Essaie une autre référence, un identifiant, un e-mail, un téléphone ou un compte.'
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
                final ref = siteTransactionReference(
                  'RET',
                  row.num,
                  storedReference: row.getField<String>('site_reference'),
                );
                final isPromoter = row.getField<String>('user_role') == 'promoter';
                final accountPhone = row.getField<String>('account_phone') ??
                    row.getField<String>('user_telephone');
                final invitationCode = row.getField<String>('code_invitation');
                final sponsorCode = row.getField<String>('code_parrain');
                final userCountry = row.getField<String>('pays')?.trim();
                final ppayCountry = row.ppayCountryIso?.trim();
                final countryDisplay = [
                  if (userCountry != null && userCountry.isNotEmpty)
                    userCountry,
                  if (ppayCountry != null &&
                      ppayCountry.isNotEmpty &&
                      ppayCountry.toLowerCase() !=
                          (userCountry ?? '').toLowerCase())
                    ppayCountry,
                ].join(' · ');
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
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Retrait $ref',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: adminInk,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  if (isPromoter) ...[
                                    const SizedBox(width: 8),
                                    const AdminBadge(
                                      label: 'Promoteur',
                                      color: Color(0xFF80611E),
                                      icon: Icons.campaign_outlined,
                                    ),
                                  ],
                                ],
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
                          _AdminReferenceRow(
                            label: 'Référence',
                            value: ref,
                          ),
                          const SizedBox(height: 6),
                          _AdminReferenceRow(
                            label: 'Référence fournisseur',
                            value: row.ppayProviderOrderId,
                            onEdit: () async {
                              final saved = await _editProviderReference(
                                context,
                                kind: 'withdrawal',
                                num: row.num,
                                initialValue: row.ppayProviderOrderId,
                              );
                              if (saved) {
                                _reload();
                                widget.onChanged();
                              }
                            },
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Numéro du compte : ${accountPhone?.isNotEmpty == true ? accountPhone : 'Non renseigné'}',
                          ),
                          if (invitationCode?.isNotEmpty == true ||
                              sponsorCode?.isNotEmpty == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Code invitation : ${invitationCode ?? '—'} · Code parrain : ${sponsorCode?.isNotEmpty == true ? sponsorCode : 'Aucun'}',
                              style: const TextStyle(color: adminMuted, fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            'Pays : ${countryDisplay.isNotEmpty ? countryDisplay : 'Non renseigné'}',
                          ),
                          const SizedBox(height: 6),
                          Text('Méthode : ${row.methode ?? '—'}'),
                          if (row.ppayMerchantOrderNo != null) ...[
                            const SizedBox(height: 8),
                            Text('Pays PPay : ${row.ppayCountryIso ?? '—'}'),
                            _AdminReferenceRow(
                              label: 'Référence marchand',
                              value: row.ppayMerchantOrderNo,
                            ),
                            Text('Statut fournisseur : ${_ppayStatus(row.ppayState?.toString())}'),
                            if (row.ppayErrorMessage?.isNotEmpty == true)
                              Text('Détail PPay : ${row.ppayErrorMessage}'),
                          ],
                          const SizedBox(height: 8),
                          _AdminReferenceRow(
                            label: 'Numéro de retrait',
                            value: row.adresse,
                          ),
                          const SizedBox(height: 6),
                          _AdminReferenceRow(
                            label: 'Montant brut',
                            value: '$gross F',
                            copyValue: '$gross',
                          ),
                          const SizedBox(height: 6),
                          _AdminReferenceRow(
                            label: 'Frais : $fee F · À envoyer',
                            value: '$net F',
                            copyValue: '$net',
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
                                if (row.ppayMerchantOrderNo == null)
                                  FilledButton.icon(
                                    onPressed: reserved
                                        ? () => _ppayAction(row, query: false)
                                        : null,
                                    icon: const Icon(Icons.send),
                                    label: const Text('Envoyer à PPay'),
                                  )
                                else
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _ppayAction(row, query: true),
                                    icon: const Icon(Icons.sync),
                                    label: const Text('Vérifier le statut PPay'),
                                  ),
                                FilledButton.icon(
                                  onPressed: reserved &&
                                          (row.ppayMerchantOrderNo == null ||
                                              row.ppayState == 2)
                                      ? () => _decide(row, 'paid')
                                      : null,
                                  icon: const Icon(Icons.check),
                                  label: const Text('Confirmer le paiement'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: reserved &&
                                          (row.ppayMerchantOrderNo == null ||
                                              row.ppayState == 3 ||
                                              row.ppayState == 4)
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

class _AdminReferenceRow extends StatelessWidget {
  const _AdminReferenceRow({
    required this.label,
    required this.value,
    this.copyValue,
    this.emptyText = '—',
    this.onEdit,
  });

  final String label;
  final String? value;
  final String? copyValue;
  final String emptyText;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final trimmed = value?.trim() ?? '';
    final hasValue = trimmed.isNotEmpty;
    final textToCopy = (copyValue?.trim().isNotEmpty == true)
        ? copyValue!.trim()
        : trimmed;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            '$label : ${hasValue ? trimmed : emptyText}',
          ),
        ),
        if (hasValue)
          IconButton(
            tooltip: 'Copier $label',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.copy_rounded, size: 17, color: adminMuted),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: textToCopy));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('$label copié : $textToCopy'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
        if (onEdit != null)
          IconButton(
            tooltip: hasValue
                ? 'Modifier la référence fournisseur'
                : 'Configurer la référence fournisseur',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.edit_outlined, size: 17, color: adminInk),
            onPressed: onEdit,
          ),
      ],
    );
  }
}

Future<bool> _editProviderReference(
  BuildContext context, {
  required String kind,
  required int num,
  String? initialValue,
}) async {
  final controller = TextEditingController(text: initialValue?.trim() ?? '');
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Référence fournisseur'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 120,
        decoration: const InputDecoration(
          labelText: 'Référence du fournisseur de paiement',
          hintText: 'Ex. référence PPay / Mobile Money',
          helperText: 'Laisse vide pour effacer la référence.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
  final nextValue = controller.text.trim();
  controller.dispose();
  if (confirmed != true || !context.mounted) return false;
  try {
    await SupaFlow.client.rpc(
      'admin_set_provider_reference',
      params: {
        'p_kind': kind,
        'p_num': num,
        'p_provider_reference': nextValue,
      },
    );
    if (!context.mounted) return true;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextValue.isEmpty
              ? 'Référence fournisseur effacée.'
              : 'Référence fournisseur enregistrée : $nextValue',
        ),
      ),
    );
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Impossible d’enregistrer la référence : $e')),
    );
    return false;
  }
}
