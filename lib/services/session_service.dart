import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/admin_models.dart';
import '../models/models.dart';
import 'server_address.dart';

/// Remembers, on this device: who is logged in (and their secret login token),
/// this tablet's id, the backend address, and answers that could not be sent
/// yet (no connection).
class SessionService extends ChangeNotifier {
  SessionService(this._prefs);

  static const _kStudent = 'igiya_student';
  static const _kApiBase = 'igiya_api_base';
  static const _kPending = 'igiya_pending_results';
  static const _kDevice = 'igiya_device_id';
  static const _kToken = 'igiya_token';
  static const _kAdmin = 'igiya_admin';
  static const _kAvatarPending = 'igiya_avatar_pending';

  final SharedPreferences _prefs;

  static Future<SessionService> load() async => SessionService(await SharedPreferences.getInstance());

  // Learn Words completion belongs to the learner + physical device. Do not include
  // apiBase here: a Cloudflare Quick Tunnel gets a new URL after restart and that
  // must not make already-completed cards look unfinished.
  String _wordCardKey(int studentId) => 'igiya_checked_cards:$deviceId:$studentId';
  String _legacyWordCardKey(int studentId) => 'igiya_checked_cards:$apiBase:$deviceId:$studentId';

  Set<int> completedWordCards(int studentId) {
    final current = _prefs.getStringList(_wordCardKey(studentId)) ?? const <String>[];
    // Read the old server-scoped key too so an existing installation keeps the
    // progress it saved before this patch.
    final legacy = _prefs.getStringList(_legacyWordCardKey(studentId)) ?? const <String>[];
    return {...current, ...legacy}.map(int.parse).toSet();
  }

  Future<void> rememberCompletedWordCards(int studentId, Iterable<int> cards) async {
    final completed = completedWordCards(studentId)..addAll(cards);
    await _prefs.setStringList(_wordCardKey(studentId), completed.map((id) => '$id').toList());
  }

