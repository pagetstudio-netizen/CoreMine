import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';
import 'admin_user_profile_sheet.dart';

class AdminUserTeamPage extends StatefulWidget {
  const AdminUserTeamPage({
    super.key,
    required this.userId,
    required this.displayLabel,
  });

  final String userId;
  final String displayLabel;

  @override
  State<AdminUserTeamPage> createState() => _AdminUserTeamPageState();
}

class _AdminUserTeamPageState extends State<AdminUserTeamPage> {
  final TextEditingController _searchController = TextEditingController();
  late Future<Map<String, dynamic>> _teamFuture;
  int _selectedLevel = 1;
  bool _investorsOnly = false;

  @override
  void initState() {
    super.initState();
    _teamFuture = _loadTeam();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _loadTeam([String? search]) async {
    final query = (search ?? _searchController.text).trim();
    final result = await SupaFlow.client.rpc(
      'admin_promoter_team',
      params: {
        'p_promoter_id': widget.userId,
        'p_search': query.isEmpty ? null : query,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  void _reload() {
    setState(() => _teamFuture = _loadTeam());
  }

  String _formatMoney(dynamic raw) {
    final value = raw is num
        ? raw.toDouble()
        : (num.tryParse(raw?.toString() ?? '')?.toDouble() ?? 0);
    final rounded = value.round();
    final digits = rounded.toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(' ');
      buf.write(digits[i]);
    }
    return '${buf.toString()} F';
  }

  int _int(dynamic raw) {
    if (raw is num) return raw.toInt();
    return num.tryParse(raw?.toString() ?? '')?.toInt() ?? 0;
  }

  String _formatDate(dynamic raw) {
    final dt = DateTime.tryParse(raw?.toString() ?? '');
    if (dt == null) return '—';
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    return '$d/$m/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: adminTheme(Theme.of(context)),
      child: Scaffold(
        backgroundColor: adminCanvas,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: adminInk,
          elevation: 0.5,
          title: Text(
            'Équipe de ${widget.displayLabel}',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Actualiser',
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _teamFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AdminEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Équipe indisponible',
                      message: 'Impossible de charger les données de l’équipe.',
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

            final lv1Count = _int(summary['team_lv1_count']);
            final lv2Count = _int(summary['team_lv2_count']);
            final lv3Count = _int(summary['team_lv3_count']);
            final levelInvestment = _selectedLevel == 1
                ? summary['team_lv1_investment']
                : _selectedLevel == 2
                    ? summary['team_lv2_investment']
                    : summary['team_lv3_investment'];

            final visibleMembers = allMembers.where((m) {
              if (_int(m['niveau']) != _selectedLevel) return false;
              if (_investorsOnly) {
                final invested = m['has_purchased_product'] == true ||
                    _int(m['products_count']) > 0 ||
                    _int(m['valeur_produits']) > 0;
                if (!invested) return false;
              }
              return true;
            }).toList();

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      // Top summary card matching reference design
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  _levelCounter('Niveau 1', lv1Count,
                                      highlight: _selectedLevel == 1),
                                  _levelCounter('Niveau 2', lv2Count,
                                      highlight: _selectedLevel == 2),
                                  _levelCounter('Niveau 3', lv3Count,
                                      highlight: _selectedLevel == 3),
                                ],
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Divider(height: 1, color: adminBorder),
                              ),
                              const Text(
                                'Total investi par l’équipe',
                                style: TextStyle(
                                  color: adminMuted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatMoney(summary['team_total_investment']),
                                style: const TextStyle(
                                  color: Color(0xFF144B8B),
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  AdminBadge(
                                    label:
                                        'Investisseurs : ${_int(summary['investors_count'])}',
                                    color: const Color(0xFF24744D),
                                  ),
                                  AdminBadge(
                                    label:
                                        'Dépôts équipe : ${_formatMoney(summary['team_total_deposits'])}',
                                    color: adminTeal,
                                  ),
                                  AdminBadge(
                                    label:
                                        'Commissions : ${_formatMoney(promoter['total_commissions'])}',
                                    color: const Color(0xFF80611E),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Search + Investors filter
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onSubmitted: (_) => _reload(),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search),
                                hintText: 'Numéro, code ou ID…',
                                suffixIcon: _searchController.text.isEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.arrow_forward),
                                        onPressed: _reload,
                                      )
                                    : IconButton(
                                        icon: const Icon(Icons.close),
                                        onPressed: () {
                                          _searchController.clear();
                                          _reload();
                                        },
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            label: const Text('Investisseurs'),
                            selected: _investorsOnly,
                            onSelected: (v) =>
                                setState(() => _investorsOnly = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Segmented Level Tabs: Niv. 1 / Niv. 2 / Niv. 3
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDF1F7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            _levelTab(1, 'Niv. 1 ($lv1Count)'),
                            _levelTab(2, 'Niv. 2 ($lv2Count)'),
                            _levelTab(3, 'Niv. 3 ($lv3Count)'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Selected level summary card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFE3ECF8),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.groups_outlined,
                                  color: Color(0xFF144B8B),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Niveau $_selectedLevel',
                                      style: const TextStyle(
                                        color: adminMuted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${visibleMembers.length} membre${visibleMembers.length > 1 ? 's' : ''}',
                                      style: const TextStyle(
                                        color: adminInk,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const Text(
                                    'Total investi',
                                    style: TextStyle(
                                      color: adminMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    _formatMoney(levelInvestment),
                                    style: const TextStyle(
                                      color: Color(0xFF144B8B),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (visibleMembers.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: AdminEmptyState(
                            icon: Icons.person_search_outlined,
                            title: 'Aucun membre dans ce niveau',
                            message:
                                'Changez de niveau ou ajustez votre recherche.',
                          ),
                        )
                      else
                        for (final member in visibleMembers)
                          _memberCard(member),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _levelCounter(String label, int count, {required bool highlight}) =>
      Expanded(
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: highlight ? const Color(0xFF144B8B) : adminInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: adminMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  Widget _levelTab(int level, String label) {
    final selected = _selectedLevel == level;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedLevel = level),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? adminInk : adminMuted,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _memberCard(Map<String, dynamic> member) {
    final memberId = member['id']?.toString() ?? '';
    final phone = (member['account_phone'] ?? member['telephone'] ?? '')
        .toString()
        .trim();
    final pays = member['pays']?.toString().trim() ?? '';
    final activeProducts = ((member['active_products'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final hasActiveProduct = activeProducts.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: memberId.isEmpty
            ? null
            : () => showAdminUserProfile(context, memberId),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      phone.isNotEmpty ? 'User_$phone' : 'Compte utilisateur',
                      style: const TextStyle(
                        color: adminInk,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: hasActiveProduct
                          ? const Color(0xFF144B8B)
                          : const Color(0xFF6B7785),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      hasActiveProduct ? 'Produit actif' : 'Sans produit',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (phone.isNotEmpty) phone,
                  if (pays.isNotEmpty) pays,
                  if (member['code_invitation'] != null)
                    'Code : ${member['code_invitation']}',
                ].join(' · '),
                style: const TextStyle(color: adminMuted, fontSize: 12),
              ),
              const SizedBox(height: 2),
              Text(
                'Inscrit le ${_formatDate(member['created_at'])}',
                style: const TextStyle(color: adminMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F4FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.trending_up,
                      color: Color(0xFF144B8B),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Total investi',
                            style: TextStyle(color: adminMuted, fontSize: 12),
                          ),
                          Text(
                            _formatMoney(member['valeur_produits']),
                            style: const TextStyle(
                              color: Color(0xFF144B8B),
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Dépôts',
                          style: TextStyle(color: adminMuted, fontSize: 12),
                        ),
                        Text(
                          _formatMoney(member['tt_recharge']),
                          style: const TextStyle(
                            color: adminInk,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (activeProducts.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Produits achetés :',
                  style: TextStyle(
                    color: adminInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final product in activeProducts)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF6DC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            product['nom']?.toString() ?? 'Produit',
                            style: const TextStyle(
                              color: adminInk,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          _formatMoney(product['montant']),
                          style: const TextStyle(
                            color: adminInk,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF144B8B),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Actif',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
