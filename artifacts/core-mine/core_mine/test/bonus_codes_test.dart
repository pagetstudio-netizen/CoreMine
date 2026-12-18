import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:core_mine/bonus/bonus_code_button.dart';
import 'package:core_mine/admin/admin_bonus_codes_tab.dart';

void main() {
  testWidgets('44px bonus bubble validates input and credits only once',
      (tester) async {
    var calls = 0;
    var refreshed = 0;
    final result = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      floatingActionButton: BonusCodeButton(
        onRedeemed: () => refreshed++,
        redeemCode: (code) {
          expect(code, 'CORE-TEST');
          calls++;
          return result.future;
        },
      ),
    )));
    expect(tester.getSize(find.byType(Image)), const Size(44, 44));
    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName ==
              'assets/images/bonus_dialog_cm.png'),
      findsOneWidget,
    );
    await tester.tap(find.text('Valider le code'));
    await tester.pump();
    expect(find.text('Veuillez saisir un code.'), findsOneWidget);
    expect(calls, 0);
    await tester.enterText(find.byType(TextFormField), ' core-test ');
    await tester.tap(find.text('Valider le code'));
    await tester.pump();
    expect(calls, 1);
    result.complete({'amount': 500, 'balance': 700});
    await tester.pumpAndSettle();
    expect(find.text('Bonus crédité'), findsOneWidget);
    expect(find.text('+500 FCFA'), findsOneWidget);
    expect(refreshed, 1);
    expect(find.text('Valider le code'), findsNothing);
    await tester.tap(find.text('Terminé'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('used bonus error stays visible without refreshing balance',
      (tester) async {
    var refreshed = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      floatingActionButton: BonusCodeButton(
        onRedeemed: () => refreshed = true,
        redeemCode: (_) async => throw StateError('bonus_code_already_used'),
      ),
    )));
    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'CORE-TEST');
    await tester.tap(find.text('Valider le code'));
    await tester.pumpAndSettle();
    expect(find.text('Vous avez déjà utilisé ce code bonus.'), findsOneWidget);
    expect(refreshed, false);
  });

  testWidgets('admin creates generated code and confirms deletion',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final rows = <Map<String, dynamic>>[];
    var created = 0;
    var deleted = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AdminBonusCodesTab(
        loadCodes: () async => List.of(rows),
        createCode: ({required amount, required maxActivations, code}) async {
          expect(amount, 500);
          expect(maxActivations, 3);
          expect(code, isNull);
          created++;
          final row = <String, dynamic>{
            'id': 'test-id',
            'code': 'CORE-TEST',
            'amount': amount,
            'max_activations': maxActivations,
            'activation_count': 0,
            'active': true,
          };
          rows.add(row);
          return row;
        },
        deleteCode: (id) async {
          expect(id, 'test-id');
          deleted++;
          rows.clear();
          return true;
        },
      ),
    )));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '500');
    await tester.enterText(fields.at(1), '3');
    await tester.ensureVisible(find.text('Créer le code'));
    await tester.tap(find.text('Créer le code'));
    await tester.pumpAndSettle();
    expect(created, 1);
    expect(find.text('CORE-TEST'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Désactiver le code'));
    await tester.tap(find.byTooltip('Désactiver le code'));
    await tester.pumpAndSettle();
    expect(deleted, 0);
    expect(find.textContaining('ne seront pas annulés'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(deleted, 0);
    await tester.tap(find.byTooltip('Désactiver le code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Désactiver'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.text('CORE-TEST'), findsNothing);
  });
}
