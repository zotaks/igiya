import 'dart:io';

/// The first three parts of this device's private Wi-Fi / LAN addresses,
/// e.g. ["192.168.1."], used to look for the XAMPP computer on the same network.
Future<List<String>> localNetworkPrefixes() async {
  final out = <String>[];
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    for (final i in interfaces) {
      for (final a in i.addresses) {
        final p = a.address.split('.');
        if (p.length != 4) continue;
        final first = int.tryParse(p[0]) ?? 0, second = int.tryParse(p[1]) ?? 0;
        final private = first == 10 || (first == 192 && second == 168) || (first == 172 && second >= 16 && second <= 31);
        // Android emulator's own network (10.0.2.x) is checked as 10.0.2.2 already.
        if (!private || (first == 10 && second == 0 && p[2] == '2')) continue;
        final prefix = '${p[0]}.${p[1]}.${p[2]}.';
        if (!out.contains(prefix)) out.add(prefix);
      }
    }
  } catch (_) {
    // no network permission or no interfaces
  }
  // Wi-Fi (192.168.x / 10.x) before others such as mobile hotspots.
  out.sort((a, b) => (a.startsWith('192.168.') ? 0 : 1).compareTo(b.startsWith('192.168.') ? 0 : 1));
  return out;
}
