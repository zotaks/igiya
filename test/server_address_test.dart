import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/services/server_address.dart';

void main() {
  group('ServerAddress.normalize', () {
    const cases = {
      '192.168.1.10': 'http://192.168.1.10/igiya/api',
      '192.168.1.10:8080': 'http://192.168.1.10:8080/igiya/api',
      'http://192.168.1.10/': 'http://192.168.1.10/igiya/api',
      '192.168.1.10/igiya': 'http://192.168.1.10/igiya/api',
      '192.168.1.10/igiya/': 'http://192.168.1.10/igiya/api',
      'http://192.168.1.10/igiya/api/': 'http://192.168.1.10/igiya/api',
      'http://pc/igiya/api/version.php': 'http://pc/igiya/api',
      'HTTP://PC/igiya/api': 'http://pc/igiya/api',
      '  localhost  ': 'http://localhost/igiya/api',
      'http://10.0.2.2/igiya/api': 'http://10.0.2.2/igiya/api',
      '192.168.1.10\\igiya\\api': 'http://192.168.1.10/igiya/api',
      'http://192.168.1.10/igiya2': 'http://192.168.1.10/igiya2/api',
    };
    cases.forEach((input, expected) {
      test('"$input"', () => expect(ServerAddress.normalize(input), expected));
    });

    test('empty stays empty (use the normal address)', () => expect(ServerAddress.normalize('   '), ''));
  });

  group('ServerAddress.explain', () {
    test('localhost on a tablet is explained', () {
      final m = ServerAddress.explain(Exception('Connection refused'), apiBase: 'http://localhost/igiya/api', onPhone: true);
      expect(m, contains('tablet itself'));
    });
    test('refused = Apache not running', () {
      final m = ServerAddress.explain(Exception('SocketException: Connection refused'), apiBase: 'http://192.168.1.10/igiya/api', onPhone: true);
      expect(m, contains('Apache'));
    });
    test('timeout = firewall or wrong address', () {
      final m = ServerAddress.explain(null, apiBase: 'http://192.168.1.10/igiya/api', onPhone: true, timedOut: true);
      expect(m, contains('Firewall'));
    });
    test('https is not XAMPP', () {
      final m = ServerAddress.explain(Exception('HandshakeException'), apiBase: 'https://192.168.1.10/igiya/api', onPhone: true);
      expect(m, contains('http://'));
    });
    test('a 404 page means the folder is not in htdocs', () {
      expect(ServerAddress.explainBadAnswer(404, '<html>Not Found</html>', 'http://pc/igiya/api'), contains('htdocs'));
    });
  });
}
