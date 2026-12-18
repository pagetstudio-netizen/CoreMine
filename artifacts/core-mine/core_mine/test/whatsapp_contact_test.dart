import 'package:core_mine/utils/whatsapp_contact.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildWhatsAppUrl', () {
    test('normalizes a support phone number and includes the message', () {
      final url = buildWhatsAppUrl(
        '+234 801 234 5678',
        message: 'I need help recovering my account.',
      );

      final uri = Uri.parse(url!);
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/2348012345678');
      expect(
        uri.queryParameters['text'],
        'I need help recovering my account.',
      );
    });

    test('rejects a missing or invalid support contact', () {
      expect(buildWhatsAppUrl(null), isNull);
      expect(buildWhatsAppUrl('123'), isNull);
    });
  });
}
