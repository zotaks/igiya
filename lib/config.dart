import 'package:flutter/foundation.dart';

/// App-wide settings.
class AppConfig {
  AppConfig._();

  /// Where the PHP API lives (the `igiya` folder copied into XAMPP's htdocs).
  ///
  /// * Chrome / web on the XAMPP computer: http://localhost/igiya/api
  /// * Android emulator: http://10.0.2.2/igiya/api (10.0.2.2 = the computer running the emulator)
  /// * Real tablet: Admin Dashboard → This tablet, or hold the iGiya logo on the
  ///   Start page for 3 seconds, and type the computer's address,
  ///   e.g. 192.168.1.10/igiya/api — both must be on the same Wi-Fi.
  ///
  /// You can also build with: flutter run --dart-define=IGIYA_API=http://192.168.1.10/igiya/api
  static String get defaultApiBase {
    const fromBuild = String.fromEnvironment('IGIYA_API');
    if (fromBuild.isNotEmpty) return fromBuild;
    if (kIsWeb) return 'http://localhost/igiya/api';
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2/igiya/api';
    return 'http://localhost/igiya/api';
  }

  /// The oldest server files this app works with (IGIYA_SERVER_VERSION in backend/igiya/api/db.php).
  /// An older copy in XAMPP gets a clear "copy the new backend/igiya folder" message.
  static const minServerVersion = 20261108; // guest profiles (guest.php), Word Map, shop, leaderboard

  /// How long to wait for the server before working offline.
  static const requestTimeout = Duration(seconds: 8);
}
