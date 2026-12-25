import 'package:flutter_test/flutter_test.dart';
import 'package:kleintje/tailnet.dart';

void main() {
  test('Gebruik alleen geldige IPv4-adressen uit het standaardbereik', () {
    for (final ip in ['100.64.0.1', '100.127.255.254']) {
      expect(tailAddress(ip), isTrue);
    }
    for (final ip in [
      '100.63.1.1',
      '100.128.1.2',
      '100.99.0.999',
      '100.70.0',
      '192.168.1.3',
      '100.65.1.1:80',
    ]) {
      expect(tailAddress(ip), isFalse);
    }
  });
  test('Accepteer uitsluitend Tailscale Serve-hosts', () {
    expect(
      tailServer('https://nas.example.ts.net/'),
      'https://nas.example.ts.net',
    );
    for (final url in [
      'http://nas.example.ts.net',
      'server.ts.net',
      'https://nas.example.ts.net/path',
      'https://example.com',
      'nas.example.ts.net.evil.com',
    ]) {
      expect(tailServer(url), isNull);
    }
  });
}
