import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Always copies the complete identifier, even in a compact display.
class AdminUserId extends StatelessWidget {
  const AdminUserId({
    super.key,
    required this.userId,
    this.onOpen,
  });

  final String userId;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton(
            tooltip: 'Copier l’identifiant complet',
            icon: const Icon(Icons.copy_outlined, size: 17),
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: userId));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Identifiant copié.')),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Copie impossible.')),
                  );
                }
              }
            },
          ),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'ID : $userId',
                  softWrap: true,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
          if (onOpen != null)
            IconButton(
              tooltip: 'Voir le profil',
              onPressed: onOpen,
              icon: const Icon(Icons.person_search_outlined, size: 19),
            ),
        ],
      );
}
