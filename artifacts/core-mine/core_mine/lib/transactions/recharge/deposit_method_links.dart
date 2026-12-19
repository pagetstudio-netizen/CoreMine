import 'package:flutter/material.dart';
import '/custom_code/country_payment_directory.dart';

typedef CountryOperatorLoader = Future<List<Map<String, dynamic>>> Function();

class DepositMethodLinks extends StatelessWidget {
  const DepositMethodLinks({
    super.key,
    required this.onSelected,
    this.onCryptoSelected,
    this.loadOperators,
  });

  final ValueChanged<Map<String, dynamic>> onSelected;
  final VoidCallback? onCryptoSelected;
  final CountryOperatorLoader? loadOperators;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: loadOperators?.call() ??
          CountryPaymentDirectory.currentUserOperators(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Impossible de charger les moyens de paiement de votre pays.',
              style: TextStyle(color: Colors.white70),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final operators = snapshot.data ?? const <Map<String, dynamic>>[];
        return Column(
          children: [
            for (final operator in operators)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Material(
                  color: const Color(0xC014181B),
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey('deposit-${operator['id']}'),
                    leading: _OperatorIcon(operator['logo']?.toString()),
                    title: Text(
                      operator['reseau']?.toString() ?? '',
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      operator['numero_depot']?.toString().isNotEmpty == true
                          ? 'Compte de réception configuré'
                          : 'Détails du paiement à demander au service client',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: Colors.white,
                    ),
                    onTap: () => onSelected(operator),
                  ),
                ),
              ),
            if (onCryptoSelected != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Material(
                  color: const Color(0xC014181B),
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: const ValueKey('deposit-usdt'),
                    leading: const CircleAvatar(
                      backgroundColor: Colors.white,
                      child: Icon(Icons.currency_bitcoin, color: Colors.black),
                    ),
                    title: const Text(
                      'USDT',
                      style: TextStyle(color: Colors.white),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: Colors.white,
                    ),
                    onTap: onCryptoSelected,
                  ),
                ),
              ),
            if (operators.isEmpty && onCryptoSelected == null)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Aucun opérateur actif pour votre pays.',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OperatorIcon extends StatelessWidget {
  const _OperatorIcon(this.logo);

  final String? logo;

  @override
  Widget build(BuildContext context) {
    final value = logo?.trim() ?? '';
    return CircleAvatar(
      backgroundColor: Colors.white,
      foregroundImage: value.isEmpty ? null : NetworkImage(value),
      child: value.isEmpty
          ? const Icon(Icons.account_balance_wallet_outlined,
              color: Colors.black)
          : null,
    );
  }
}
