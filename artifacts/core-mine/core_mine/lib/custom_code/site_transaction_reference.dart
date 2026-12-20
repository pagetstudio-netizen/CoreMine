const _refAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

String siteTransactionReference(
  String prefix,
  int number, {
  String? storedReference,
}) {
  final saved = storedReference?.trim();
  if (saved != null && saved.isNotEmpty) {
    return saved;
  }
  final tag = prefix.toUpperCase().startsWith('R') ? 'R' : 'D';
  var hash = ((number * 2654435761) ^ (tag == 'D' ? 0x5A3C9E17 : 0x71B4D283)) &
      0xFFFFFFFF;
  final buffer = StringBuffer();
  for (var i = 0; i < 9; i++) {
    hash = ((hash * 1664525) + 1013904223) & 0xFFFFFFFF;
    buffer.write(_refAlphabet[(hash >> 16) % _refAlphabet.length]);
  }
  final code = buffer.toString();
  return 'CM-$tag${code.substring(0, 4)}-${code.substring(4, 9)}';
}
