import 'package:core_mine/transactions/retrait/withdrawal_account_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSubject({
    required String holderName,
    required String accountNumber,
    required String method,
    required VoidCallback onContactSupport,
    double textScale = 1,
    double width = 320,
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 800),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Center(
            child: SizedBox(
              width: width - 32,
              child: WithdrawalAccountCard(
                holderName: holderName,
                accountNumber: accountNumber,
                method: method,
                onContactSupport: onContactSupport,
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows the linked account details and original help copy',
      (tester) async {
    const number = '+237 690 12 34 56';
    await tester.pumpWidget(buildSubject(
      holderName: 'Amina Nguemo',
      accountNumber: number,
      method: 'Orange Money',
      onContactSupport: () {},
    ));

    expect(find.text('Compte de retrait lié'), findsOneWidget);
    expect(find.text('Amina Nguemo'), findsOneWidget);
    expect(find.bySemanticsLabel(number), findsOneWidget);
    expect(find.text('Orange Money'), findsOneWidget);
    expect(
      find.text(
        'Pour modifier ou supprimer ce compte, contacte le service client.',
      ),
      findsOneWidget,
    );
    expect(find.text('Contacter le service client'), findsOneWidget);
  });

  testWidgets('support action calls the supplied callback', (tester) async {
    var called = false;
    await tester.pumpWidget(buildSubject(
      holderName: 'Amina Nguemo',
      accountNumber: '690123456',
      method: 'MTN mobile Money',
      onContactSupport: () => called = true,
    ));

    await tester.tap(find.text('Contacter le service client'));
    expect(called, isTrue);
  });

  testWidgets('long holder names remain visible without horizontal overflow',
      (tester) async {
    const longName =
        'Nadege Mbarga Ngono Mballa Etoundi Njikam Mvondo';
    await tester.pumpWidget(buildSubject(
      holderName: longName,
      accountNumber: '69012345678901234567890',
      method: 'Orange Money',
      onContactSupport: () {},
      width: 320,
    ));

    expect(find.text(longName), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports increased text scaling at a narrow width',
      (tester) async {
    const number = '690123456789012345678901234567';
    await tester.pumpWidget(buildSubject(
      holderName: 'Nadege Mbarga Ngono Etoundi',
      accountNumber: number,
      method: 'MTN mobile Money',
      onContactSupport: () {},
      textScale: 1.8,
      width: 320,
    ));

    expect(find.text('Nadege Mbarga Ngono Etoundi'), findsOneWidget);
    expect(find.bySemanticsLabel(number), findsOneWidget);
    expect(find.text('MTN mobile Money'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
