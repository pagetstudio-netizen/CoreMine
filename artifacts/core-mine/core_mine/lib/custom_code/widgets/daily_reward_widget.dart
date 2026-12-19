import 'package:flutter/material.dart';
import '/custom_code/country_runtime.dart';

/// Widget de récompense journalière (streak de 7 jours).
///
/// PARAMÈTRES À CRÉER DANS FLUTTERFLOW : - width            (double,
/// optionnel) - height           (double, optionnel) - currentDay       (int)
/// -> le jour du streak en cours (1 à 7), calculé côté FlutterFlow à partir
/// de vos données Supabase (voir explication plus bas) - claimedToday (bool)
/// -> true si le serveur a déjà enregistré la réclamation aujourd'hui -
/// onClaim          (Action)   -> callback vers le RPC serveur, avec le montant
/// affiché à titre indicatif. Le serveur reste la source de vérité.
//

class DailyRewardWidget extends StatefulWidget {
  const DailyRewardWidget({
    super.key,
    this.width,
    this.height,
    required this.currentDay,
    required this.claimedToday,
    required this.onClaim,
  });

  final double? width;
  final double? height;
  final int currentDay;
  final bool claimedToday;

  /// Callback appelé quand l'utilisateur clique sur "Connecté".
  /// Le paramètre `amount` correspond au montant du jour en cours,
  /// à récupérer dans l'Action Flow FlutterFlow pour mettre à jour Supabase.
  final Future Function(int amount) onClaim;

  @override
  State<DailyRewardWidget> createState() => _DailyRewardWidgetState();
}

class _DailyRewardWidgetState extends State<DailyRewardWidget> {
  static const List<int> rewards = [10, 20, 50, 80, 150, 200, 500];
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final day = widget.currentDay.clamp(1, 7).toInt();
    final isEnglish =
        Localizations.maybeLocaleOf(context)?.languageCode == 'en';

    return Container(
      width: widget.width,
      height: widget.height,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A38),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isEnglish ? 'Daily login bonus' : 'Bonus de connexion quotidien',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(7, (i) {
                final dayNumber = i + 1;
                final isPast = dayNumber < day;
                final isCurrent = dayNumber == day;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _RewardCard(
                    amount: rewards[i],
                    dayLabel: isEnglish ? 'Day $dayNumber' : 'Jour $dayNumber',
                    isCurrent: isCurrent,
                    isPast: isPast,
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed:
                  (widget.claimedToday || _isLoading) ? null : _handleClaim,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    widget.claimedToday ? Colors.grey : const Color(0xFFF2B90C),
                padding: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Text(
                      widget.claimedToday
                          ? (isEnglish
                              ? 'Already claimed today'
                              : 'Déjà réclamé aujourd’hui')
                          : (isEnglish ? 'Claim bonus' : 'Réclamer le bonus'),
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleClaim() async {
    if (_isLoading || widget.claimedToday) return;
    setState(() => _isLoading = true);
    final day = widget.currentDay.clamp(1, 7).toInt();
    final amount = rewards[day - 1];
    final isEnglish =
        Localizations.maybeLocaleOf(context)?.languageCode == 'en';
    try {
      await widget.onClaim(amount);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEnglish
                  ? 'The $amount ${CountryRuntime.currencySymbol} bonus was added to your balance.'
                  : 'Le bonus de $amount ${CountryRuntime.currencySymbol} a été ajouté à votre solde.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        final message =
            error.toString().contains('daily_reward_already_claimed')
                ? (isEnglish
                    ? 'You have already claimed today’s bonus.'
                    : 'Vous avez déjà réclamé le bonus du jour.')
                : error.toString().contains('daily_reward_unavailable')
                    ? (isEnglish
                        ? 'The daily bonus is temporarily unavailable.'
                        : 'Le bonus quotidien est temporairement indisponible.')
                    : (isEnglish
                        ? 'Unable to claim the bonus. Please try again.'
                        : 'Impossible de réclamer le bonus. Réessaie.');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({
    required this.amount,
    required this.dayLabel,
    required this.isCurrent,
    required this.isPast,
  });

  final int amount;
  final String dayLabel;
  final bool isCurrent;
  final bool isPast;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isCurrent
            ? const Color(0xFF2ECC71).withOpacity(0.15)
            : Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCurrent ? const Color(0xFF2ECC71) : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Opacity(
            opacity: isPast ? 0.35 : 1,
            child: const Icon(
              Icons.monetization_on,
              color: Color(0xFFF2B90C),
              size: 18,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$amount',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          Text(
            dayLabel,
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
// Set your widget name, define your parameter, and then add the
// boilerplate code using the `</>` button on the right!
