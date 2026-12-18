import 'package:flutter_test/flutter_test.dart';
import 'package:core_mine/utils/invitation_link.dart';

void main() {
  test('invitation uses canonical HTTPS host and real register route', () {
    expect(buildInvitationLink(' CORE123 '),
        'https://core-mine.site/register?invitation=CORE123');
  });
  test('invitation codes are safely encoded and empty codes rejected', () {
    final link = Uri.parse(buildInvitationLink('A+B &C'));
    expect(link.queryParameters['invitation'], 'A+B &C');
    expect(() => buildInvitationLink(' '), throwsArgumentError);
  });
}
