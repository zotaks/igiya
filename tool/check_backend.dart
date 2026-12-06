// Quick check that the XAMPP backend is installed and answering.
//
//   dart run tool/check_backend.dart                         (uses http://localhost/igiya/api)
//   dart run tool/check_backend.dart http://192.168.1.10/igiya/api
//   dart run tool/check_backend.dart http://localhost/igiya/api "Teacher Name" "Secret Key"   (also checks the Teacher Dashboard)
//
// It lists the topics, tries a bad name (must be rejected) and a good test name.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  final base = (args.isNotEmpty ? args.first : 'http://localhost/igiya/api').replaceAll(RegExp(r'/+$'), '');
  print('Checking $base …\n');
  var failures = 0;

  Future<Map<String, dynamic>?> call(String label, Future<http.Response> Function() req, {bool expectOk = true}) async {
    try {
      final res = await req().timeout(const Duration(seconds: 8));
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final passed = (data['ok'] == true) == expectOk;
      print('${passed ? 'PASS' : 'FAIL'}  $label  (HTTP ${res.statusCode})');
      if (!passed) {
        failures++;
        print('      ${data['error'] ?? data}');
      }
      return data;
    } catch (e) {
      failures++;
      print('FAIL  $label  → $e');
      return null;
    }
  }

  final topics = await call('topics.php', () => http.get(Uri.parse('$base/topics.php')));
  if (topics != null && topics['topics'] is List) {
    for (final t in topics['topics'] as List) {
      print('      ${t['name']}: ${t['word_count']} words');
    }
  }
  await call('words.php', () => http.get(Uri.parse('$base/words.php')));
  await call('login.php rejects "Maria2"', expectOk: false,
      () => http.post(Uri.parse('$base/login.php'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'name': 'Maria2'})));
  // This checker always uses the same "tablet id", so "Test Student" stays linked to it.
  const checkerDevice = 'check-backend-tool-0001';
  final login = await call('login.php accepts "Test Student"',
      () => http.post(Uri.parse('$base/login.php'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': 'Test Student', 'device_id': checkerDevice})));
  final id = (login?['student'] as Map?)?['student_id'];
  final token = '${login?['token']}';
  await call('login.php refuses "Test Student" on another tablet', expectOk: false,
      () => http.post(Uri.parse('$base/login.php'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': 'Test Student', 'device_id': 'check-backend-other-0002'})));
  if (id != null) {
    await call('progress.php (with login token)',
        () => http.get(Uri.parse('$base/progress.php?student_id=$id'), headers: {'X-Igiya-Token': token}));
    await call('ping.php (online now)',
        () => http.post(Uri.parse('$base/ping.php'),
            headers: {'Content-Type': 'application/json', 'X-Igiya-Token': token}, body: jsonEncode({'student_id': id})));
  }
  await call('admin.php is locked without a teacher login', expectOk: false,
      () => http.get(Uri.parse('$base/admin.php?action=overview')));
  if (args.length > 2) {
    // dart run tool/check_backend.dart <api address> "<teacher name>" "<secret key>"
    await call('login.php asks for the secret key for the teacher name',
        () => http.post(Uri.parse('$base/login.php'),
            headers: {'Content-Type': 'application/json'}, body: jsonEncode({'name': args[1], 'device_id': 'check-backend-0000000000'})));
    final admin = await call('teacher_login.php opens the Teacher Dashboard',
        () => http.post(Uri.parse('$base/teacher_login.php'),
            headers: {'Content-Type': 'application/json'}, body: jsonEncode({'name': args[1], 'passkey': args[2]})));
    final adminToken = admin?['token'];
    if (adminToken != null) {
      await call('admin.php overview', () => http.get(Uri.parse('$base/admin.php?action=overview'), headers: {'X-Admin-Token': '$adminToken'}));
      await http.post(Uri.parse('$base/admin.php'),
          headers: {'Content-Type': 'application/json', 'X-Admin-Token': '$adminToken'}, body: jsonEncode({'action': 'logout'}));
    }
  }

  print(failures == 0 ? '\nAll good! The app can use this server.' : '\n$failures check(s) failed. See backend/README.md.');
  exit(failures == 0 ? 0 : 1);
}
