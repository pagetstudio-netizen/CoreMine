// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility that Flutter provides. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:core_mine/custom_code/widgets/daily_reward_widget.dart';

void main() {
  testWidgets('daily bonus submits the displayed reward amount',
      (WidgetTester tester) async {
    final claimedAmounts = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyRewardWidget(
            width: 360,
            height: 200,
            currentDay: 3,
            claimedToday: false,
            onClaim: (amount) async {
              claimedAmounts.add(amount);
            },
          ),
        ),
      ),
    );

    // The widget follows the host locale, which may be English in tests.
    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pumpAndSettle();

    expect(claimedAmounts, [50]);
  });

  testWidgets('daily bonus cannot be claimed twice from the same view',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyRewardWidget(
            width: 360,
            height: 200,
            currentDay: 3,
            claimedToday: true,
            onClaim: (_) async {},
          ),
        ),
      ),
    );

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull);
  });
}
