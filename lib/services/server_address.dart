/// Turns whatever a teacher types as the server address into the full API address,
/// and explains in plain words why a connection failed.
///
/// Examples (all become a working address):
///   192.168.1.10                  → http://192.168.1.10/igiya/api
///   192.168.1.10:8080             → http://192.168.1.10:8080/igiya/api
///   http://192.168.1.10/          → http://192.168.1.10/igiya/api
///   192.168.1.10/igiya            → http://192.168.1.10/igiya/api
///   http://pc/igiya/api/login.php → http://pc/igiya/api
///   HTTP://PC/IGIYA/API/          → http://pc/igiya/api
///
/// Pure Dart (no dart:io), so it works on Android and in the browser.
class ServerAddress {
  ServerAddress._();

  /// The folder of the API inside htdocs.
  static const apiPath = '/igiya/api';

  /// The full API address for [input], or '' when [input] is empty.
  static String normalize(String input) {
    var v = input.trim().replaceAll('\\', '/');
    if (v.isEmpty) return '';
    // No scheme: XAMPP serves plain http.
    if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(v)) v = 'http://$v';
    final uri = Uri.tryParse(v);
    if (uri == null || uri.host.isEmpty) return v.replaceAll(RegExp(r'/+$'), '');
    var segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    // A page of the API was pasted (…/api/version.php): keep the folder.
    if (segments.isNotEmpty && segments.last.toLowerCase().endsWith('.php')) segments.removeLast();
    final lower = segments.map((s) => s.toLowerCase()).toList();
    if (lower.isEmpty) {
      segments = ['igiya', 'api'];
    } else if (lower.last == 'igiya') {
      segments = [...segments, 'api'];
    } else if (lower.last != 'api') {
      // Some other folder (e.g. a copy named igiya2): its API folder is inside it.
      segments = [...segments, 'api'];
    }
    final scheme = uri.scheme.toLowerCase();
    final port = uri.hasPort ? ':${uri.port}' : '';
    return '$scheme://${uri.host.toLowerCase()}$port/${segments.join('/')}';
  }

  /// True when [apiBase] points at the device itself (localhost / 127.x).
  static bool isLoopback(String apiBase) {
    final host = Uri.tryParse(apiBase)?.host.toLowerCase() ?? '';
    return host == 'localhost' || host.startsWith('127.') || host == '::1' || host == '[::1]';
  }

  /// A plain-words reason for a failed request. [error] is the exception the HTTP
  /// client threw (its text is checked, so this works without dart:io).
  /// [onPhone] = the app runs on a tablet/phone (not in a browser on the XAMPP computer).
  static String explain(Object? error, {required String apiBase, required bool onPhone, bool timedOut = false}) {
    final text = '${error ?? ''}';
    final t = text.toLowerCase();
    if (onPhone && isLoopback(apiBase)) {
      return '“localhost” on a tablet means the tablet itself, not the XAMPP computer. '
          'Use the computer’s Wi-Fi address instead, for example http://192.168.1.10/igiya/api '
          '(press “Find server”, or run ipconfig on the computer).';
    }
    if (apiBase.toLowerCase().startsWith('https://')) {
      return 'XAMPP answers on http://, not https://. Change the address to start with http://';
    }
    if (t.contains('cleartext')) {
      return 'Android blocked the plain http:// connection. Install the newest iGiya app '
          '(it allows the school server).';
    }
    if (t.contains('failed host lookup') || t.contains('no address associated') || t.contains('name or service not known')) {
      return 'The computer name in the address was not found. Use its number address, for example http://192.168.1.10/igiya/api.';
    }
    if (t.contains('connection refused') || t.contains('errno = 111') || t.contains('errno = 10061')) {
      return 'The XAMPP computer answered but Apache is not running on that port. '
          'Start Apache in the XAMPP Control Panel (if it uses port 8080, add :8080 after the address).';
    }
    if (t.contains('network is unreachable') || t.contains('no route to host') || t.contains('errno = 101') || t.contains('errno = 113')) {
      return 'This tablet is not on the same Wi-Fi as the XAMPP computer. Connect both to the same Wi-Fi.';
    }
    if (t.contains('xmlhttprequest') || t.contains('clientexception')) {
      // In a browser, Apache's own "Not Found" page (no CORS headers) also ends up here.
      return 'The browser could not reach the iGiya server. Open $apiBase/version.php in the browser: '
          'if it says "Not Found", the iGiya folder is not in C:\\xampp\\htdocs\\igiya '
          '(run backend\\xampp_tools\\update_server.bat); if it doesn\'t open at all, start Apache and MySQL in XAMPP.';
    }
    if (timedOut || t.contains('timed out') || t.contains('timeout')) {
      return 'The XAMPP computer did not answer. Check the address, that both are on the same Wi-Fi, '
          'and allow Apache through Windows Firewall (run backend\\xampp_tools\\setup_network.bat once).';
    }
    return 'Can’t reach the iGiya server at $apiBase. Check the Wi-Fi and that Apache and MySQL are running in XAMPP.';
  }

  /// A plain-words reason when the server answered but not with iGiya's JSON.
  static String explainBadAnswer(int status, String body, String apiBase) {
    final b = body.toLowerCase();
    if (b.contains('<?php')) {
      return 'Apache sent the PHP code instead of running it. Open the app through Apache '
          '(http://…/igiya/api), not as a file, and make sure Apache is started in XAMPP.';
    }
    if (status == 404) {
      return 'The server has no iGiya API at $apiBase. Copy the backend/igiya folder to C:\\xampp\\htdocs\\igiya '
          '(so C:\\xampp\\htdocs\\igiya\\api\\login.php exists).';
    }
    if (status == 403) {
      return 'Apache refused the request (403). Copy the newest backend/igiya folder into htdocs again.';
    }
    if (status >= 500) {
      return 'The iGiya server had an error ($status). Check that MySQL is running in XAMPP and that igiya.sql was imported.';
    }
    if (b.contains('xampp') || b.contains('<html')) {
      return 'That address is a web page, not the iGiya API. The address must end with /igiya/api.';
    }
    return 'The iGiya server gave a wrong answer. Ask your teacher to check it.';
  }
}
