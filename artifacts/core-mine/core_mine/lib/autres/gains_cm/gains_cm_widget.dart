import 'package:flutter/material.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/custom_code/country_runtime.dart';
import '/flutter_flow/flutter_flow_util.dart';

class GainsCmWidget extends StatefulWidget {
  const GainsCmWidget({super.key});

  static String routeName = 'gains_cm';
  static String routePath = '/gainsCm';

  @override
  State<GainsCmWidget> createState() => _GainsCmWidgetState();
}

class _GainsCmWidgetState extends State<GainsCmWidget> {
  late Future<_CmProgress> _progressFuture;
  int? _claimingLevel;

  @override
  void initState() {
    super.initState();
    _progressFuture = _loadProgress();
  }

  Future<_CmProgress> _loadProgress() async {
    if (currentUserUid.isEmpty) {
      throw StateError('cm_authentication_required');
    }
    final result = await SupaFlow.client.rpc('get_cm_level_progress');
    if (result is! Map) {
      throw StateError('cm_progress_unavailable');
    }
    final data = Map<String, dynamic>.from(result);
    final currentLevel = (data['current_level'] as num?)?.toInt() ?? 0;
    final qualifiedCount = (data['qualified_referrals'] as num?)?.toInt() ?? 0;
    final rawTiers = (data['tiers'] as List?) ?? const [];
    final tiers = rawTiers.whereType<Map>().map((entry) {
      final map = Map<String, dynamic>.from(entry);
      return _CmTier(
        fromLevel: (map['from_level'] as num?)?.toInt() ?? 0,
        toLevel: (map['to_level'] as num?)?.toInt() ?? 1,
        requiredReferrals: (map['required_referrals'] as num?)?.toInt() ?? 0,
        rewardAmount: (map['reward_amount'] as num?)?.toInt() ?? 0,
        claimed: map['claimed'] == true,
      );
    }).toList();
    return _CmProgress(
      currentLevel: currentLevel,
      qualifiedReferrals: qualifiedCount,
      tiers: tiers,
    );
  }

  void _reload() {
    setState(() {
      _progressFuture = _loadProgress();
    });
  }

