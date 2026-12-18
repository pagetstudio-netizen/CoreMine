import 'dart:async';
import 'package:core_mine/admin/admin_access_button.dart';
import 'package:core_mine/admin/admin_transaction_search.dart';
import 'package:core_mine/admin/admin_user_id.dart';
import 'package:core_mine/admin/admin_user_profile_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget shell(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  for (final allowed in [false, true]) {
    testWidgets('admin entry visible only for confirmed membership $allowed',
        (tester) async {
      var opened = false;
      await tester.pumpWidget(shell(AdminAccessButton(
        membership: Future.value(allowed),
        onOpen: () => opened = true,
        onRetry: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Panel administrateur'),
          allowed ? findsOneWidget : findsNothing);
      if (allowed) {
        await tester.tap(find.byTooltip('Panel administrateur'));
        expect(opened, isTrue);
      }
    });
  }

  testWidgets('membership error offers retry but never an admin entry',
      (tester) async {
    var retried = false;
    final membership = Completer<bool>();
    await tester.pumpWidget(shell(AdminAccessButton(
      membership: membership.future,
      onOpen: () {},
      onRetry: () => retried = true,
    )));
    membership.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Panel administrateur'), findsNothing);
    await tester.tap(find.byTooltip('Revérifier les accès'));
    expect(retried, isTrue);
  });

  testWidgets('copy uses the complete user ID and does not open the profile',
      (tester) async {
    const id = '11111111-2222-3333-4444-555555555555';
    String? copied;
    var opened = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(shell(AdminUserId(
      userId: id, onOpen: () => opened = true,
    )));
    await tester.tap(find.byTooltip('Copier l’identifiant complet'));
    await tester.pump();
    expect(copied, id);
    expect(opened, isFalse);
    await tester.tap(find.byTooltip('Voir le profil'));
    expect(opened, isTrue);
  });

  testWidgets('transaction search debounces typing and clears immediately',
      (tester) async {
    final searches = <String>[];
    await tester.pumpWidget(shell(
        AdminTransactionSearch(onSearch: searches.add)));
    await tester.enterText(find.byType(TextField), 'client');
    await tester.pump(const Duration(milliseconds: 200));
    expect(searches, isEmpty);
    await tester.enterText(find.byType(TextField), 'client@example.test');
    await tester.pump(const Duration(milliseconds: 350));
    expect(searches, ['client@example.test']);
    await tester.tap(find.byTooltip('Effacer la recherche'));
    expect(searches.last, '');
    expect(find.text('client@example.test'), findsNothing);
  });

  testWidgets('profile sheet loads the selected account and closes',
      (tester) async {
    const id = '11111111-2222-3333-4444-555555555555';
    await tester.pumpWidget(shell(Builder(
      builder: (context) => TextButton(
        child: const Text('Compte utilisateur'),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => AdminUserProfileSheet(
            userId: id,
            load: () async => {
              'profile': {
                'id': id, 'email': 'client@example.test', 'solde': 4500,
                'whatsapp': '+237690123456', 'pays': null,
                'is_banned': false, 'bonus_streak_day': 3,
              },
              'account': {'last_sign_in_at': null},
              'bankcard': {
                'nom_client': 'Client de test',
                'numero': '690123456', 'methode': 'MTN mobile Money',
              },
            },
          ),
        ),
      ),
    )));
    await tester.tap(find.text('Compte utilisateur'));
    await tester.pumpAndSettle();
    expect(find.text('Profil de l’utilisateur'), findsOneWidget);
    expect(find.text('client@example.test'), findsOneWidget);
    expect(find.text('4500'), findsOneWidget);
    expect(find.text('+237690123456'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('MTN mobile Money'), 300,
        scrollable: find.descendant(
          of: find.byType(AdminProfileDetails),
          matching: find.byType(Scrollable),
        ).first);
    expect(find.text('MTN mobile Money'), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('Profil de l’utilisateur'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile errors are explicit and retryable', (tester) async {
    var calls = 0;
    await tester.pumpWidget(shell(AdminUserProfileSheet(
      userId: 'test',
      load: () async {
        calls++;
        if (calls == 1) throw StateError('admin_only');
        return {'profile': {'email': 'client@example.test'}};
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Profil indisponible'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('client@example.test'), findsOneWidget);
    expect(calls, 2);
  });
}
