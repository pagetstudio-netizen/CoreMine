/// Always share the canonical public registration page, never the preview URL.
String buildInvitationLink(String rawCode) {
  final code = rawCode.trim();
  if (code.isEmpty) throw ArgumentError('invitation_code_unavailable');
  return Uri.https(
    'core-mine.site',
    '/register',
    {'invitation': code},
  ).toString();
}