  Future<void> _claimTier(_CmTier tier) async {
    if (_claimingLevel != null) return;
    setState(() => _claimingLevel = tier.toLevel);
    try {
      await SupaFlow.client.rpc(
        'claim_cm_level_reward',
        params: {'p_target_level': tier.toLevel},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF1F7A4D),
          content: Text(
            'Félicitations ! Niveau CM ${tier.toLevel} débloqué : '
            '+${_formatAmount(tier.rewardAmount)} ${CountryRuntime.currencySymbol} crédités sur votre solde.',
          ),
        ),
      );
      _reload();
    } catch (error) {
      if (!mounted) return;
      final text = error.toString();
      final message = text.contains('cm_previous_level_required')
          ? 'Réclamez d’abord le niveau CM précédent.'
          : text.contains('cm_level_already_claimed')
              ? 'Ce palier CM a déjà été réclamé.'
              : text.contains('cm_referral_threshold_not_met')
                  ? 'Vous n’avez pas encore assez de filleuls ayant déposé et acheté un produit.'
                  : 'Impossible de réclamer cette récompense pour le moment.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDA2F2F),
          content: Text(message),
        ),
      );
    } finally {
      if (mounted) setState(() => _claimingLevel = null);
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
          'Niveau CM',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
      ),
      body: FutureBuilder<_CmProgress>(
        future: _progressFuture,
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
                      'Impossible de charger votre progression Niveau CM.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _reload,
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

          final progress = snapshot.data!;
          final count = progress.qualifiedReferrals;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Récompenses Niveau CM',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x33F2B90C),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFFF2B90C),
                                ),
                              ),
                              child: Text(
                                'CM ${progress.currentLevel}',
                                style: const TextStyle(
                                  color: Color(0xFFF2B90C),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Invitez des amis qui effectuent un dépôt validé et achètent un produit pour recevoir des primes directement en argent sur votre solde.',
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
                                '$count filleul${count == 1 ? '' : 's'} direct${count == 1 ? '' : 's'} qualifié${count == 1 ? '' : 's'} (dépôt + achat)',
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
                    'Paliers de récompenses',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final tier in progress.tiers) ...[
                    _buildTierCard(tier, progress),
                    const SizedBox(height: 12),
                  ],
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Seuls vos filleuls directs ayant effectué un dépôt validé et acheté un produit (hors produits offerts par l’administrateur) sont comptabilisés.',
                      style: TextStyle(color: Colors.white54, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTierCard(_CmTier tier, _CmProgress progress) {
    final count = progress.qualifiedReferrals;
    final isReached = count >= tier.requiredReferrals;
    final isNextLevel = progress.currentLevel == tier.fromLevel;
    final canClaim = !tier.claimed && isReached && isNextLevel;
    final ratio = tier.requiredReferrals > 0
        ? (count / tier.requiredReferrals).clamp(0.0, 1.0)
        : 0.0;
    final isClaiming = _claimingLevel == tier.toLevel;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2631),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: tier.claimed
              ? const Color(0xFF2ECC71)
              : canClaim
                  ? const Color(0xFFF2B90C)
                  : const Color(0xFF344452),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'CM ${tier.fromLevel} → CM ${tier.toLevel}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (tier.claimed)
                const Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('Réclamé'),
                  labelStyle: TextStyle(
                    color: Color(0xFF8EF0B0),
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Color(0x332ECC71),
                  side: BorderSide(color: Color(0x662ECC71)),
                )
              else if (isReached)
                const Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('Atteint'),
                  labelStyle: TextStyle(
                    color: Color(0xFFF2B90C),
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Color(0x33F2B90C),
                  side: BorderSide(color: Color(0x66F2B90C)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '+${_formatAmount(tier.rewardAmount)} ${CountryRuntime.currencySymbol}',
            style: const TextStyle(
              color: Color(0xFFF2B90C),
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$count / ${tier.requiredReferrals} invités avec dépôt et achat',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              Text(
                '${(ratio * 100).round()}%',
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
              value: ratio,
              minHeight: 8,
              backgroundColor: const Color(0xFF344452),
              valueColor: AlwaysStoppedAnimation<Color>(
                tier.claimed || isReached
                    ? const Color(0xFF2ECC71)
                    : const Color(0xFFF2B90C),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed:
                  canClaim && _claimingLevel == null ? () => _claimTier(tier) : null,
              icon: isClaiming
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Icon(
                      tier.claimed
                          ? Icons.check_circle
                          : canClaim
                              ? Icons.card_giftcard
                              : Icons.lock_outline,
                    ),
              label: Text(
                isClaiming
                    ? 'Crédit en cours…'
                    : tier.claimed
                        ? 'Prime déjà reçue'
                        : canClaim
                            ? 'Réclamer ${_formatAmount(tier.rewardAmount)} ${CountryRuntime.currencySymbol}'
                            : isReached && !isNextLevel
                                ? 'Réclamez d’abord CM ${tier.fromLevel}'
                                : 'Invitez ${tier.requiredReferrals} amis qualifiés',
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

class _CmProgress {
  const _CmProgress({
    required this.currentLevel,
    required this.qualifiedReferrals,
    required this.tiers,
  });

  final int currentLevel;
  final int qualifiedReferrals;
  final List<_CmTier> tiers;
}

class _CmTier {
  const _CmTier({
    required this.fromLevel,
    required this.toLevel,
    required this.requiredReferrals,
    required this.rewardAmount,
    required this.claimed,
  });

  final int fromLevel;
  final int toLevel;
  final int requiredReferrals;
  final int rewardAmount;
  final bool claimed;
}