  // ---- student
  Student? get student {
    final raw = _prefs.getString(_kStudent);
    if (raw == null) return null;
    try {
      return Student.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  /// The avatar was changed while offline: send it the next time the server answers.
  bool get avatarPending => _prefs.getBool(_kAvatarPending) ?? false;

  /// [studentId]: only when that learner is still the one signed in (a shared tablet may have switched learner).
  Future<void> setAvatarPending(bool value, {int? studentId}) async {
    if (studentId != null && student?.id != studentId) return;
    if (value) {
      await _prefs.setBool(_kAvatarPending, true);
    } else {
      await _prefs.remove(_kAvatarPending);
    }
  }

  Future<void> setStudent(Student s) async {
    await _prefs.setString(_kStudent, jsonEncode(s.toJson()));
    notifyListeners();
  }

  /// Logs the student out of this tablet. The tablet id is kept, so the
  /// student's name stays linked to this tablet.
  Future<void> logout() async {
    await _prefs.remove(_kStudent);
    await _prefs.remove(_kToken);
    notifyListeners();
  }

  // ---- admin (teacher) dashboard session
  AdminSession? get admin {
    final raw = _prefs.getString(_kAdmin);
    if (raw == null) return null;
    try {
      return AdminSession.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  /// Opens the Admin Dashboard on this device. A student who was logged in here
  /// is logged out (the tablet id is kept).
  Future<void> setAdmin(AdminSession a) async {
    await _prefs.remove(_kStudent);
    await _prefs.remove(_kToken);
    await _prefs.setString(_kAdmin, jsonEncode(a.toJson()));
    notifyListeners();
  }

  Future<void> logoutAdmin() async {
    await _prefs.remove(_kAdmin);
    notifyListeners();
  }

  /// Goes up by one when the server says this tablet's login is no longer
  /// valid (the teacher unlinked the tablet). The app then shows the login page.
  final ValueNotifier<int> signedOut = ValueNotifier(0);

  Future<void> markSignedOut() async {
    if (student == null) return; // already handled
    await logout();
    signedOut.value++;
  }

  /// True when a student is saved AND has a login token (older app versions
  /// saved students without one, so they must log in again once).
  bool get isLoggedIn => student != null && token != null;

  // ---- this tablet's id: made once, kept forever (survives logout)
  String get deviceId {
    final saved = _prefs.getString(_kDevice);
    if (saved != null && RegExp(r'^[A-Za-z0-9-]{16,64}$').hasMatch(saved)) return saved;
    final rnd = Random.secure();
    final id = 'tab-${List.generate(16, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
    _prefs.setString(_kDevice, id);
    return id;
  }

  // ---- learners on this device (guest profiles)
  // Each guest profile is tied to a device id on the server, so a shared school tablet keeps one device id
  // per learner here and switches between them ("Who is learning today?").
  static const _kProfiles = 'igiya_profiles';

  /// The learners who used this device: [(device id, nickname)], newest first.
  List<({String device, String name})> get profiles {
    final out = <({String device, String name})>[];
    for (final e in _prefs.getStringList(_kProfiles) ?? const <String>[]) {
      final i = e.indexOf('|');
      if (i > 0) out.add((device: e.substring(0, i), name: e.substring(i + 1)));
    }
    return out;
  }

  /// Remembers the learner using this device now (after guest.php answered).
  Future<void> rememberProfile(String name) async {
    final id = deviceId;
    final list = [for (final p in profiles) if (p.device != id) '${p.device}|${p.name}'];
    await _prefs.setStringList(_kProfiles, ['$id|$name', ...list].take(12).toList());
  }

  Future<void> forgetProfile(String device) async {
    await _prefs.setStringList(_kProfiles, [for (final p in profiles) if (p.device != device) '${p.device}|${p.name}']);
  }

  /// Switches to another learner's device id (guest.php then gives that learner's profile back).
  Future<void> useProfile(String device) async {
    await logout();
    await _prefs.setString(_kDevice, device);
  }

  /// A new learner on this device: a new device id is made (the other learners' profiles stay).
  Future<void> startNewProfile() async {
    await logout();
    await _prefs.remove(_kDevice);
  }

  // ---- secret token from the last login; sent with every answer
  String? get token => _prefs.getString(_kToken);

  /// Saves the student and their new token. Answers this student saved while
  /// offline get the new token too, so they can still be sent.
  Future<void> signIn(Student s, String token) async {
    await _prefs.setString(_kToken, token);
    final pending = pendingResults;
    if (pending.isNotEmpty) {
      for (final body in pending) {
        if ('${body['student_id']}' == '${s.id}') body['token'] = token;
      }
      await setPendingResults(pending);
    }
    await setStudent(s);
  }

  // ---- backend address, e.g. http://192.168.1.10/igiya/api
  String get apiBase {
    final saved = _prefs.getString(_kApiBase);
    // Older app versions saved what was typed as-is (e.g. "http://192.168.1.10" without /igiya/api).
    return ServerAddress.normalize(saved ?? AppConfig.defaultApiBase);
  }

  /// True when a teacher saved a server address on this device (not the built-in one).
  bool get hasCustomApiBase => (_prefs.getString(_kApiBase) ?? '').isNotEmpty;

  /// The XAMPP folder that holds the API (used for audio files on the server).
  String get serverRoot => apiBase.replaceAll(RegExp(r'/api$'), '');

  Future<void> setApiBase(String value) async {
    // "192.168.1.10" → "http://192.168.1.10/igiya/api" (see ServerAddress.normalize).
    final v = ServerAddress.normalize(value);
    if (v.isEmpty) {
      await _prefs.remove(_kApiBase);
    } else {
      await _prefs.setString(_kApiBase, v);
    }
    notifyListeners();
  }

  // ---- answers waiting to be sent
  List<Map<String, dynamic>> get pendingResults {
    final raw = _prefs.getString(_kPending);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> setPendingResults(List<Map<String, dynamic>> list) async {
    if (list.isEmpty) {
      await _prefs.remove(_kPending);
    } else {
      // Keep the newest 500 so the device never fills up.
      final keep = list.length > 500 ? list.sublist(list.length - 500) : list;
      await _prefs.setString(_kPending, jsonEncode(keep));
    }
  }
}
