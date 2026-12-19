import 'package:core_mine/transactions/recharge/deposit_method_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows operators from the selected country configuration',
      (tester) async {
    final selected = <Map<String, dynamic>>[];
    var cryptoSelected = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DepositMethodLinks(
          onSelected: selected.add,
          onCryptoSelected: () => cryptoSelected = true,
          loadOperators: () async => [
            {
              'id': 42,
              'reseau': 'Wave',
              'logo': null,
              'numero_depot': '0700000000',
            },
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Wave'), findsOneWidget);
    expect(find.text('MTN Mobile Money'), findsNothing);
    expect(find.text('Orange Money'), findsNothing);
    expect(find.text('USDT'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deposit-42')));
    await tester.pump();
    expect(selected.single['reseau'], 'Wave');

    await tester.tap(find.byKey(const ValueKey('deposit-usdt')));
    expect(cryptoSelected, isTrue);
  });
}
