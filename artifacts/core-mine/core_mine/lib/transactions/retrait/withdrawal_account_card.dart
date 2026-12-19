import 'package:flutter/material.dart';

/// A Core Mine-styled summary of the customer's linked mobile-money account.
///
/// This is an account presentation card, not a bank-issued payment card.
class WithdrawalAccountCard extends StatelessWidget {
  const WithdrawalAccountCard({
    super.key,
    required this.holderName,
    required this.accountNumber,
    required this.method,
    required this.onEdit,
  });

  final String holderName;
  final String accountNumber;
  final String method;
  final VoidCallback onEdit;

  static const _ink = Color(0xFF171715);
  static const _gold = Color(0xFFD8B66A);
  static const _mutedGold = Color(0xFFB79A5A);
  static const _paper = Color(0xFFF6F0E2);

  String? get _methodAsset {
    final normalized = method.toLowerCase();
    if (normalized.contains('mtn')) return 'assets/images/deposit_mtn.png';
    if (normalized.contains('orange')) {
      return 'assets/images/deposit_orange.png';
    }
    return null;
  }

  String get _breakableAccountNumber {
    final codePoints = accountNumber.runes.toList();
    final result = StringBuffer();
    for (var index = 0; index < codePoints.length; index++) {
      result.write(String.fromCharCode(codePoints[index]));
      if ((index + 1) % 4 == 0 && index + 1 < codePoints.length) {
        result.write('\u200B');
      }
    }
    return result.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Compte de retrait lié',
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: _ink,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _gold.withValues(alpha: 0.72), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x30000000),
              blurRadius: 18,
              offset: Offset(0, 9),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Stack(
            children: [
              Positioned(
                right: -34,
                top: -48,
                child: IgnorePointer(
                  child: Container(
                    width: 170,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.12),
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 17, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _gold,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 19,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'CORE MINE',
                            style: TextStyle(
                              color: _paper,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.1,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x1FD8B66A),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Text(
                            'LIÉ',
                            style: TextStyle(
                              color: _gold,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Compte de retrait lié',
                      style: TextStyle(
                        color: Color(0xFFBEB7A8),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      holderName,
                      softWrap: true,
                      style: const TextStyle(
                        color: _paper,
                        fontSize: 19,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22221F),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0xFF3C3930)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'NUMÉRO MOBILE MONEY',
                            style: TextStyle(
                              color: _mutedGold,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.25,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Semantics(
                            label: accountNumber,
                            textDirection: TextDirection.ltr,
                            child: ExcludeSemantics(
                              child: Text(
                                _breakableAccountNumber,
                                softWrap: true,
                                style: const TextStyle(
                                  color: _paper,
                                  fontSize: 18,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.35,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 13),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: ColoredBox(
                            color: Colors.white,
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: _methodAsset == null
                                  ? const SizedBox(
                                      width: 30,
                                      height: 30,
                                      child: Icon(
                                        Icons.phone_android,
                                        color: _ink,
                                        size: 23,
                                      ),
                                    )
                                  : Image.asset(
                                      _methodAsset!,
                                      width: 30,
                                      height: 30,
                                      fit: BoxFit.contain,
                                      semanticLabel: method,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            method,
                            softWrap: true,
                            style: const TextStyle(
                              color: _paper,
                              fontSize: 14,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 15),
                      child: Divider(color: Color(0xFF3B382F), height: 1),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Un seul compte de retrait est autorisé. Vous pouvez le modifier à tout moment.',
                      softWrap: true,
                      style: TextStyle(
                        color: Color(0xFFD0C9BA),
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: onEdit,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _gold,
                          side: BorderSide(
                            color: _gold.withValues(alpha: 0.7),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        label: const Text(
                          'Modifier le compte',
                          textAlign: TextAlign.center,
                          softWrap: true,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
