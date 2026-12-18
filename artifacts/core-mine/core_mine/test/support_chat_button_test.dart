import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:core_mine/support/support_chat_button.dart';
import 'package:core_mine/support/support_chat_thread.dart';

void main() {
  testWidgets('unread badge polls, hides at zero and caps large counts',
      (tester) async {
    var count = 3;
    var fail = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        floatingActionButton: SupportChatButton(
          loadUnreadCount: () async {
            if (fail) throw StateError('network_unavailable');
            return count;
          },
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    final badge = tester
        .widget<Container>(find.byKey(const ValueKey('support-unread-badge')));
    expect((badge.decoration as BoxDecoration).color, const Color(0xFF16A34A));
    count = 105;
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('99+'), findsOneWidget);
    fail = true;
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('99+'), findsOneWidget);
    fail = false;
    count = 0;
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.byKey(const ValueKey('support-unread-badge')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opening a failed chat does not mark unread replies as read',
      (tester) async {
    var count = 7;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        floatingActionButton:
            SupportChatButton(loadUnreadCount: () async => count),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(find.text('7'), findsOneWidget);
    // A successful server read, not opening the sheet, clears the badge.
    count = 0;
    tester
        .widget<SupportChatThread>(find.byType(SupportChatThread))
        .onMessagesRead!();
    await tester.pump();
    expect(find.byKey(const ValueKey('support-unread-badge')), findsNothing);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('support bubble is 44px and opens and closes the chat',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        floatingActionButton: SupportChatButton(),
      ),
    ));
    final image = find.descendant(
      of: find.byType(SupportChatButton),
      matching: find.byType(Image),
    );
    expect(tester.getSize(image), const Size(44, 44));
    final material = tester.widget<Material>(find.descendant(
      of: find.byType(SupportChatButton),
      matching: find.byType(Material),
    ));
    expect(material.shape, isA<CircleBorder>());
    await tester.tap(image);
    await tester.pumpAndSettle();
    expect(find.byType(SupportChatThread), findsOneWidget);
    expect(find.text('Service client'), findsOneWidget);
    // No auth is bypassed: this isolated test checks only opening/closing.
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportChatThread), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
