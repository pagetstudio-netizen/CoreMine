import 'package:flutter/material.dart';

class AdminAccessButton extends StatelessWidget {
  const AdminAccessButton({
    super.key,
    required this.membership,
    required this.onOpen,
    required this.onRetry,
  });

  final Future<bool> membership;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: membership,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return IconButton(
              tooltip: 'Revérifier les accès',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
            );
          }
          if (snapshot.connectionState != ConnectionState.done ||
              snapshot.data != true) {
            return const SizedBox.shrink();
          }
          return IconButton(
            tooltip: 'Panel administrateur',
            onPressed: onOpen,
            icon: const Icon(Icons.admin_panel_settings_outlined),
            color: const Color(0xFFF2B90C),
          );
        },
      );
}
