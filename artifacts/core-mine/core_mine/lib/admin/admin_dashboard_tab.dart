import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';

class AdminDashboardTab extends StatefulWidget {
  const AdminDashboardTab({super.key});

  @override
  State<AdminDashboardTab> createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<AdminDashboardTab> {
  late Future<Map<String, dynamic>> _stats;

  @override
  void initState() {
    super.initState();
    _stats = _loadStats();
  }

  Future<Map<String, dynamic>> _loadStats() async {
    final result = await SupaFlow.client.rpc('admin_dashboard_stats');
    if (result is! Map) {
      throw StateError('Invalid dashboard response');
    }
    return Map<String, dynamic>.from(result);
  }

  int _count(Map<String, dynamic> data, String key) =>
      (data[key] as num?)?.toInt() ?? 0;

  String _money(Map<String, dynamic> data, String key) {
    final value = (data[key] as num?)?.toDouble() ?? 0;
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
                const SizedBox(height: 15),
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
    double width,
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
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Row(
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
                        Expanded(
                          child: Column(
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
                              const SizedBox(height: 3),
                              Text(
                                'Les indicateurs clés de CoreMine',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: adminMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _section(
                      context,
                      'Utilisateurs',
                      [
                        card('Total', '${_count(data, 'users_total')}',
                            Icons.people),
                        card(
                          'Utilisateurs',
                          '${_count(data, 'users_regular')}',
                          Icons.person_outline,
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
                      ],
                      width),
                  _section(
                      context,
                      'Soldes et revenus',
                      [
                        card(
                          'Solde total des comptes',
                          _money(data, 'wallet_total'),
                          Icons.account_balance_wallet_outlined,
                        ),
                        card(
                          'Bonus non dépensés',
                          _money(data, 'wallet_bonus_total'),
                          Icons.card_giftcard,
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
                      width),
                  _section(
                      context,
                      'Dépôts',
                      [
                        card(
                          'En attente',
                          '${_count(data, 'deposits_pending_count')} · ${_money(data, 'deposits_pending_amount')}',
                          Icons.hourglass_top,
                        ),
                        card(
                          'Validés',
                          '${_count(data, 'deposits_approved_count')} · ${_money(data, 'deposits_approved_amount')}',
                          Icons.check_circle_outline,
                        ),
                        card(
                          'Rejetés',
                          '${_count(data, 'deposits_rejected_count')}',
                          Icons.cancel_outlined,
                        ),
                      ],
                      width),
                  _section(
                      context,
                      'Retraits',
                      [
                        card(
                          'En attente',
                          '${_count(data, 'withdrawals_pending_count')} · ${_money(data, 'withdrawals_pending_amount')}',
                          Icons.hourglass_top,
                        ),
                        card(
                          'Validés',
                          '${_count(data, 'withdrawals_approved_count')} · ${_money(data, 'withdrawals_approved_amount')}',
                          Icons.check_circle_outline,
                        ),
                        card(
                          'Rejetés',
                          '${_count(data, 'withdrawals_rejected_count')}',
                          Icons.cancel_outlined,
                        ),
                      ],
                      width),
                  _section(
                      context,
                      'Produits et bonus',
                      [
                        card(
                          'Valeur des produits détenus',
                          _money(data, 'product_value_total'),
                          Icons.inventory_2_outlined,
                        ),
                        card(
                          'Produits attribués',
                          '${_count(data, 'products_owned_count')} · ${_money(data, 'products_owned_value')}',
                          Icons.assignment_outlined,
                        ),
                        card(
                          'Bonus quotidiens réclamés',
                          '${_count(data, 'daily_bonus_claims')}',
                          Icons.redeem_outlined,
                        ),
                        card(
                          'Montant des bonus versés',
                          _money(data, 'daily_bonus_paid'),
                          Icons.savings_outlined,
                        ),
                      ],
                      width),
                ],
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
                    onPressed: () => setState(() => _stats = _loadStats()),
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
