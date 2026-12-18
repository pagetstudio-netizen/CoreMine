import 'package:core_mine/transactions/recharge/deposit_method_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('all three deposit pages have independent working links',
      (tester) async {
    final selected = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DepositMethodLinks(onSelected: selected.add),
      ),
    ));

    expect(find.text('MTN Mobile Money'), findsOneWidget);
    expect(find.text('Orange Money'), findsOneWidget);
    expect(find.text('USDT'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(3));
    expect(
      tester.widgetList<Image>(find.byType(Image)).map(
            (image) => (image.image as AssetImage).assetName,
          ),
      [
        'assets/images/deposit_mtn.png',
        'assets/images/deposit_orange.png',
        'assets/images/deposit_usdt.png',
      ],
    );
    for (final route in ['mtn', 'orange', 'usdt']) {
      await tester.tap(find.byKey(ValueKey('deposit-$route')));
      await tester.pump();
    }
    expect(selected, ['mtn', 'orange', 'usdt']);
  });
}
