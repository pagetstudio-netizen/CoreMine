import 'package:flutter/material.dart';

/// Direct access to the existing deposit instructions, without a network wait.
class DepositMethodLinks extends StatelessWidget {
  const DepositMethodLinks({super.key, required this.onSelected});

  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final method in const [
          ('mtn', 'MTN Mobile Money', 'assets/images/deposit_mtn.png'),
          ('orange', 'Orange Money', 'assets/images/deposit_orange.png'),
          ('usdt', 'USDT', 'assets/images/deposit_usdt.png'),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Material(
              color: const Color(0xC014181B),
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                key: ValueKey('deposit-${method.$1}'),
                leading: ClipOval(
                  child: ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Image.asset(
                        method.$3,
                        width: 30,
                        height: 30,
                        fit: BoxFit.contain,
                        semanticLabel: method.$2,
                      ),
                    ),
                  ),
                ),
                title: Text(method.$2,
                    style: const TextStyle(color: Colors.white)),
                trailing: const Icon(Icons.chevron_right, color: Colors.white),
                onTap: () => onSelected(method.$1),
              ),
            ),
          ),
      ],
    );
  }
}
