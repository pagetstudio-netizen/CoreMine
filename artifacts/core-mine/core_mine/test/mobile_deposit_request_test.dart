import 'dart:async';
import 'package:core_mine/transactions/recharge/mobile_deposit_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deposit number is mandatory and normalized', () {
    expect(isValidDepositNumber(''), isFalse);
    expect(isValidDepositNumber('abc123456'), isFalse);
    expect(isValidDepositNumber('123'), isFalse);
    expect(isValidDepositNumber('+237 690-123-456'), isTrue);
    expect(normalizeDepositNumber('+237 690-123-456'), '+237690123456');
  });

  for (final network in ['MTN', 'Orange']) {
    test('$network sends actual amount, number and network', () async {
      Map<String, dynamic>? sent;
      final saved = await MobileDepositRequest().submit(
        amount: 16500,
        number: '690 123 456',
        network: network,
        send: (params) async {
          sent = params;
          return 42;
        },
      );
      expect(saved, isTrue);
      expect(sent!['p_amount'], 16500);
      expect(sent!['p_numero_compte'], '690123456');
      expect(sent!['p_reseau'], network);
      expect(sent!['p_request_id'], isNotEmpty);
    });
  }

  test('invalid amount and number never reach the database', () async {
    var calls = 0;
    Future<int> send(Map<String, dynamic> params) async => ++calls;
    for (final amount in [null, 0, 2999]) {
      await expectLater(
        MobileDepositRequest().submit(
          amount: amount, number: '690123456', network: 'MTN', send: send),
        throwsFormatException,
      );
    }
    await expectLater(
      MobileDepositRequest().submit(
        amount: 3000, number: '', network: 'Orange', send: send),
      throwsFormatException,
    );
    expect(calls, 0);
  });

  test('concurrent taps are ignored and failed retries keep request identity',
      () async {
    final request = MobileDepositRequest();
    final pending = Completer<int>();
    final sent = <Map<String, dynamic>>[];
    Future<dynamic> send(Map<String, dynamic> params) {
      sent.add(params);
      return pending.future;
    }
    final first = request.submit(
      amount: 3000, number: '690123456', network: 'MTN', send: send);
    final failure = expectLater(first, throwsStateError);
    expect(await request.submit(
      amount: 3000, number: '690123456', network: 'MTN', send: send), isFalse);
    pending.completeError(StateError('connection lost'));
    await failure;
    expect(await request.submit(
      amount: 3000, number: '690123456', network: 'MTN',
      send: (params) async { sent.add(params); return 42; }), isTrue);
    expect(sent.length, 2);
    expect(sent.first['p_request_id'], sent.last['p_request_id']);
  });
}
