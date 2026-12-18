String? buildWhatsAppUrl(
  String? contact, {
  String? message,
}) {
  final value = contact?.trim();
  if (value == null || value.isEmpty) return null;

  final parsed = Uri.tryParse(value);
  if (parsed != null &&
      (parsed.scheme == 'https' || parsed.scheme == 'http') &&
      parsed.host.isNotEmpty) {
    final query = Map<String, String>.from(parsed.queryParameters);
    if (message != null && message.trim().isNotEmpty) {
      query['text'] = message.trim();
    }
    return parsed
        .replace(queryParameters: query.isEmpty ? null : query)
        .toString();
  }

  final phoneDigits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (phoneDigits.length < 7 || phoneDigits.length > 15) return null;

  return Uri.https(
    'wa.me',
    '/$phoneDigits',
    message == null || message.trim().isEmpty
        ? null
        : {'text': message.trim()},
  ).toString();
}
