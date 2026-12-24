/// The default IPv4 range is shared with carrier networks. Always ask the
/// owner to confirm the address against the one in their Tailscale app.
bool tailAddress(String value) {
  final bytes = value.split('.');
  if (bytes.length != 4) return false;
  for (final byte in bytes) {
    final n = int.tryParse(byte);
    if (n == null || n < 0 || n > 255 || n.toString() != byte) return false;
  }
  final second = int.parse(bytes[1]);
  return bytes[0] == '100' && second >= 64 && second <= 127;
}

String? tailServer(String input) {
  final value = input
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'^https://'), '')
      .replaceFirst(RegExp(r'/$'), '');
  if (!RegExp(
    r'^[a-z0-9][a-z0-9-]{0,62}\.[a-z0-9][a-z0-9-]{0,62}\.ts\.net$',
  ).hasMatch(value))
    return null;
  return 'https://$value';
}
