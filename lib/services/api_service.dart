import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/admin_models.dart';
import '../models/models.dart';
import '../models/word_bank_models.dart';
import 'server_address.dart';
import 'server_finder.dart';
import 'session_service.dart';

/// Error returned by the backend (bad name, student not found, …).
class ApiException implements Exception {
  ApiException(this.message, {this.status, this.code, this.invalidCharacters = const []});

  final String message;
  final int? status;

  /// Machine-readable reason from the server, e.g.
  /// `name_in_use` (this name is linked to another tablet) or
  /// `not_signed_in` (token missing/old: the teacher unlinked the tablet).
  final String? code;
  final List<String> invalidCharacters;

  bool get nameInUse => code == 'name_in_use';
  bool get adminOnly => code == 'admin_only';
  bool get notSignedIn => code == 'not_signed_in';

  @override
  String toString() => message;
}

/// The Admin Dashboard token is missing, wrong or expired: show the Start page again.
class AdminSessionEnded extends ApiException {
  AdminSessionEnded(super.message) : super(status: 401, code: 'admin_only');
}

/// The server could not be reached (no Wi-Fi, XAMPP stopped, wrong address).
class OfflineException implements Exception {
  OfflineException([this.message = 'Can’t reach the iGiya server. Check the Wi-Fi, or ask your teacher.']);

  final String message;

  @override
  String toString() => message;
}

/// The server answered "page not found" (an HTML 404 page): an older copy of the
/// iGiya backend that doesn't have [file] yet, or a wrong server address.
/// It is an [OfflineException], so waiting answers are kept and sent later.
class OldServerException extends OfflineException {
  OldServerException(this.file)
      : super('The iGiya server has no $file. Ask your teacher to check the server address '
            'and copy the newest backend/igiya folder into XAMPP (htdocs).');

  /// The server answered, but its files are older than this app (IGIYA_SERVER_VERSION).
  OldServerException.outdated(int version)
      : file = '',
        super('The iGiya server in XAMPP is older than this app${version > 0 ? ' (version $version)' : ''}. '
            'Copy the whole backend/igiya folder from the newest zip into C:/xampp/htdocs/igiya '
            '(replace all files), then try again.');

  final String file;
}

/// What [ApiService.login] returns: a student, or (when a teacher name was
/// typed) a teacher who must now type their secret key.
class LoginResult {
  const LoginResult({required Student student, required this.token, required this.isNew, this.lastLogin})
      : _student = student,
        admin = null,
        teacherName = null;

  /// After the secret key was checked (see [ApiService.verifyTeacher]).
  const LoginResult.admin(AdminSession this.admin)
      : _student = null,
        teacherName = null,
        token = '',
        isNew = false,
        lastLogin = null;

  /// A teacher name was typed: ask for the secret key next.
  const LoginResult.teacher(String this.teacherName)
      : _student = null,
        admin = null,
        token = '',
        isNew = false,
        lastLogin = null;

  final Student? _student;

  /// Set once the teacher's secret key was accepted.
  final AdminSession? admin;
  bool get isAdmin => admin != null;

  /// Set when a teacher name was typed on the Start page.
  final String? teacherName;
  bool get needsPasskey => teacherName != null;

  /// The student who logged in (not for an admin login).
  Student get student => _student!;
  final String token;

  /// True the very first time this name logs in.
  final bool isNew;

  /// When this name last logged in (null for a new student).
  final DateTime? lastLogin;
}

/// Activities saved in the activity_results table.
class Activity {
  Activity._();
  static const learnWords = 'learn_words';
  static const listenFind = 'listen_find';
  static const sayIt = 'say_it';
  static const buildWord = 'build_word';
  static const quiz = 'quiz';
  static const review = 'review'; // Smart Review
  static const memoryMatch = 'memory_match';
  static const animalSounds = 'animal_sounds';
  static const yesNo = 'yes_no';
  static const map = 'map'; // one question of a Word Map level
  static const mapDone = 'map_done'; // a finished level: answer "L12 S3"
}

/// Talks to the PHP API in backend/igiya/api.
class ApiService {
  ApiService(this._session, {http.Client? client}) : _client = client ?? http.Client();

  final SessionService _session;
  final http.Client _client;

  /// Called with every progress report from the server (LevelLocks listens).
  void Function(int studentId, ProgressReport report)? onProgress;

  /// Called for every answer as it is saved (GameService: XP, hearts and the streak at once).
  void Function(String activity, bool isCorrect)? onAnswer;

  /// Called with the class rules from quests.php (LevelLocks listens).
  void Function(int studentId, ClassRules rules)? onRules;

  /// 'daily' / 'weekly' when a saved answer finished all of today's / this week's quests.
  final questsCompleted = StreamController<String>.broadcast();

