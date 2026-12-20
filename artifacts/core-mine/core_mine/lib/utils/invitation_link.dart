/// Builds the referral registration link using the real domain currently
/// serving the application (e.g. https://neon-energiy.space/register?invitation=...).
String buildInvitationLink(String rawCode) {
  final code = rawCode.trim();
  if (code.isEmpty) throw ArgumentError('invitation_code_unavailable');
  final base = Uri.base;
  final scheme =
      (base.scheme == 'http' || base.scheme == 'https') ? base.scheme : 'https';
  final host = base.host;
  if (host.isEmpty) {
    return '/register?invitation=${Uri.encodeQueryComponent(code)}';
  }
  return Uri(
    scheme: scheme,
    host: host,
    port: base.hasPort ? base.port : null,
    path: '/register',
    queryParameters: {'invitation': code},
  ).toString();
}

/// Returns a displayable referral link preview using the real connected domain.
String displayInvitationLinkPreview(String? rawCode) {
  final code = rawCode?.trim() ?? '';
  if (code.isNotEmpty) {
    return buildInvitationLink(code);
  }
  final base = Uri.base;
  final scheme =
      (base.scheme == 'http' || base.scheme == 'https') ? base.scheme : 'https';
  if (base.host.isEmpty) return '/register';
  return Uri(
    scheme: scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: '/register',
  ).toString();
}
