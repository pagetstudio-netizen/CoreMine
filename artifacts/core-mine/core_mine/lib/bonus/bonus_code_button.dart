import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';

typedef BonusCodeRedeemer = Future<Map<String, dynamic>> Function(String code);

/// Compact entry point for redeeming a promotional bonus code.
class BonusCodeButton extends StatelessWidget {
  const BonusCodeButton({
    super.key,
    this.onRedeemed,
    this.redeemCode,
  });

  final VoidCallback? onRedeemed;

  /// Optional RPC override for isolated widget tests.
  final BonusCodeRedeemer? redeemCode;

  Future<Map<String, dynamic>> _redeem(String code) async {
    if (redeemCode != null) return redeemCode!(code);
    final result = await SupaFlow.client.rpc(
      'redeem_bonus_code',
      params: {'p_code': code},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Utiliser un code bonus',
        child: Material(
          color: const Color(0xFF25221B),
          elevation: 4,
          shape: const CircleBorder(
            side: BorderSide(color: Color(0xFFD6A83D), width: 1.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => _RedeemBonusDialog(
                redeemCode: _redeem,
                onRedeemed: onRedeemed,
              ),
            ),
            child: Image.asset(
              'assets/images/bonus_code_icon.png',
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              semanticLabel: 'Utiliser un code bonus',
            ),
          ),
        ),
      );
}

class _RedeemBonusDialog extends StatefulWidget {
  const _RedeemBonusDialog({
    required this.redeemCode,
    this.onRedeemed,
  });

  final BonusCodeRedeemer redeemCode;
  final VoidCallback? onRedeemed;

  @override
  State<_RedeemBonusDialog> createState() => _RedeemBonusDialogState();
}

class _RedeemBonusDialogState extends State<_RedeemBonusDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _submitting = false;
  int? _creditedAmount;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String _friendlyError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('too_many_bonus_attempts') ||
        message.contains('too many requests') ||
        message.contains('429')) {
      return 'Trop de tentatives. Veuillez attendre une minute avant de réessayer.';
    }
    if (message.contains('bonus_code_invalid')) {
      return 'Ce code bonus n’est pas valide.';
    }
    if (message.contains('bonus_code_exhausted')) {
      return 'Ce code bonus a déjà atteint sa limite d’utilisation.';
    }
    if (message.contains('bonus_code_already_used')) {
      return 'Vous avez déjà utilisé ce code bonus.';
    }
    if (message.contains('profile_not_found')) {
      return 'Votre profil est introuvable. Veuillez contacter le support.';
    }
    if (message.contains('balance_precision_limit')) {
      return 'Votre solde ne peut pas recevoir ce bonus. Veuillez contacter le support.';
    }
    return 'Impossible d’utiliser ce code pour le moment. Réessayez.';
  }

  Future<void> _submit() async {
    if (_submitting || _creditedAmount != null) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result =
          await widget.redeemCode(_codeController.text.trim().toUpperCase());
      final amount = (result['amount'] as num).toInt();
      if (!mounted) return;
      setState(() => _creditedAmount = amount);
      widget.onRedeemed?.call();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE2B84C);
    const panel = Color(0xFF17191A);
    final success = _creditedAmount;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 21, 22, 20),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: 0.5)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 28,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: success != null
              ? _successContent(success, gold)
              : _formContent(gold),
        ),
      ),
    );
  }

  Widget _formContent(Color gold) => Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _dialogHeader(gold),
            const SizedBox(height: 9),
            const Text(
              'Saisissez votre code pour recevoir votre bonus.',
              style: TextStyle(color: Color(0xFFB9B6AF), height: 1.45),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _codeController,
              enabled: !_submitting,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              style: const TextStyle(
                color: Color(0xFFF6F1E6),
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                labelText: 'Code bonus',
                hintText: 'Ex. CORE-2025',
                labelStyle: const TextStyle(color: Color(0xFFB9B6AF)),
                hintStyle: const TextStyle(color: Color(0xFF74716A)),
                filled: true,
                fillColor: const Color(0xFF222526),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: const BorderSide(color: Color(0xFF454239)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: BorderSide(color: gold, width: 1.4),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: const BorderSide(color: Color(0xFFE07869)),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: const BorderSide(color: Color(0xFFE07869)),
                ),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Veuillez saisir un code.'
                  : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline,
                      size: 17, color: Color(0xFFE07869)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: Color(0xFFF0A195),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed:
                        _submitting ? null : () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFCCC7BB),
                      minimumSize: const Size(0, 46),
                    ),
                    child: const Text('Annuler'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: const Color(0xFF211B0D),
                      disabledBackgroundColor: gold.withValues(alpha: 0.55),
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF211B0D),
                            ),
                          )
                        : const Text(
                            'Valider le code',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  Widget _successContent(int amount, Color gold) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: gold.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, color: gold, size: 31),
          ),
          const SizedBox(height: 15),
          const Text(
            'Bonus crédité',
            style: TextStyle(
              color: Color(0xFFF6F1E6),
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '+${_formatAmount(amount)} FCFA',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: gold,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Le montant a été ajouté à votre solde.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFB9B6AF), height: 1.4),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: gold,
                foregroundColor: const Color(0xFF211B0D),
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              child: const Text('Terminé'),
            ),
          ),
        ],
      );

  Widget _dialogHeader(Color gold) => Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: gold.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Image.asset(
              'assets/images/bonus_dialog_cm.png',
              fit: BoxFit.contain,
              semanticLabel: 'Core Mine',
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Text(
              'Code bonus',
              style: TextStyle(
                color: Color(0xFFF6F1E6),
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: _submitting ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: Color(0xFFB9B6AF), size: 20),
          ),
        ],
      );

  String _formatAmount(int amount) {
    final digits = amount.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