  /// Version of Giya's saved voices (goes up when a teacher remakes them in Voice check).
  /// Sent with every voice request so tablets and browsers never play an old copy.
  int voiceVersion = 0;

  Uri _uri(String path) => Uri.parse('${_session.apiBase}/$path');

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() request, {bool kick = true, Duration? timeout}) async {
    final requestLearner = _session.student?.id;
    final requestToken = _session.token;
    http.Response res;
    final onPhone = !kIsWeb;
    try {
      res = await request().timeout(timeout ?? AppConfig.requestTimeout);
    } on TimeoutException catch (e) {
      lastConnectionProblem = ServerAddress.explain(e, apiBase: _session.apiBase, onPhone: onPhone, timedOut: true);
      throw OfflineException(lastConnectionProblem!);
    } catch (e) {
      if (e is ApiException) rethrow;
      debugPrint('iGiya: request failed: $e');
      lastConnectionProblem = ServerAddress.explain(e, apiBase: _session.apiBase, onPhone: onPhone);
      throw OfflineException(lastConnectionProblem!);
    }
    Map<String, dynamic> data;
    try {
      // Big answers (the 1,000+ word list) are decoded in the background, so a basic tablet's
      // screen doesn't freeze while it reads them.
      final bytes = res.bodyBytes;
      data = bytes.length > 64 * 1024 ? await compute(decodeJsonMap, bytes) : decodeJsonMap(bytes);
    } catch (_) {
      final body = utf8.decode(res.bodyBytes, allowMalformed: true);
      // An HTML "Not Found" page for one file only: this server copy is older than the app.
      final page = res.request?.url.pathSegments.lastOrNull ?? 'this page';
      if (res.statusCode == 404 && page != 'version.php' && page != 'topics.php' && page != 'login.php') {
        throw OldServerException(page);
      }
      lastConnectionProblem = ServerAddress.explainBadAnswer(res.statusCode, body, _session.apiBase);
      throw OfflineException(lastConnectionProblem!);
    }
    lastConnectionProblem = null;
    // An older copy of the server in XAMPP misses newer pages and actions ("Use POST for this action.",
    // "Unknown action."). Say so clearly instead.
    final serverVersion = int.tryParse('${data['server_version'] ?? ''}') ?? 0;
    if (serverVersion < AppConfig.minServerVersion) throw OldServerException.outdated(serverVersion);
    if (data['ok'] != true) {
      if (data['code'] == 'admin_only') throw AdminSessionEnded('${data['error'] ?? 'Admin access only.'}');
      if (kick && data['code'] == 'not_signed_in' && _session.student?.id == requestLearner && _session.token == requestToken) await _session.markSignedOut();
      throw ApiException(
        '${data['error'] ?? 'Something went wrong.'}',
        status: res.statusCode,
        code: data['code'] == null ? null : '${data['code']}',
        invalidCharacters: ((data['invalid_characters'] as List?) ?? const []).map((e) => '$e').toList(),
      );
    }
    return data;
  }

  /// The login token goes in a header so it never appears in a URL.
  Map<String, String> _headers({bool json = false}) {
    final token = _session.token;
    return {
      if (json) 'Content-Type': 'application/json',
      if (token != null) 'X-Igiya-Token': token,
    };
  }

  Future<Map<String, dynamic>> _get(String path) => _send(() => _client.get(_uri(path), headers: _headers()));

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {bool kick = true}) => _send(
        () => _client.post(_uri(path), headers: _headers(json: true), body: jsonEncode(body)),
        kick: kick,
      );

  /// Name-only login. Creates the student the first time.
  /// The name is linked to this tablet: the same name on another tablet is
  /// refused with an [ApiException] whose [ApiException.nameInUse] is true.
  Future<LoginResult> login(String name) async {
    final data = await _post('login.php', {'name': name, 'device_id': _session.deviceId});
    if (data['role'] == 'teacher') {
      return LoginResult.teacher('${(data['teacher'] as Map)['name']}');
    }
    return LoginResult(
      student: Student.fromJson(Map<String, dynamic>.from(data['student'] as Map)),
      token: '${data['token']}',
      isNew: data['new_student'] == true,
      lastLogin: data['last_login'] == null ? null : DateTime.tryParse('${data['last_login']}'),
    );
  }

  /// Guest profile (no login): the device's own profile, made on first open with a nickname and how much
  /// Pangasinan the learner knows; sent again later to change them (guest.php).
  /// Teachers (hold the logo on the Welcome page): checks a teacher name (never makes a learner). Then ask the secret key.
  Future<String> teacherName(String name) async {
    final data = await _post('login.php', {'name': name, 'device_id': _session.deviceId, 'teacher_only': true});
    return '${(data['teacher'] as Map)['name']}';
  }

  Future<LoginResult> guest({String? nickname, String? experience, bool rename = false}) async {
    final data = await _post('guest.php', {
      'device_id': _session.deviceId,
      'rename': rename,
      if (nickname != null) 'nickname': nickname,
      if (experience != null) 'experience': experience,
    });
    return LoginResult(
      student: Student.fromJson(Map<String, dynamic>.from(data['student'] as Map)),
      token: '${data['token']}',
      isNew: data['new_student'] == true,
    );
  }

  /// Buys an avatar item with coins ("bg:ocean"). Returns the coins left and the items owned.
  Future<({int coins, List<String> owned})> buyItem(String item) async {
    final student = _session.student;
    if (student == null) throw ApiException('Please start iGiya first.');
    final data = await _post('shop.php', {'student_id': student.id, 'token': _session.token, 'item': item});
    return (coins: int.tryParse('${data['coins']}') ?? 0, owned: ((data['owned'] as List?) ?? const []).map((e) => '$e').toList());
  }

  /// This week's class ranking by XP.
  Future<Leaderboard> leaderboard({String period = 'weekly'}) async {
    final student = _session.student;
    if (student == null) throw ApiException('Please start iGiya first.');
    return Leaderboard.fromJson(await _get('leaderboard.php?student_id=${student.id}&period=${Uri.encodeQueryComponent(period)}'));
  }

  Future<List<Topic>> topics() async {
    final data = await _get('topics.php');
    return (data['topics'] as List).map((e) => Topic.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<List<Word>> words() async {
    final data = await _get('words.php');
    return (data['words'] as List).map((e) => Word.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// Why the last request could not reach the server, in plain words (null after a good answer).
  String? lastConnectionProblem;

  /// True when the iGiya server answers (Admin Dashboard → This tablet → Test).
  /// Why the last [ping] failed, in plain words (wrong address, Apache off, firewall, old copy …), else null.
  String? lastPingProblem;

  Future<bool> ping() async {
    lastPingProblem = null;
    try {
      // version.php also checks MySQL and the newest tables.
      final data = await _get('version.php');
      if ('${data['database'] ?? 'ok'}' != 'ok') {
        lastPingProblem = 'The server answered, but MySQL is not ready: start MySQL in XAMPP and import igiya.sql.';
        return false;
      }
      return true;
    } on OldServerException catch (e) {
      lastPingProblem = e.message;
      return false;
    } on OfflineException catch (e) {
      lastPingProblem = e.message;
      return false;
    } on ApiException catch (e) {
      // version.php answers ok:false when MySQL is off or server files are missing.
      lastPingProblem = e.message;
      return false;
    }
  }

  /// Looks for the XAMPP computer on this Wi-Fi and saves its address when found.
  /// Returns the address, or null. Used by "Find server" and when a login can't connect.
  Future<String?> findServer({void Function(String message)? onProgress}) async {
    final found = await ServerFinder().find(current: _session.apiBase, onProgress: onProgress);
    if (found != null && found != _session.apiBase) await _session.setApiBase(found);
    return found;
  }

  /// Step 2 of the teacher login: checks the secret key and opens the Teacher
  /// Dashboard. A wrong key throws an [ApiException] with the tries left; too many
  /// wrong keys lock the device out for 15 minutes.
  Future<AdminSession> verifyTeacher(String name, String passkey) async {
    final data = await _post('teacher_login.php', {'name': name, 'passkey': passkey}, kick: false);
    final admin = Map<String, dynamic>.from(data['admin'] as Map);
    return AdminSession(label: '${admin['label']}', token: '${data['token']}');
  }

  // ---------------------------------------------------------------- AI (Meta MMS)

  /// Is the Meta MMS AI service running on the XAMPP computer? Never throws.
  Future<AiStatus> aiStatus() async {
    try {
      final data = await _get('ai.php?action=status');
      if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
      return AiStatus.fromJson(data);
    } catch (_) {
      return AiStatus.off;
    }
  }

  /// The Meta MMS Pangasinan voice for a word (WAV bytes), or null if not available.
  /// [syllables]: said syllable by syllable with the stressed one stronger (a … SO).
  Future<Uint8List?> voice(int wordId, {bool slow = false, bool syllables = false}) async {
    try {
      final mode = syllables ? '&mode=syllables' : '';
      final res = await _client
          .get(_uri('ai.php?action=tts&word_id=$wordId&slow=${slow ? 1 : 0}$mode&voice_pipeline=2&v=$voiceVersion'))
          // The first time, Giya AI makes the word and listens to it (up to 5 takes): that can take
          // a while on the XAMPP computer. Waiting is better than the tablet's own voice, which
          // doesn't know Pangasinan. After that the saved word comes at once.
          .timeout(const Duration(seconds: 45));
      final b = res.bodyBytes;
      if (res.statusCode == 200 && b.length > 44 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46) return b; // "RIFF"
    } catch (_) {}
    return null;
  }

  /// Sends a Say It! recording (16 kHz WAV) and gets the Meta MMS pronunciation score.
  /// Throws [ApiException] with code 'ai_offline' when the AI service is off.
  Future<PronunciationResult> scorePronunciation(int wordId, Uint8List wav) async {
    final student = _session.student;
    if (student == null) throw ApiException('Please log in first.');
    final data = await _send(
      () => _client.post(
        _uri('ai.php?action=score&student_id=${student.id}&word_id=$wordId'),
        headers: {..._headers(), 'Content-Type': 'audio/wav'},
        body: wav,
      ),
      timeout: const Duration(seconds: 70), // the AI may still be warming up
    );
    return PronunciationResult.fromJson(data);
  }

  /// Smart Review: the words this student should practise next.
  Future<List<ReviewWord>> reviewWords() async {
    final student = _session.student;
    if (student == null) return const [];
    await flushAnswers(); // the newest answers first, so the list is up to date
    final data = await _get('review.php?student_id=${student.id}');
    return ((data['words'] as List?) ?? const [])
        .map((e) => ReviewWord.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Tells the server this learner still has the app open ("online now" in the
  /// Admin Dashboard). Sent about once a minute by HeartbeatService.
  Future<void> heartbeat(int studentId) async {
    await _post('ping.php', {'student_id': studentId});
  }

  Future<ProgressReport> progress(int studentId) async {
    if (_session.student?.id == studentId) await flushAnswers(); // answers reach the server before progress is read
    final report = ProgressReport.fromJson(await _get('progress.php?student_id=$studentId'));
    // An older server sends no voice_version (0): keep the one we know.
    if (report.rules.voiceVersion > 0) voiceVersion = report.rules.voiceVersion;
    onProgress?.call(studentId, report);
    return report;
  }

  /// Today's and this week's quests for the logged-in student.
  Future<QuestBoard> quests() async {
    final student = _session.student;
    if (student == null) throw ApiException('Log in first.');
    await flushAnswers(); // answers reach the server before the quests are counted
    final data = await _get('quests.php?student_id=${student.id}');
    if (data['quests'] is! Map) throw OldServerException('quests.php');// a server copy from before quests
    if (data['rules'] is Map) {
      final rules = ClassRules.fromJson(Map<String, dynamic>.from(data['rules'] as Map));
      if (rules.voiceVersion > 0) voiceVersion = rules.voiceVersion;
      onRules?.call(student.id, rules);
    }
    return QuestBoard.fromJson(Map<String, dynamic>.from(data['quests'] as Map), badges: data['badges'] as List?);
  }

  void _announceQuests(Map<String, dynamic> reply) {
    for (final p in (reply['quests_completed'] as List?) ?? const []) {
      questsCompleted.add('$p');
    }
  }

  // ---------------------------------------------------------------- avatar

  /// Saves the learner's avatar on this tablet at once, and on the server when it can be
  /// reached (otherwise it is sent later, with the answers). Never throws.
  Future<bool> saveAvatar(Avatar avatar) async {
    final student = _session.student;
    if (student == null) return false;
    await _session.setStudent(student.copyWith(avatar: avatar));
    await _session.setAvatarPending(true, studentId: student.id);
    if (_session.student?.id != student.id) return false;
    return _sendAvatar();
  }

  /// Sends an avatar that was changed while offline. True when the server has it.
  Future<bool> _sendAvatar() async {
    final student = _session.student;
    if (student == null || student.avatar == null || !_session.avatarPending) return !_session.avatarPending;
    try {
      await _post('avatar.php', {'student_id': student.id, 'token': _session.token, 'avatar': student.avatar!.toJson()});
      await _session.setAvatarPending(false, studentId: student.id);
      return true;
    } on OfflineException {
      return false;
    } on ApiException catch (e) {
      debugPrint('iGiya: avatar not saved: ${e.message}');
      await _session.setAvatarPending(false, studentId: student.id); // refused (e.g. the student was deleted): don't retry forever
      return false;
    }
  }

  // ---------------------------------------------------------------- answers (outbox)
  //
  // Every answer is first put in the outbox on the tablet, then the outbox is sent to
  // the server in order, ONE answer at a time. So:
  //   * an answer is never lost (no Wi-Fi: it waits in the outbox),
  //   * an answer is never sent twice (each has a client_ref; the server ignores repeats),
  //   * progress, quests and Smart Review are read only AFTER the answers before them
  //     reached the server (they call flushAnswers first), so they are never behind.

  Future<int> _outbox = Future<int>.value(0);

  /// A send is queued behind the running one and hasn't started yet. New calls share
  /// it (it reads the outbox when it starts, so it also sends their answers), so ten
  /// quick answers with no Wi-Fi never queue ten waits for the server.
  bool _flushWaiting = false;
  int _refCounter = 0;

  String _newRef() =>
      '${_session.deviceId.substring(0, _session.deviceId.length.clamp(0, 12))}-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${(_refCounter++).toRadixString(36)}';

  /// Saves one answer: puts it in the outbox and sends the outbox. Never throws.
  Future<void> saveResult({
    required int wordId,
    required String activity,
    required bool isCorrect,
    String? answerGiven,
    String? sessionCode,
    String? difficulty,
  }) async {
    final student = _session.student;
    if (student == null) return;
    onAnswer?.call(activity, isCorrect);
    final body = <String, dynamic>{
      'student_id': student.id,
      'token': _session.token,
      'word_id': wordId,
      'activity': activity,
      'is_correct': isCorrect,
      'client_ref': _newRef(),
      if (answerGiven != null) 'answer_given': answerGiven,
      if (sessionCode != null) 'session_code': sessionCode,
      if (difficulty != null) 'difficulty': difficulty,
    };
    // No await between reading and writing the outbox, so two quick answers can't overwrite each other.
    await _session.setPendingResults([..._session.pendingResults, body]);
    await flushAnswers();
  }

  /// Sends every answer waiting in the outbox, oldest first, one at a time.
  /// Calls made while a send is running wait for it (they never run side by side).
  /// Returns how many answers left the outbox. Never throws.
  Future<int> flushAnswers() {
    if (_flushWaiting) return _outbox;
    _flushWaiting = true;
    Future<int> run(Object? _) {
      _flushWaiting = false;
      return _sendOutbox();
    }

    _outbox = _outbox.then(run, onError: run).catchError((Object _) => 0);
    return _outbox;
  }

  /// Older name of [flushAnswers] (Home, My Progress, This tablet).
  Future<int> syncPending() => flushAnswers();

  /// Answers still waiting on this tablet.
  int get pendingCount => _session.pendingResults.length;

  Future<int> _sendOutbox() async {
    var sent = 0;
    final me = _session.student;
    if (_session.avatarPending) await _sendAvatar();
    while (true) {
      final pending = _session.pendingResults;
      if (pending.isEmpty) break;
      final body = pending.first;
      final mine = me != null && '${body['student_id']}' == '${me.id}';
      // Answers saved by an older app version have no token: use the current one if they are this student's.
      if (body['token'] == null && mine) body['token'] = _session.token;
      try {
        // Only log out the current student if the answer is theirs.
        final reply = await _post('save_result.php', body, kick: body['token'] == _session.token);
        if (mine && '${body['student_id']}' == '${_session.student?.id}') _announceQuests(reply);
      } on OfflineException {
        break; // keep it (and the rest) for later
      } on ApiException catch (e) {
        if ((e.status ?? 0) >= 500) break; // server trouble (e.g. MySQL stopped): try again later
        debugPrint('iGiya: answer dropped by the server: ${e.message}'); // e.g. the student was deleted
      }
      await _removeFromOutbox(body);
      sent++;
    }
    return sent;
  }

  Future<void> _removeFromOutbox(Map<String, dynamic> body) {
    final list = _session.pendingResults;
    final ref = body['client_ref'];
    final i = ref != null
        ? list.indexWhere((b) => b['client_ref'] == ref)
        : list.indexWhere((b) => jsonEncode(Map.of(b)..remove('token')) == jsonEncode(Map.of(body)..remove('token')));
    if (i >= 0) list.removeAt(i);
    return _session.setPendingResults(list);
  }

  // ---------------------------------------------------------------- admin
  Map<String, String> get _adminHeaders => {
        'Content-Type': 'application/json',
        'X-Admin-Token': _session.admin?.token ?? '',
      };

  Future<Map<String, dynamic>> _adminGet(String query) =>
      _send(() => _client.get(_uri('admin.php?$query'), headers: _adminHeaders));

  Future<Map<String, dynamic>> _adminPost(String action, [Map<String, dynamic> body = const {}, Duration? timeout]) =>
      _send(() => _client.post(_uri('admin.php'), headers: _adminHeaders, body: jsonEncode({'action': action, ...body})),
          timeout: timeout);

  // ---------------------------------------------------------------- word counts and word bank

  /// Live word counts (no login needed): words in the lessons, with a native voice, and word-bank words
  /// still waiting for a native speaker's recording. Shown to teachers and learners.
  Future<LibraryCounts> libraryCounts() async => LibraryCounts.fromJson(await _get('library.php'));

  /// Teacher Dashboard → Word bank: words not in the lessons yet.
  Future<WordBankData> adminWordBank() async => WordBankData.fromJson(await _adminGet('action=word_bank'));

  Future<BankChange> importBankWords(List<Map<String, dynamic>> rows) async => BankChange.fromJson(
      await _adminPost('import_bank_words', {'rows': rows}, Duration(seconds: rows.length > 300 ? 900 : 60)));

  Future<String> saveBankRecording(int bankId, Uint8List wav, int ms) async {
    final data = await _adminPost('save_bank_recording', {'bank_id': bankId, 'wav_base64': base64Encode(wav), 'ms': ms},
        const Duration(seconds: 60));
    final file = data['audio_file'];
    if (file is! String || file.isEmpty) throw StateError('The server did not return a saved recording path.');
    return file;
  }

  Future<void> deleteBankRecording(int bankId) => _adminPost('delete_bank_recording', {'bank_id': bankId});

  /// Adds bank words to the lessons (a lesson of their class). [allRecorded]: every recorded word at once.
  Future<BankChange> adoptBankWords({List<int> ids = const [], bool allRecorded = false, bool allowUnrecorded = false}) async =>
      BankChange.fromJson(await _adminPost('adopt_bank_words',
          {'bank_ids': ids, 'all_recorded': allRecorded, 'allow_unrecorded': allowUnrecorded}, const Duration(seconds: 120)));

  Future<BankChange> removeBankWords(List<int> ids) async => BankChange.fromJson(await _adminPost('remove_bank_words', {'bank_ids': ids}));

  Future<BankChange> restoreBankWords(List<int> ids) async => BankChange.fromJson(await _adminPost('restore_bank_words', {'bank_ids': ids}));

  Future<void> setBankCategory(int bankId, String category) =>
      _adminPost('set_bank_category', {'bank_id': bankId, 'category': category});

  Future<DashboardOverview> adminOverview() async => DashboardOverview.fromJson(await _adminGet('action=overview'));

  Future<StudentDetail> adminStudent(int studentId) async =>
      StudentDetail.fromJson(await _adminGet('action=student&student_id=$studentId'));

  Future<String> renameStudent(int studentId, String name) async {
    final data = await _adminPost('rename_student', {'student_id': studentId, 'name': name});
    return '${(data['student'] as Map)['full_name']}';
  }

  /// Deletes all saved answers of the student. Returns how many were deleted.
  Future<int> resetProgress(int studentId) async {
    final data = await _adminPost('reset_progress', {'student_id': studentId});
    return (data['deleted_answers'] as num?)?.toInt() ?? 0;
  }

  Future<void> setLearnerUnlock(int studentId, bool unlocked) async {
    await _adminPost('set_learner_unlock', {'student_id': studentId, 'unlock_all': unlocked});
  }

  Future<Map<String, dynamic>> lessonActivitySelection(String activity, int topicId) =>
      _send(() => _client.get(_uri('activity_lessons.php?activity=$activity&topic_id=$topicId'), headers: _adminHeaders));

  Future<Map<String, dynamic>> publishLessonActivity(String activity, int topicId, List<int> wordIds) =>
      _send(() => _client.post(_uri('activity_lessons.php'), headers: _adminHeaders,
          body: jsonEncode({'activity': activity, 'topic_id': topicId, 'word_ids': wordIds})));

  Future<Map<String, dynamic>> assignedWordsFor(String activity) =>
      _get('activity_lessons.php?activity=$activity');

  /// Compatibility for the original Teacher Dashboard lesson-word editor.
  /// Uses the same activity-assignment endpoint as the newer activity editor.
  Future<Map<String, dynamic>> adminLessonWords(int topicId) async {
    final catalog = await adminWords();
    final selection = await lessonActivitySelection('learn_words', topicId);
    final rawIds = (selection['word_ids'] as List?) ?? const [];
    final ids = rawIds.map((e) => int.tryParse('$e') ?? -1).where((id) => id >= 0).toList();
    return {
      'words': [
        for (final word in catalog.words)
          if (word.topicId == topicId)
            {'word_id': word.id, 'pangasinan': word.pangasinan, 'english': word.english},
      ],
      'word_ids': ids,
      'automatic': ids.isEmpty,
    };
  }

  Future<void> saveLessonWords(int topicId, List<int> wordIds, {bool automatic = false}) async {
    await publishLessonActivity('learn_words', topicId, automatic ? const <int>[] : wordIds);
  }

  Future<void> deleteStudent(int studentId) => _adminPost('delete_student', {'student_id': studentId});

  /// Frees the name from its tablet (lost or new tablet). Progress is kept.
  Future<void> unlinkTablet(int studentId) => _adminPost('release_device', {'student_id': studentId});

  Future<WordList> adminWords() async => WordList.fromJson(await _adminGet('action=words'));

  /// Adds a word (id == null) or updates one.
  /// Returns the persisted ID for both new and edited words, needed for image uploads.
  Future<int> saveWord({
    int? id,
    required int topicId,
    required String pangasinan,
    required String syllables,
    required String english,
    String? picture,
    String? colorHex,
    String? examplePag,
    String? exampleEn,
  }) async {
    final result = await _adminPost(id == null ? 'add_word' : 'update_word', {
      if (id != null) 'word_id': id,
      'topic_id': topicId,
      'pangasinan': pangasinan,
      'syllables': syllables,
      'english': english,
      'picture': picture ?? '',
      'color_hex': colorHex ?? '',
      if (examplePag != null) 'example_pag': examplePag,
      if (exampleEn != null) 'example_en': exampleEn,
    });
    final savedId = int.tryParse('${result['word_id'] ?? id ?? ''}');
    if (savedId == null || savedId <= 0) {
      throw ApiException('Word saved but no word ID was returned. Refresh the word list before uploading its picture.');
    }
    return savedId;
  }

  Future<void> saveWordImage(int wordId, Uint8List bytes) => _adminPost(
      'save_word_image',
      {'word_id': wordId, 'image_base64': base64Encode(bytes)},
      const Duration(seconds: 30));

  Future<void> deleteWord(int wordId) => _adminPost('delete_word', {'word_id': wordId});

  Future<List<AdminAccount>> admins() async {
    final data = await _adminGet('action=admins');
    return ((data['admins'] as List?) ?? const [])
        .map((e) => AdminAccount.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Adds a teacher who logs in with [label] (teacher name) and [passkey] (secret key).
  Future<void> addAdmin(String label, String passkey) => _adminPost('add_admin', {'label': label, 'passkey': passkey});

  /// Changes the signed-in teacher's own secret key (not the config.php teacher).
  Future<void> changePasskey(String passkey) => _adminPost('change_passkey', {'passkey': passkey});

  // ---------------------------------------------------------------- Voice check (calibration)

  Future<VoiceCheckData> adminVoiceSettings() async {
    final data = await _adminGet('action=voice_settings');
    final v = (data['voice'] as Map?)?['voice_version'];
    if (v != null) voiceVersion = int.tryParse('$v') ?? voiceVersion;
    return VoiceCheckData.fromJson(data);
  }

  /// Saves the class voice settings; only the values given are changed.
  /// Returns how many saved voices were deleted (they are made again at the new speed).
  Future<int> saveVoiceSettings({
    int? aiPassScore,
    int? deviceMatch,
    double? voiceSpeed,
    double? slowSpeed,
    double? voiceNoise,
    double? voiceRhythm,
    double? syllableRate,
    bool? teacherVoice,
    bool? womanVoice,
    bool? syllableVoice,
  }) async {
    final data = await _adminPost('save_voice_settings', {
      if (aiPassScore != null) 'ai_pass_score': aiPassScore,
      if (deviceMatch != null) 'device_match': deviceMatch,
      if (voiceSpeed != null) 'voice_speed': voiceSpeed,
      if (slowSpeed != null) 'slow_speed': slowSpeed,
      if (voiceNoise != null) 'voice_noise': voiceNoise,
      if (voiceRhythm != null) 'voice_rhythm': voiceRhythm,
      if (syllableRate != null) 'syllable_rate': syllableRate,
      if (teacherVoice != null) 'teacher_voice': teacherVoice ? 1 : 0,
      if (womanVoice != null) 'woman_voice': womanVoice ? 1 : 0,
      if (syllableVoice != null) 'syllable_voice': syllableVoice ? 1 : 0,
    });
    final rules = data['rules'];
    if (rules is Map && rules['voice_version'] != null) voiceVersion = int.tryParse('${rules['voice_version']}') ?? voiceVersion;
    return int.tryParse('${data['voices_cleared'] ?? 0}') ?? 0;
  }

  /// Saves a native-speaker recording of a word (Voice check). [ms] = length of the speech.
  /// It plays before Giya's AI voice on every tablet.
  Future<String> saveRecording(int wordId, Uint8List wav, int ms) async {
    final data = await _adminPost('save_recording', {'word_id': wordId, 'wav_base64': base64Encode(wav), 'ms': ms},
        const Duration(seconds: 60));
    if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
    final file = data['audio_file'];
    if (file is! String || file.isEmpty) throw StateError('The server did not return a saved recording path.');
    return file;
  }

  /// Syllable voice: every syllable of the word list and which are recorded.
  Future<SyllableBank> adminSyllables() async => SyllableBank.fromJson(await _adminGet('action=syllables'));

  /// Saves a native speaker's recording of one syllable ("ma"). Words whose syllables are all
  /// recorded are then said with these real syllables.
  Future<void> saveSyllable(String syllable, Uint8List wav) async {
    final data = await _adminPost('save_syllable', {'syllable': syllable, 'wav_base64': base64Encode(wav)}, const Duration(seconds: 60));
    if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
  }

  Future<void> deleteSyllable(String syllable) async {
    final data = await _adminPost('delete_syllable', {'syllable': syllable});
    if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
  }

  Future<void> deleteRecording(int wordId) async {
    final data = await _adminPost('delete_recording', {'word_id': wordId});
    if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
  }

  /// Giya AI listens to a teacher's test recording (nothing is saved).
  Future<CalibrationResult> calibrate(int wordId, Uint8List wav) async {
    final data = await _send(
      () => _client.post(
        _uri('ai.php?action=calibrate&word_id=$wordId'),
        headers: {..._adminHeaders, 'Content-Type': 'audio/wav'},
        body: wav,
      ),
      kick: false,
      timeout: const Duration(seconds: 70),
    );
    return CalibrationResult.fromJson(data);
  }

  /// Saves one Voice check test: what was heard, its score, and whether the word was really said right.
  Future<VoiceStats> saveVoiceTest({
    required String engine,
    required int wordId,
    required String heard,
    required int score,
    required bool saidRight,
    String? speaker,
  }) async {
    final data = await _adminPost('save_voice_test', {
      'engine': engine,
      'word_id': wordId,
      'heard': heard,
      'score': score,
      'said_right': saidRight,
      if (speaker != null) 'speaker': speaker,
    });
    return VoiceStats.fromJson(data['stats'] is Map ? Map<String, dynamic>.from(data['stats'] as Map) : null);
  }

  Future<void> clearVoiceTests(String engine) => _adminPost('clear_voice_tests', {'engine': engine});

  /// Deletes Giya's saved voice for one word (or every word when [wordId] is null) so it is made again.
  Future<void> remakeVoice({int? wordId}) async {
    final data = await _adminPost('remake_voice', {if (wordId != null) 'word_id': wordId});
    if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
  }

  /// Levels & quests: locked levels on/off and the quiz pass rate.
  Future<LevelSettings> adminSettings() async => LevelSettings.fromJson(await _adminGet('action=settings'));

  Future<ClassRules> saveAdminSettings({required bool lockLevels, required int passRate}) async {
    final data = await _adminPost('save_settings', {'lock_levels': lockLevels, 'pass_rate': passRate});
    return ClassRules.fromJson(Map<String, dynamic>.from(data['rules'] as Map));
  }

  Future<void> removeAdmin(int adminId) => _adminPost('remove_admin', {'admin_id': adminId});

  Future<ProgressLeaderboard> adminProgressLeaderboard(String period) async =>
      ProgressLeaderboard.fromJson(await _adminGet('action=progress_leaderboard&period=$period'));

  Future<String> progressReportUrl(String period, {bool csv = false}) async {
    final data = await _adminPost('export_ticket', {'kind': csv ? 'progress_${period}_csv' : 'progress_$period'});
    return '${_session.apiBase}/${data['path']}';
  }

  /// A one-time link (2 minutes) to download a CSV report: the whole class, or one student.
  Future<String> exportUrl({int? studentId, bool wordList = false}) async {
    final data = await _adminPost('export_ticket', {
      'kind': wordList ? 'words' : (studentId == null ? 'class' : 'student'),
      if (studentId != null && !wordList) 'student_id': studentId,
    });
    return '${_session.apiBase}/${data['path']}';
  }

  /// Adds many words at once (Words → Import). Each row: pangasinan, english, and optionally
  /// category, syllables, stress, say_as, picture. Words already in iGiya are skipped.
  /// A big import (thousands of words) takes minutes on a school computer: wait up to 15 minutes.
  Future<WordImportResult> importWords(List<Map<String, dynamic>> rows) async => WordImportResult.fromJson(
      await _adminPost('import_words', {'rows': rows}, Duration(seconds: rows.length > 300 ? 900 : 60)));

  /// "Say it like" (how Giya's voice reads a word) and its stressed syllable (1 = first).
  Future<void> savePronunciation(int wordId, {String? sayAs, int? stress}) async {
    final data = await _adminPost('save_pronunciation', {'word_id': wordId, 'say_as': sayAs ?? '', 'stress': stress ?? ''});
    if (data['voice_version'] != null) voiceVersion = int.tryParse('${data['voice_version']}') ?? voiceVersion;
  }

  /// What each admin did (Admin Dashboard → Security).
  Future<SecurityReport> activityLog() async => SecurityReport.fromJson(await _adminGet('action=log'));

  /// Closes every other open Admin Dashboard. Returns how many were closed.
  Future<int> signOutOthers() async {
    final data = await _adminPost('sign_out_others');
    return (data['closed'] as num?)?.toInt() ?? 0;
  }

  /// Ends the dashboard session on the server and on this device.
  Future<void> adminLogout() async {
    try {
      await _adminPost('logout');
    } catch (_) {
      // Already ended or offline: forget it on this device anyway.
    }
    await _session.logoutAdmin();
  }

  static String newQuizSession() =>
      'quiz-${DateTime.now().millisecondsSinceEpoch}-${DateTime.now().microsecond.toRadixString(36)}';
}

/// JSON object from a server answer (top level so it can run in a background isolate).
Map<String, dynamic> decodeJsonMap(Uint8List bytes) => Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);
