import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';

class AdminDashboardTab extends StatefulWidget {
  const AdminDashboardTab({super.key});

  @override
  State<AdminDashboardTab> createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<AdminDashboardTab> {
  late Future<Map<String, dynamic>> _stats;
  DateTime? _selectedDate;
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    _stats = _loadStats();
  }

  String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<Map<String, dynamic>> _loadStats() async {
    final result = await SupaFlow.client.rpc(
      'admin_dashboard_stats',
      params: _selectedDate == null ? {} : {'p_date': _isoDate(_selectedDate!)},
    );
    if (result is! Map) {
      throw StateError('Invalid dashboard response');
    }
    return Map<String, dynamic>.from(result);
  }

  void _reload() {
    setState(() => _stats = _loadStats());
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2024, 1, 1),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = picked;
      _stats = _loadStats();
    });
  }

  Future<void> _resetStats() async {
    final pinController = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Réinitialiser les statistiques'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Les compteurs cumulés de dépôts et retraits repartiront à zéro à partir de maintenant. '
              'Le nombre total d’utilisateurs, les comptes et le solde total des utilisateurs ne sont jamais supprimés.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: pinController,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Code PIN administrateur (6 chiffres)',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB54745),
            ),
            onPressed: () =>
                Navigator.pop(dialogContext, pinController.text.trim()),
            child: const Text('Confirmer la réinitialisation'),
          ),
        ],
      ),
    );
    pinController.dispose();
    if (pin == null || !mounted) return;
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saisissez un code PIN à 6 chiffres.')),
      );
      return;
    }

    setState(() => _resetting = true);
    try {
      await SupaFlow.client.rpc(
        'admin_reset_dashboard_stats',
        params: {'p_pin': pin},
      );
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Statistiques réinitialisées. Total utilisateurs et soldes conservés.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().contains('invalid_admin_pin')
                ? 'Code PIN administrateur incorrect.'
                : 'Impossible de réinitialiser les statistiques.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
  }

  int _count(Map<String, dynamic> data, String key) {
    final raw = data[key];
    if (raw is num) return raw.toInt();
    return num.tryParse(raw?.toString() ?? '')?.toInt() ?? 0;
  }

  String _money(Map<String, dynamic> data, String key) {
    final raw = data[key];
    final value = raw is num
        ? raw.toDouble()
        : (num.tryParse(raw?.toString() ?? '')?.toDouble() ?? 0);
    return '${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2)} F';
  }

  Widget _metric({
    required double width,
    required String title,
    required String value,
    required IconData icon,
    String? detail,
  }) =>
      SizedBox(
        width: width,
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: adminMint,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, size: 21, color: adminTeal),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: adminMuted,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: adminInk,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (detail != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: adminMuted),
                  ),
                ],
              ],
            ),
          ),
        ),
      );

  Widget _section(
    BuildContext context,
    String title,
    List<Widget> metrics,
  ) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 23,
                    decoration: BoxDecoration(
                      color: adminTeal,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: adminInk,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
            ),
            Wrap(spacing: 12, runSpacing: 12, children: metrics),
          ],
        ),
      );

  Widget _content(Map<String, dynamic> data) => LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = (constraints.maxWidth - 40).clamp(0.0, 1320.0);
          final columns = availableWidth >= 1080
              ? 4
              : availableWidth >= 740
                  ? 3
                  : availableWidth >= 480
                      ? 2
                      : 1;
          final width = (availableWidth - (columns - 1) * 12) / columns;
          final selectedDateLabel =
              data['selected_date']?.toString() ?? _isoDate(DateTime.now());
          final resetAt = data['stats_reset_at']?.toString();

          Widget card(
            String title,
            String value,
            IconData icon, {
            String? detail,
          }) =>
              _metric(
                width: width,
                title: title,
                value: value,
                icon: icon,
                detail: detail,
              );

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: adminTeal,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: const Icon(
                                  Icons.space_dashboard_outlined,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Vue d’ensemble',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          color: adminInk,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    resetAt != null && resetAt.isNotEmpty
                                        ? 'Date filtrée : $selectedDateLabel · Réinit. : ${resetAt.substring(0, resetAt.length >= 16 ? 16 : resetAt.length)}'
                                        : 'Date filtrée : $selectedDateLabel',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: adminMuted),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _selectedDate = null;
                                    _stats = _loadStats();
                                  });
                                },
                                icon: const Icon(Icons.today, size: 18),
                                label: const Text('Aujourd’hui'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _pickDate,
                                icon:
                                    const Icon(Icons.calendar_month, size: 18),
                                label: Text(
                                  _selectedDate == null
                                      ? 'Choisir une date'
                                      : _isoDate(_selectedDate!),
                                ),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFB54745),
                                  side: const BorderSide(
                                    color: Color(0x66B54745),
                                  ),
                                ),
                                onPressed: _resetting ? null : _resetStats,
                                icon: const Icon(Icons.restart_alt, size: 18),
                                label: const Text('Réinitialiser'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    _section(
                      context,
                      'Activité du $selectedDateLabel',
                      [
                        card(
                          'Dépôts du jour filtré',
                          _money(data, 'deposits_selected_date_amount'),
                          Icons.south_west,
                          detail:
                              '${_count(data, 'deposits_selected_date_count')} dépôt(s) validé(s)',
                        ),
                        card(
                          'Retraits du jour filtré',
                          _money(data, 'withdrawals_selected_date_amount'),
                          Icons.north_east,
                          detail:
                              '${_count(data, 'withdrawals_selected_date_count')} retrait(s) validé(s)',
                        ),
                        card(
                          'Nouveaux inscrits',
                          '${_count(data, 'new_users_selected_date')}',
                          Icons.person_add_alt_1_outlined,
                          detail: 'Inscriptions le $selectedDateLabel',
                        ),
                        card(
                          'Bonus quotidiens réclamés',
                          '${_count(data, 'daily_bonus_claims')}',
                          Icons.redeem_outlined,
                          detail: _money(data, 'daily_bonus_paid'),
                        ),
                      ],
                    ),
                    _section(
                      context,
                      'Utilisateurs',
                      [
                        card(
                          'Total utilisateurs',
                          '${_count(data, 'users_total')}',
                          Icons.people,
                        ),
                        card(
                          'Utilisateurs avec produit',
                          '${_count(data, 'users_with_products_count')}',
                          Icons.verified_outlined,
                        ),
                        card(
                          'Promoteurs',
                          '${_count(data, 'users_promoter')}',
                          Icons.campaign_outlined,
                        ),
                        card(
                          'Administrateurs',
                          '${_count(data, 'users_admin')}',
                          Icons.admin_panel_settings_outlined,
                        ),
                        card(
                          'Comptes bannis',
                          '${_count(data, 'users_banned')}',
                          Icons.block_outlined,
                        ),
                        card(
                          'Retraits bloqués',
                          '${_count(data, 'users_withdrawal_blocked')}',
                          Icons.money_off_outlined,
                        ),
                      ],
                    ),
                    _section(
                      context,
                      'Soldes, commissions et revenus',
                      [
                        card(
                          'Solde total des utilisateurs',
                          _money(data, 'wallet_total'),
                          Icons.account_balance_wallet_outlined,
                        ),
                        card(
                          'Commissions parrainage distribuées',
                          _money(data, 'commissions_distributed_total'),
                          Icons.groups_outlined,
                        ),
                        card(
                          'Revenus ajoutés aujourd’hui',
                          _money(data, 'revenue_today'),
                          Icons.trending_up,
                        ),
                        card(
                          'Revenus cumulés',
                          _money(data, 'revenue_all_time'),
                          Icons.insights_outlined,
                        ),
                      ],
                    ),
                    _section(
                      context,
                      'Dépôts',
                      [
                        card(
                          'Dépôts d’aujourd’hui',
                          _money(data, 'deposits_today_amount'),
                          Icons.today,
                          detail:
                              '${_count(data, 'deposits_today_count')} validé(s)',
                        ),
                        card(
                          'Dépôts validés (total)',
                          _money(data, 'deposits_approved_amount'),
                          Icons.check_circle_outline,
                          detail:
                              '${_count(data, 'deposits_approved_count')} dépôt(s)',
                        ),
                        card(
                          'Dépôts en attente',
                          _money(data, 'deposits_pending_amount'),
                          Icons.hourglass_top,
                          detail:
                              '${_count(data, 'deposits_pending_count')} en attente',
                        ),
                        card(
                          'Dépôts rejetés',
                          '${_count(data, 'deposits_rejected_count')}',
                          Icons.cancel_outlined,
                        ),
                      ],
                    ),
                    _section(
                      context,
                      'Retraits',
                      [
                        card(
                          'Retraits d’aujourd’hui',
                          _money(data, 'withdrawals_today_amount'),
                          Icons.today,
                          detail:
                              '${_count(data, 'withdrawals_today_count')} validé(s)',
                        ),
                        card(
                          'Retraits validés (total)',
                          _money(data, 'withdrawals_approved_amount'),
                          Icons.check_circle_outline,
                          detail:
                              '${_count(data, 'withdrawals_approved_count')} retrait(s)',
                        ),
                        card(
                          'Retraits en attente',
                          _money(data, 'withdrawals_pending_amount'),
                          Icons.hourglass_top,
                          detail:
                              '${_count(data, 'withdrawals_pending_count')} en attente',
                        ),
                        card(
                          'Retraits rejetés',
                          '${_count(data, 'withdrawals_rejected_count')}',
                          Icons.cancel_outlined,
                        ),
                      ],
                    ),
                    _section(
                      context,
                      'Produits',
                      [
                        card(
                          'Produits actifs détenus',
                          '${_count(data, 'products_owned_count')}',
                          Icons.assignment_outlined,
                          detail: _money(data, 'products_owned_value'),
                        ),
                        card(
                          'Valeur produits achetés',
                          _money(data, 'product_value_total'),
                          Icons.inventory_2_outlined,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: _stats,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AdminEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Statistiques indisponibles',
                    message: 'Vérifiez votre connexion puis réessayez.',
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _content(snapshot.data!);
        },
      );
}
