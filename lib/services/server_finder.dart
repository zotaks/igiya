import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'local_network_stub.dart' if (dart.library.io) 'local_network_io.dart' as net;
import 'server_address.dart';

/// Finds the XAMPP computer on the school Wi-Fi by itself, so a teacher never has to
/// type an address (the most common reason the app "does not connect").
///
/// It asks each candidate for /igiya/api/version.php and only accepts an answer
/// that is really the iGiya server (JSON with "server_version"), so a router or
/// another web page is never chosen.
///
/// Order: the address in use, the normal addresses (localhost in a browser,
/// 10.0.2.2 in the Android emulator), then every computer on this tablet's Wi-Fi
/// network (x.x.x.1 … x.x.x.254) on port 80 and 8080.
class ServerFinder {
  ServerFinder({http.Client Function()? clientFactory}) : _newClient = clientFactory ?? http.Client.new;

  final http.Client Function() _newClient;

  /// How long one computer may take to answer.
  static const probeTimeout = Duration(milliseconds: 1500);

  /// How many computers are asked at the same time.
  static const parallel = 48;

  /// Is there an iGiya server at [apiBase]? Returns its version (> 0) or 0.
  Future<int> probe(String apiBase) async {
    final client = _newClient();
    try {
      final res = await client.get(Uri.parse('$apiBase/version.php')).timeout(probeTimeout);
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map && data['server_version'] != null) return int.tryParse('${data['server_version']}') ?? 1;
    } catch (_) {
      // not an iGiya server
    } finally {
      client.close();
    }
    return 0;
  }

  /// The first address where the iGiya server answers, or null.
  /// [current] is tried first. [onProgress] gets a short text for the screen.
  Future<String?> find({String? current, void Function(String message)? onProgress}) async {
    final quick = <String>{
      if (current != null && current.isNotEmpty) ServerAddress.normalize(current),
      ServerAddress.normalize(AppConfig.defaultApiBase),
      if (kIsWeb) ...[
        'http://localhost/igiya/api',
        'http://127.0.0.1/igiya/api',
        'http://localhost:8080/igiya/api',
        // The page itself may come from the XAMPP computer (http://<pc>/…).
        if (Uri.base.host.isNotEmpty) 'http://${Uri.base.host}/igiya/api',
      ],
      if (!kIsWeb) 'http://10.0.2.2/igiya/api',
    };
    onProgress?.call('Checking the usual addresses…');
    final fast = await _firstAnswer(quick.toList());
    if (fast != null) return fast;
    if (kIsWeb) return null; // a browser can't list the Wi-Fi addresses

    final prefixes = await net.localNetworkPrefixes(); // e.g. ["192.168.1."]
    if (prefixes.isEmpty) {
      onProgress?.call('This tablet is not on a Wi-Fi network.');
      return null;
    }
    for (final prefix in prefixes) {
      onProgress?.call('Looking for the XAMPP computer on $prefix* …');
      final hosts = [for (var i = 1; i <= 254; i++) '$prefix$i'];
      final candidates = [
        for (final h in hosts) 'http://$h/igiya/api',
        for (final h in hosts) 'http://$h:8080/igiya/api',
      ];
      final found = await _firstAnswer(candidates);
      if (found != null) return found;
    }
    return null;
  }

  /// Asks the candidates [parallel] at a time; returns the first that is an iGiya server.
  Future<String?> _firstAnswer(List<String> candidates) async {
    for (var i = 0; i < candidates.length; i += parallel) {
      final batch = candidates.sublist(i, math.min(i + parallel, candidates.length));
      final results = await Future.wait(batch.map((c) async => (await probe(c)) > 0 ? c : null));
      for (final r in results) {
        if (r != null) return r;
      }
    }
    return null;
  }
}
