import 'package:flutter/material.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/custom_code/country_runtime.dart';
import '/utils/whatsapp_contact.dart';

class GainsCmWidget extends StatefulWidget {
  const GainsCmWidget({super.key});

  static String routeName = 'gains_cm';
  static String routePath = '/gainsCm';

  @override
  State<GainsCmWidget> createState() => _GainsCmWidgetState();
}

class _GainsCmWidgetState extends State<GainsCmWidget> {
  static const _tiers = <_AgentTier>[
    _AgentTier(level: 1, usersRequired: 10, monthlySalary: 20000),
    _AgentTier(level: 2, usersRequired: 20, monthlySalary: 50000),
    _AgentTier(level: 3, usersRequired: 50, monthlySalary: 100000),
    _AgentTier(level: 4, usersRequired: 100, monthlySalary: 150000),
    _AgentTier(level: 5, usersRequired: 200, monthlySalary: 300000),
  ];

  late Future<int> _activeLevelOneUsersFuture;
  int? _contactingTier;

  @override
  void initState() {
    super.initState();
    _activeLevelOneUsersFuture = _loadActiveLevelOneUsers();
  }

  Future<int> _loadActiveLevelOneUsers() async {
    if (currentUserUid.isEmpty) {
      throw StateError('agent_authentication_required');
    }

    final result = await SupaFlow.client.rpc(
      'get_agent_level1_product_user_count',
    );
    if (result is! num || result < 0) {
      throw StateError('agent_count_unavailable');
    }
    return result.toInt();
  }

  void _retryCount() {
    setState(() {
      _activeLevelOneUsersFuture = _loadActiveLevelOneUsers();
    });
  }

  Future<void> _contactSupport(_AgentTier tier, int userCount) async {
    if (_contactingTier != null) return;
    setState(() => _contactingTier = tier.level);

    try {
      final serviceRows = await ServiceTable().querySingleRow(
        queryFn: (query) => query.order('id', ascending: false),
      );
      final contact =
          serviceRows.isNotEmpty ? serviceRows.first.whatsapp : null;
      final url = buildWhatsAppUrl(
        contact,
        message:
            'Bonjour, je souhaite demander le versement de mon salaire mensuel d’Agent. '
            'Palier ${tier.level} atteint : ${tier.usersRequired} filleuls directs '
            'de niveau 1 avec un produit actif. '
            'Progression actuelle : $userCount utilisateurs. '
            'Salaire mensuel demandé : ${_formatAmount(tier.monthlySalary)} ${CountryRuntime.currencySymbol}.',
      );

      if (url == null) {
        throw StateError('agent_support_contact_unavailable');
      }
      await launchURL(url);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible de contacter le service client pour le moment.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _contactingTier = null);
    }
  }

  String _formatAmount(int amount) {
    final digits = amount.toString();
    final result = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) result.write(' ');
      result.write(digits[i]);
    }
    return result.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101820),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101820),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Retour',
          onPressed: () => context.safePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text(
          'Avantages Agent',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
      ),
      body: FutureBuilder<int>(
        future: _activeLevelOneUsersFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      color: Color(0xFFF2B90C),
                      size: 42,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Impossible de charger votre progression Agent.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _retryCount,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFFF2B90C)),
            );
          }

          final userCount = snapshot.data!;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF27394A), Color(0xFF18232D)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF43566A)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Construisez une grande équipe',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Les Agents peuvent demander leur salaire mensuel en fin de mois lorsqu’ils atteignent un palier.',
                        style: TextStyle(
                          color: Colors.white70,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(
                            Icons.groups_2_outlined,
                            color: Color(0xFFF2B90C),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$userCount filleul${userCount == 1 ? '' : 's'} direct${userCount == 1 ? '' : 's'} avec un produit actif',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Paliers de salaire',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                for (final tier in _tiers) ...[
                  _buildTierCard(tier, userCount),
                  const SizedBox(height: 12),
                ],
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Le nombre affiché correspond à vos filleuls directs de niveau 1 qui possèdent au moins un produit encore actif.',
                    style: TextStyle(color: Colors.white54, height: 1.4),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTierCard(_AgentTier tier, int userCount) {
    final isReached = userCount >= tier.usersRequired;
    final progress = (userCount / tier.usersRequired).clamp(0.0, 1.0);
    final isContacting = _contactingTier == tier.level;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2631),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isReached ? const Color(0xFF2ECC71) : const Color(0xFF344452),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Palier ${tier.level}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (isReached)
                const Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('Atteint'),
                  labelStyle: TextStyle(
                    color: Color(0xFF8EF0B0),
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Color(0x332ECC71),
                  side: BorderSide(color: Color(0x662ECC71)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${_formatAmount(tier.monthlySalary)} ${CountryRuntime.currencySymbol} / mois',
            style: const TextStyle(
              color: Color(0xFFF2B90C),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$userCount / ${tier.usersRequired} utilisateurs avec produit',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              Text(
                '${(progress * 100).round()}%',
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: const Color(0xFF344452),
              valueColor: AlwaysStoppedAnimation<Color>(
                isReached ? const Color(0xFF2ECC71) : const Color(0xFFF2B90C),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isReached && _contactingTier == null
                  ? () => _contactSupport(tier, userCount)
                  : null,
              icon: isContacting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.support_agent),
              label: Text(
                isContacting
                    ? 'Ouverture du contact…'
                    : isReached
                        ? 'Contacter le service client'
                        : 'Palier à atteindre',
              ),
              style: ElevatedButton.styleFrom(
                foregroundColor: Colors.black,
                backgroundColor: const Color(0xFFF2B90C),
                disabledForegroundColor: Colors.white54,
                disabledBackgroundColor: const Color(0xFF344452),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentTier {
  const _AgentTier({
    required this.level,
    required this.usersRequired,
    required this.monthlySalary,
  });

  final int level;
  final int usersRequired;
  final int monthlySalary;
}
