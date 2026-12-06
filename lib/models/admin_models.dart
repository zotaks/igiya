/// Data used by the Admin Dashboard (backend/igiya/api/admin.php).
library;

import 'models.dart';

int _int(dynamic v) => v is int ? v : int.tryParse('${v ?? 0}') ?? 0;

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v'.replaceFirst(' ', 'T'));

List<Map<String, dynamic>> _list(dynamic v) =>
    ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// A teacher who opened the dashboard with their teacher name and secret key.
class AdminSession {
  const AdminSession({required this.label, required this.token});

  final String label;
  final String token;

  factory AdminSession.fromJson(Map<String, dynamic> j) => AdminSession(label: '${j['label']}', token: '${j['token']}');

  Map<String, dynamic> toJson() => {'label': label, 'token': token};
}

class DashboardStats {
  const DashboardStats({
    required this.totalStudents,
    required this.onlineNow,
    required this.activeToday,
    required this.answersToday,
    required this.correctToday,
    required this.quizzesToday,
    required this.totalWords,
    this.dailyQuestsDone = 0,
  });

  final int totalStudents;
  final int onlineNow;
  final int activeToday;
  final int answersToday;
  final int correctToday;
  final int quizzesToday;
  final int totalWords;

  /// Students who finished all of today's daily quests.
  final int dailyQuestsDone;

  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
        totalStudents: _int(j['total_students']),
        onlineNow: _int(j['online_now']),
        activeToday: _int(j['active_today']),
        answersToday: _int(j['answers_today']),
        correctToday: _int(j['correct_today']),
        quizzesToday: _int(j['quizzes_today']),
        totalWords: _int(j['total_words']),
        dailyQuestsDone: _int(j['daily_quests_done']),
      );
}

/// One row of the dashboard's student list.
class StudentRow {
  const StudentRow({
    required this.id,
    required this.name,
    required this.online,
    required this.secondsSinceSeen,
    required this.wordsLearned,
    required this.totalWords,
    required this.stars,
    required this.answersToday,
    required this.listenFindCorrect,
    required this.sayItCorrect,
    required this.buildWordCorrect,
    required this.quizCorrect,
    required this.quizAnswered,
    this.tabletLinked = false,
    this.lastActivity,
    this.joined,
    this.avatar,
    this.experience,
  });

  final int id;
  final String name;
  final bool online;

  /// How much Pangasinan the learner said they know: new, some or fluent (guest profiles, v17).
  final String? experience;

  /// The learner's own avatar (null until they make one).
  final Avatar? avatar;

  /// Seconds since the app last reported this student; null if never.
  final int? secondsSinceSeen;
  final int wordsLearned;
  final int totalWords;
  final int stars;
  final int answersToday;
  final int listenFindCorrect;
  final int sayItCorrect;
  final int buildWordCorrect;
  final int quizCorrect;
  final int quizAnswered;

  /// The name is linked to one tablet (one name = one tablet).
  final bool tabletLinked;
  final DateTime? lastActivity;
  final DateTime? joined;

  factory StudentRow.fromJson(Map<String, dynamic> j) => StudentRow(
        id: _int(j['student_id']),
        name: '${j['full_name']}',
        online: j['online'] == true,
        secondsSinceSeen: j['seconds_since_seen'] == null ? null : _int(j['seconds_since_seen']),
        wordsLearned: _int(j['words_mastered']),
        totalWords: _int(j['total_words']),
        stars: _int(j['stars']),
        answersToday: _int(j['answers_today']),
        listenFindCorrect: _int(j['listen_find_correct']),
        sayItCorrect: _int(j['say_it_correct']),
        buildWordCorrect: _int(j['build_word_correct']),
        quizCorrect: _int(j['quiz_correct']),
        quizAnswered: _int(j['quiz_answered']),
        tabletLinked: j['tablet_linked'] == true,
        lastActivity: _date(j['last_activity']),
        joined: _date(j['created_at']),
        avatar: j['avatar'] is Map ? Avatar.fromJson(Map<String, dynamic>.from(j['avatar'] as Map)) : null,
        experience: j['experience'] == null ? null : '${j['experience']}',
      );
}

/// One saved answer (dashboard activity feed and student detail).
class AnswerRow {
  const AnswerRow({
    required this.activity,
    required this.word,
    required this.isCorrect,
    this.studentId,
    this.studentName,
    this.english,
    this.difficulty,
    this.answerGiven,
    this.at,
  });

  final String activity;
  final String word;
  final bool isCorrect;
  final int? studentId;
  final String? studentName;
  final String? english;
  final String? difficulty;
  final String? answerGiven;
  final DateTime? at;

  factory AnswerRow.fromJson(Map<String, dynamic> j) => AnswerRow(
        activity: '${j['activity']}',
        word: '${j['pangasinan']}',
        isCorrect: _int(j['is_correct']) == 1,
        studentId: j['student_id'] == null ? null : _int(j['student_id']),
        studentName: j['full_name'] as String?,
        english: j['english'] as String?,
        difficulty: j['difficulty'] as String?,
        answerGiven: j['answer_given'] as String?,
        at: _date(j['created_at']),
      );
}

class DashboardOverview {
  const DashboardOverview({required this.adminLabel, required this.stats, required this.students, required this.recent, this.rules});

  final String adminLabel;
  final DashboardStats stats;
  final List<StudentRow> students;
  final List<AnswerRow> recent;

  /// Locked levels on/off and the pass rate (null from an older server).
  final ClassRules? rules;

  factory DashboardOverview.fromJson(Map<String, dynamic> j) => DashboardOverview(
        adminLabel: '${(j['admin'] as Map?)?['label'] ?? ''}',
        stats: DashboardStats.fromJson(Map<String, dynamic>.from(j['stats'] as Map)),
        students: _list(j['students']).map(StudentRow.fromJson).toList(),
        recent: _list(j['recent']).map(AnswerRow.fromJson).toList(),
        rules: j['rules'] is Map ? ClassRules.fromJson(Map<String, dynamic>.from(j['rules'] as Map)) : null,
      );
}

/// A student's full report, as seen by the teacher.
class StudentDetail {
  const StudentDetail({
    required this.id,
    required this.report,
    required this.online,
    required this.quizzesTaken,
    required this.answers,
    this.tabletLinked = false,
    this.tabletLinkedAt,
    this.joined,
    this.lastLogin,
    this.lastSeen,
  });

  final int id;
  final ProgressReport report;
  final bool online;
  final int quizzesTaken;
  final List<AnswerRow> answers;

  /// The name is linked to one tablet; the admin can unlink it.
  final bool tabletLinked;
  final DateTime? tabletLinkedAt;
  final DateTime? joined;
  final DateTime? lastLogin;
  final DateTime? lastSeen;

  factory StudentDetail.fromJson(Map<String, dynamic> j) {
    final s = Map<String, dynamic>.from(j['summary'] as Map);
    return StudentDetail(
      id: _int(s['student_id']),
      report: ProgressReport.fromJson(j),
      online: s['online'] == true,
      quizzesTaken: _int(s['quizzes_taken']),
      answers: _list(j['answers']).map(AnswerRow.fromJson).toList(),
      tabletLinked: s['tablet_linked'] == true,
      tabletLinkedAt: _date(s['tablet_linked_at']),
      joined: _date(s['joined']),
      lastLogin: _date(s['last_login']),
      lastSeen: _date(s['last_seen']),
    );
  }
}

/// A lesson of the word list, e.g. "Animals 2" = category Animals, lesson 2.
class AdminTopic {
  const AdminTopic({required this.id, required this.name, String? category, this.lesson = 1, this.sortOrder = 0})
      : category = category ?? name;

  final int id;
  final String name;

  /// The group of lessons ("Animals"); the topic name on an older server.
  final String category;

  /// 1 = the first lesson of the category.
  final int lesson;
  final int sortOrder;

  factory AdminTopic.fromJson(Map<String, dynamic> j) {
    final name = '${j['name']}';
    final category = '${j['category'] ?? ''}'.trim();
    return AdminTopic(
      id: _int(j['topic_id']),
      name: name,
      category: category.isEmpty ? name : category,
      lesson: j['lesson'] == null ? 1 : _int(j['lesson']),
      sortOrder: _int(j['sort_order']),
    );
  }
}

/// A word in the word manager.
class ProgressLeaderboard {
  const ProgressLeaderboard({required this.start, required this.end, required this.rows});

  final String start;
  final String end;
  final List<ProgressLeaderboardRow> rows;

  factory ProgressLeaderboard.fromJson(Map<String, dynamic> json) => ProgressLeaderboard(
        start: '${json['start']}',
        end: '${json['end']}',
        rows: _list(json['rows']).map(ProgressLeaderboardRow.fromJson).toList(),
      );
}

class ProgressLeaderboardRow {
  const ProgressLeaderboardRow({
    required this.rank,
    required this.name,
    required this.xp,
    required this.answers,
    required this.correct,
    required this.wordsViewed,
    required this.daysActive,
  });

  final int rank;
  final String name;
  final int xp;
  final int answers;
  final int correct;
  final int wordsViewed;
  final int daysActive;

  factory ProgressLeaderboardRow.fromJson(Map<String, dynamic> json) => ProgressLeaderboardRow(
        rank: _int(json['rank']),
        name: '${json['name']}',
        xp: _int(json['xp']),
        answers: _int(json['answers']),
        correct: _int(json['correct']),
        wordsViewed: _int(json['words_viewed']),
        daysActive: _int(json['days_active']),
      );
}

class AdminWord {
  const AdminWord({
    required this.id,
    required this.topicId,
    required this.topic,
    required this.pangasinan,
    required this.syllables,
    required this.english,
    required this.timesAnswered,
    this.picture,
    this.imageFile,
    this.colorHex,
    this.source,
    String? category,
    this.stress,
    this.sayAs,
    this.examplePag,
    this.exampleEn,
  }) : category = category ?? topic;

  final int id;
  final int topicId;

  /// The lesson name, e.g. "Animals 2".
  final String topic;

  /// The lesson's category, e.g. "Animals" (the topic name on an older server).
  final String category;
  final String pangasinan;

  /// Syllables joined with "-", e.g. "ba-to".
  final String syllables;
  final String english;
  final int timesAnswered;
  final String? picture;
  final String? imageFile;
  final String? colorHex;
  final String? source;

  /// The stressed syllable (1 = first), null if not known.
  final int? stress;

  /// "Say it like": how Giya's voice reads the word when its spelling misleads it (null = as written).
  final String? sayAs;

  /// The example sentence shown under the word card (Pangasinan, English), or null.
  final String? examplePag;
  final String? exampleEn;

  factory AdminWord.fromJson(Map<String, dynamic> j) {
    final topic = '${j['topic']}';
    final category = '${j['category'] ?? ''}'.trim();
    final stress = j['stress'] == null ? 0 : _int(j['stress']);
    final sayAs = '${j['say_as'] ?? ''}'.trim();
    return AdminWord(
      id: _int(j['word_id']),
      topicId: _int(j['topic_id']),
      topic: topic,
      category: category.isEmpty ? topic : category,
      pangasinan: '${j['pangasinan']}',
      syllables: '${j['syllables']}',
      english: j['pangasinan'] == 'onla kami la' && j['english'] == 'we are going now'
          ? 'we are leaving now'
          : '${j['english']}',
      timesAnswered: _int(j['times_answered']),
      picture: j['picture'] as String?,
      imageFile: j['image_file'] as String?,
      colorHex: j['color_hex'] as String?,
      source: j['source'] as String?,
      stress: stress > 0 ? stress : null,
      sayAs: sayAs.isEmpty ? null : sayAs,
      examplePag: '${j['example_pag'] ?? ''}'.trim().isEmpty ? null : '${j['example_pag']}'.trim(),
      exampleEn: '${j['example_en'] ?? ''}'.trim().isEmpty ? null : '${j['example_en']}'.trim(),
    );
  }

  /// The syllables, e.g. ["a", "so"].
  List<String> get syllableList => syllables.split(RegExp(r'[-\s]+')).where((s) => s.isNotEmpty).toList();

  /// Syllables with the stressed one in capitals, e.g. "a·SO" ("a·so" when the stress is not known).
  String get stressed => stressedSyllables(syllables, stress);

  /// The word came from an open dictionary (not checked for the class yet): a Pangasinan speaker should check it.
  bool get needsReview => sourceNeedsReview(source);
}

/// "a-so" + stress 2 → "a·SO".
String stressedSyllables(String syllables, int? stress) {
  final parts = syllables.split(RegExp(r'[-\s]+')).where((s) => s.isNotEmpty).toList();
  return [
    for (var i = 0; i < parts.length; i++) i + 1 == stress ? parts[i].toUpperCase() : parts[i],
  ].join('·');
}

/// Words from the open dictionaries (Benton 1971 via ACD, ABVD) or with an unknown source code
/// need a Pangasinan speaker's check. 'B', 'W', 'C' (iGiya's checked starter words) and words a
/// teacher typed in the word manager ("Added by …") do not.
bool sourceNeedsReview(String? source) {
  final s = (source ?? '').trim();
  if (s.isEmpty) return false;
  if (s.contains('via ACD') || s.contains('ABVD')) return true;
  if (s.startsWith('Added by')) return false;
  const checked = {'B', 'W', 'C'};
  return !s.split(RegExp(r'[,;/ ]+')).where((c) => c.isNotEmpty).every(checked.contains);
}

class WordList {
  const WordList({required this.topics, required this.words});

  final List<AdminTopic> topics;
  final List<AdminWord> words;

  factory WordList.fromJson(Map<String, dynamic> j) => WordList(
        topics: _list(j['topics']).map(AdminTopic.fromJson).toList(),
        words: _list(j['words']).map(AdminWord.fromJson).toList(),
      );
}

/// A teacher who can open the dashboard. The secret key is never sent back.
class AdminAccount {
  const AdminAccount({required this.id, required this.label, required this.builtIn, this.created});

  /// null for the Main Admin set in config.php.
  final int? id;
  final String label;
  final bool builtIn;
  final DateTime? created;

  factory AdminAccount.fromJson(Map<String, dynamic> j) => AdminAccount(
        id: j['admin_id'] == null ? null : _int(j['admin_id']),
        label: '${j['label']}',
        builtIn: j['built_in'] == true,
        created: _date(j['created_at']),
      );
}

/// One line of the admin activity log.
class LogEntry {
  const LogEntry({required this.admin, required this.action, this.details, this.ip, this.at});

  final String admin;
  final String action;
  final String? details;
  final String? ip;
  final DateTime? at;

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        admin: '${j['admin_label']}',
        action: '${j['action']}',
        details: j['details'] as String?,
        ip: j['ip'] as String?,
        at: _date(j['created_at']),
      );

  /// Emoji + words shown for the action.
  String get label => logActionNames[action] ?? action;
}

const logActionNames = {
  'open_dashboard': '🔓 Opened the dashboard',
  'close_dashboard': '🔒 Closed the dashboard',
  'reset_progress': '🔄 Reset progress',
  'delete_student': '🗑️ Deleted a student',
  'rename_student': '✏️ Renamed a student',
  'unlink_tablet': '📱 Unlinked a tablet',
  'add_word': '➕ Added a word',
  'edit_word': '✏️ Edited a word',
  'delete_word': '🗑️ Deleted a word',
  'add_admin': '➕ Added an admin',
  'remove_admin': '🚫 Removed an admin',
  'sign_out_others': '🔒 Closed other dashboards',
  'change_passkey': '🔑 Changed their secret key',
  'export_report': '📄 Downloaded a report',
  'save_settings': '🔐 Changed levels & quests',
  'import_words': '📥 Imported words',
  'save_pronunciation': '🗣️ Changed how a word is said',
  'save_voice_settings': '🎙️ Changed the voice settings',
  'clear_voice_tests': '🧹 Cleared voice check tests',
  'remake_voice': '🔊 Remade Giya’s voice',
};

/// One quest in the pool the server picks from (Levels & quests screen).
class QuestIdea {
  const QuestIdea({required this.emoji, required this.title});

  final String emoji;
  final String title;

  factory QuestIdea.fromJson(Map<String, dynamic> j) => QuestIdea(emoji: '${j['emoji']}', title: '${j['title']}');
}

/// admin.php?action=settings
class LevelSettings {
  const LevelSettings({required this.rules, required this.quizQuestions, required this.dailyQuests, required this.weeklyQuests});

  final ClassRules rules;

  /// Questions per quiz level, e.g. {easy: 5, medium: 8, hard: 10}.
  final Map<String, int> quizQuestions;

  /// The quest pools. The first quest of each is in every set; 2 more are picked.
  final List<QuestIdea> dailyQuests;
  final List<QuestIdea> weeklyQuests;

  factory LevelSettings.fromJson(Map<String, dynamic> j) {
    final q = Map<String, dynamic>.from((j['quests'] as Map?) ?? const {});
    return LevelSettings(
      rules: ClassRules.fromJson(Map<String, dynamic>.from(j['rules'] as Map)),
      quizQuestions: {for (final e in Map<String, dynamic>.from((j['quiz_questions'] as Map?) ?? const {}).entries) e.key: _int(e.value)},
      dailyQuests: _list(q['daily']).map(QuestIdea.fromJson).toList(),
      weeklyQuests: _list(q['weekly']).map(QuestIdea.fromJson).toList(),
    );
  }
}

/// admin.php?action=log
class SecurityReport {
  const SecurityReport({required this.log, required this.openDashboards, required this.devicesWithWrongKeys, required this.idleMinutes});

  final List<LogEntry> log;
  final int openDashboards;
  final int devicesWithWrongKeys;
  final int idleMinutes;

  factory SecurityReport.fromJson(Map<String, dynamic> j) => SecurityReport(
        log: _list(j['log']).map(LogEntry.fromJson).toList(),
        openDashboards: _int(j['open_dashboards']),
        devicesWithWrongKeys: _int(j['devices_with_wrong_keys']),
        idleMinutes: _int(j['idle_minutes']),
      );
}

/// "online now", "5 min ago", "2 h ago", "3 days ago", "never".
String seenAgo(int? seconds, {bool online = false}) {
  if (online) return 'online now';
  if (seconds == null) return 'never';
  if (seconds < 60) return 'just now';
  if (seconds < 3600) return '${seconds ~/ 60} min ago';
  if (seconds < 86400) return '${seconds ~/ 3600} h ago';
  final d = seconds ~/ 86400;
  return d == 1 ? 'yesterday' : '$d days ago';
}

/// Short date and time, e.g. "Oct 9, 2:05 PM".
String shortDateTime(DateTime? d) {
  if (d == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${months[d.month - 1]} ${d.day}, $h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Activity keys → names shown to the teacher.
const activityNames = {
  'learn_words': 'Learn Words',
  'listen_find': 'Listen & Find',
  'say_it': 'Say It!',
  'build_word': 'Build the Word',
  'quiz': 'Quiz',
  'review': 'Smart Review',
  'memory_match': 'Memory Match',
  'animal_sounds': 'Animal Sounds',
  'yes_no': 'Yes or No',
};

// ---------------------------------------------------------------- Voice check (calibration)

/// Class voice settings (admin.php?action=voice_settings → voice).
class VoiceSettings {
  const VoiceSettings({
    required this.aiPassScore,
    required this.deviceMatch,
    required this.voiceSpeed,
    required this.slowSpeed,
    this.voiceNoise = 0.55,
    this.voiceRhythm = 0.65,
    this.syllableRate = 3.0,
    this.teacherVoice = false,
    this.womanVoice = true,
    this.voiceVersion = 0,
    this.updatedBy,
    this.updatedAt,
  });

  /// Giya AI pronunciation score that counts as right (40-95).
  final int aiPassScore;

  /// % the tablet's own recognizer must match the word (50-95).
  final int deviceMatch;

  /// Speed of Giya's Pangasinan voice: normal (0.6-1.4) and Slow voice (0.5-0.9).
  final double voiceSpeed;
  final double slowSpeed;

  /// "Expression" of Giya's voice (0.3 steady and clear … 0.9 lively).
  final double voiceNoise;

  /// "Rhythm" of Giya's voice (0.3 even syllables … 1.0 free).
  final double voiceRhythm;

  /// Pace of Giya's voice in syllables per second at normal speed (1.5-5.0).
  final double syllableRate;

  /// Giya's AI voice sounds like the native speaker recorded in Voice check.
  final bool teacherVoice;

  /// Giya's AI voice is a woman's voice (the Meta MMS voice changed by the AI service).
  final bool womanVoice;
  final int voiceVersion;
  final String? updatedBy;
  final DateTime? updatedAt;

  factory VoiceSettings.fromJson(Map<String, dynamic> j) => VoiceSettings(
        aiPassScore: _int(j['ai_pass_score'] ?? 75),
        deviceMatch: _int(j['device_match'] ?? 70),
        voiceSpeed: _double(j['voice_speed'], 1.0),
        slowSpeed: _double(j['slow_speed'], 0.75),
        voiceNoise: _double(j['voice_noise'], 0.55),
        voiceRhythm: _double(j['voice_rhythm'], 0.65),
        syllableRate: _double(j['syllable_rate'], 3.0),
        teacherVoice: _int(j['teacher_voice']) == 1,
        womanVoice: j['woman_voice'] == null || _int(j['woman_voice']) == 1,
        voiceVersion: _int(j['voice_version']),
        updatedBy: j['updated_by'] == null ? null : '${j['updated_by']}',
        updatedAt: _date(j['updated_at']),
      );
}

double _double(dynamic v, double fallback) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? fallback);

/// Agreement with the teacher at one pass score.
class VoicePoint {
  const VoicePoint({required this.passScore, this.accuracy, this.falseAccepts = 0, this.falseRejects = 0});

  final int passScore;

  /// % of tests where Giya (or the tablet) agreed with the teacher; null with no tests.
  final int? accuracy;

  /// Said wrong, but counted as right.
  final int falseAccepts;

  /// Said right, but counted as wrong.
  final int falseRejects;

  factory VoicePoint.fromJson(Map<String, dynamic> j) => VoicePoint(
        passScore: _int(j['pass_score']),
        accuracy: j['accuracy'] == null ? null : _int(j['accuracy']),
        falseAccepts: _int(j['false_accepts']),
        falseRejects: _int(j['false_rejects']),
      );
}

/// Voice check results for Giya AI ('ai') or the tablet's recognizer ('device').
class VoiceStats {
  const VoiceStats({required this.engine, required this.tests, required this.saidRight, required this.saidWrong, required this.current, this.suggested, this.curve = const []});

  static const empty = VoiceStats(engine: '', tests: 0, saidRight: 0, saidWrong: 0, current: VoicePoint(passScore: 70));

  final String engine;
  final int tests;
  final int saidRight;
  final int saidWrong;
  final VoicePoint current;

  /// The pass score that agrees best with the teacher (null until 10+ tests, 3+ of each kind).
  final VoicePoint? suggested;
  final List<VoicePoint> curve;

  factory VoiceStats.fromJson(Map<String, dynamic>? j) {
    if (j == null) return empty;
    return VoiceStats(
      engine: '${j['engine'] ?? ''}',
      tests: _int(j['tests']),
      saidRight: _int(j['said_right']),
      saidWrong: _int(j['said_wrong']),
      current: VoicePoint.fromJson(Map<String, dynamic>.from((j['current'] as Map?) ?? const {})),
      suggested: j['suggested'] is Map ? VoicePoint.fromJson(Map<String, dynamic>.from(j['suggested'] as Map)) : null,
      curve: _list(j['curve']).map(VoicePoint.fromJson).toList(),
    );
  }
}

/// One saved Voice check test.
class VoiceTest {
  const VoiceTest({required this.engine, required this.word, required this.heard, required this.score, required this.saidRight, this.speaker, this.at});

  final String engine;
  final String word;
  final String heard;
  final int score;
  final bool saidRight;
  final String? speaker;
  final DateTime? at;

  factory VoiceTest.fromJson(Map<String, dynamic> j) => VoiceTest(
        engine: '${j['engine']}',
        word: '${j['pangasinan']}',
        heard: '${j['heard'] ?? ''}',
        score: _int(j['score']),
        saidRight: _int(j['said_right']) == 1,
        speaker: j['speaker'] == null ? null : '${j['speaker']}',
        at: _date(j['created_at']),
      );
}

/// A word in the Voice check word picker.
class VoiceWord {
  const VoiceWord({
    required this.id,
    required this.pangasinan,
    required this.english,
    this.syllables = const [],
    this.stress,
    this.sayAs,
    this.audioFile,
    this.recordingMs,
  });

  /// Native-speaker recording on the server (audio/words/…), or null.
  final String? audioFile;

  /// Length of the recorded speech in ms (made in Voice check), or null.
  final int? recordingMs;

  bool get hasRecording => audioFile != null && audioFile!.isNotEmpty;

  final int id;
  final String pangasinan;
  final String english;

  /// ["a", "so"]
  final List<String> syllables;

  /// Stressed syllable, 1 = first (null = not known).
  final int? stress;

  /// "Say it like": what Giya's voice reads instead of the spelling (null = the word itself).
  final String? sayAs;

  /// "a·SO"
  String get hint => [for (var i = 0; i < syllables.length; i++) stress == i + 1 ? syllables[i].toUpperCase() : syllables[i]].join('·');

  factory VoiceWord.fromJson(Map<String, dynamic> j) => VoiceWord(
        id: _int(j['word_id']),
        pangasinan: '${j['pangasinan']}',
        english: '${j['english']}',
        syllables: '${j['syllables'] ?? j['pangasinan']}'.split('-').where((s) => s.isNotEmpty).toList(),
        stress: j['stress'] == null ? null : _int(j['stress']),
        sayAs: (j['say_as'] == null || '${j['say_as']}'.trim().isEmpty) ? null : '${j['say_as']}',
        audioFile: j['audio_file'] == null ? null : '${j['audio_file']}',
        recordingMs: j['recording_ms'] == null ? null : _int(j['recording_ms']),
      );
}

/// One syllable of the word list for the syllable voice (Teacher Dashboard → Syllable voice).
class SyllableEntry {
  const SyllableEntry({
    required this.syllable,
    required this.words,
    required this.examples,
    required this.recorded,
    this.file = '',
    this.exampleIds = const [],
  });

  /// As stored: lower case, ë kept ("ma", "dë").
  final String syllable;

  /// How many words use it.
  final int words;

  /// A few of those words.
  final List<String> examples;

  /// Word ids of [examples] (to hear them with the syllable voice).
  final List<int> exampleIds;
  final bool recorded;

  /// The recording on the server, under igiya/audio/ ("syllables/ma.wav").
  final String file;

  factory SyllableEntry.fromJson(Map<String, dynamic> j) => SyllableEntry(
        syllable: '${j['syllable'] ?? ''}',
        words: _int(j['words']),
        examples: ((j['examples'] as List?) ?? const []).map((e) => '$e').toList(),
        recorded: j['recorded'] == true,
        file: '${j['file'] ?? ''}',
        exampleIds: ((j['example_ids'] as List?) ?? const []).map(_int).toList(),
      );
}

/// A word whose Giya AI voice the speech recognizer did not hear well: fix it first.
class UnclearWord {
  const UnclearWord({required this.wordId, required this.word, required this.score, required this.heard, required this.syllables});

  final int wordId;
  final String word;

  /// 0-100: how well the recognizer heard Giya's own voice of the word.
  final int score;

  /// What it heard instead ("so" for "aso"), or ''.
  final String heard;

  /// The word's syllables and whether each is recorded.
  final List<({String syllable, bool recorded})> syllables;

  factory UnclearWord.fromJson(Map<String, dynamic> j) => UnclearWord(
        wordId: _int(j['word_id']),
        word: '${j['word'] ?? ''}',
        score: _int(j['score']),
        heard: '${j['heard'] ?? ''}',
        syllables: [
          for (final s in (j['syllables'] as List?) ?? const [])
            (syllable: '${(s as Map)['syllable'] ?? ''}', recorded: s['recorded'] == true),
        ],
      );
}

/// admin.php?action=syllables: every syllable, most used first, and how many words are ready.
class SyllableBank {
  const SyllableBank({
    required this.syllables,
    required this.recorded,
    required this.wordsTotal,
    required this.wordsReady,
    required this.inUse,
    this.unclear = const [],
  });

  final List<SyllableEntry> syllables;
  final int recorded;
  final int wordsTotal;

  /// Words whose syllables are all recorded (they use the syllable voice).
  final int wordsReady;

  /// The syllable voice is turned on.
  final bool inUse;

  /// Words Giya AI may say unclearly, worst first.
  final List<UnclearWord> unclear;

  factory SyllableBank.fromJson(Map<String, dynamic> j) => SyllableBank(
        syllables: ((j['syllables'] as List?) ?? const []).map((e) => SyllableEntry.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        recorded: _int(j['recorded']),
        wordsTotal: _int(j['words_total']),
        wordsReady: _int(j['words_ready']),
        inUse: j['use_syllable_voice'] != false,
        unclear: ((j['unclear'] as List?) ?? const []).map((e) => UnclearWord.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );
}

/// Native-speaker recordings made in Voice check.
class RecordingSummary {
  const RecordingSummary({this.count = 0, this.seconds = 0, this.syllablesPerSecond});

  final int count;
  final double seconds;

  /// The speaker's own pace (null until something is recorded).
  final double? syllablesPerSecond;

  factory RecordingSummary.fromJson(Map<String, dynamic>? j) => j == null
      ? const RecordingSummary()
      : RecordingSummary(
          count: _int(j['count']),
          seconds: _double(j['seconds'], 0),
          syllablesPerSecond: j['syllables_per_second'] == null ? null : _double(j['syllables_per_second'], 0),
        );
}

/// admin.php?action=voice_settings
class VoiceCheckData {
  const VoiceCheckData({
    required this.settings,
    required this.ai,
    required this.device,
    required this.recent,
    required this.words,
    this.recordings = const RecordingSummary(),
  });

  final VoiceSettings settings;
  final VoiceStats ai;
  final VoiceStats device;
  final List<VoiceTest> recent;
  final List<VoiceWord> words;
  final RecordingSummary recordings;

  factory VoiceCheckData.fromJson(Map<String, dynamic> j) {
    final stats = Map<String, dynamic>.from((j['stats'] as Map?) ?? const {});
    return VoiceCheckData(
      settings: VoiceSettings.fromJson(Map<String, dynamic>.from((j['voice'] as Map?) ?? const {})),
      ai: VoiceStats.fromJson(stats['ai'] == null ? null : Map<String, dynamic>.from(stats['ai'] as Map)),
      device: VoiceStats.fromJson(stats['device'] == null ? null : Map<String, dynamic>.from(stats['device'] as Map)),
      recent: _list(j['recent']).map(VoiceTest.fromJson).toList(),
      words: _list(j['words']).map(VoiceWord.fromJson).toList(),
      recordings: RecordingSummary.fromJson(j['recordings'] is Map ? Map<String, dynamic>.from(j['recordings'] as Map) : null),
    );
  }
}

/// What Giya AI heard in a Voice check recording (ai.php?action=calibrate). Not saved.
class CalibrationResult {
  const CalibrationResult({required this.heard, required this.score, required this.passed, required this.passScore, this.confidence, this.levelDb, this.seconds});

  final String heard;
  final int score;
  final bool passed;
  final int passScore;

  /// The model's own certainty (0-1).
  final double? confidence;

  /// Loudness of the speech in dBFS (about -20 is good, under -35 too quiet).
  final double? levelDb;

  /// Length of the speech after silence was cut, in seconds.
  final double? seconds;

  factory CalibrationResult.fromJson(Map<String, dynamic> j) => CalibrationResult(
        heard: '${j['heard'] ?? ''}',
        score: _int(j['score']),
        passed: j['passed'] == true,
        passScore: _int(j['pass_score'] ?? 70),
        confidence: j['confidence'] == null ? null : _double(j['confidence'], 0),
        levelDb: j['level_db'] == null ? null : _double(j['level_db'], 0),
        seconds: j['seconds'] == null ? null : _double(j['seconds'], 0),
      );
}

/// admin.php import_words
class WordImportResult {
  const WordImportResult({required this.added, required this.skipped, required this.lessons, this.errors = const []});

  final int added;

  /// Already in iGiya (same word and meaning).
  final int skipped;

  /// New lessons made for the words.
  final int lessons;
  final List<String> errors;

  factory WordImportResult.fromJson(Map<String, dynamic> j) => WordImportResult(
        added: _int(j['added']),
        skipped: _int(j['skipped']),
        lessons: _int(j['lessons']),
        errors: ((j['errors'] as List?) ?? const []).map((e) => '$e').toList(),
      );
}

/// Words → Import: rows pasted from Excel / Google Sheets (tab-separated) or CSV lines,
/// ready for ApiService.importWords. The first line may be a header naming the columns
/// (pangasinan, english, category, syllables, stress, say_as, picture); without one the
/// columns are taken in that order.
class WordImportRows {
  const WordImportRows({required this.rows, required this.lines, this.problems = const [], this.hasHeader = false});

  static const empty = WordImportRows(rows: [], lines: []);

  static const columns = ['pangasinan', 'english', 'category', 'syllables', 'stress', 'say_as', 'picture'];

  /// Header names (lower case, spaces as "_") → column.
  static const _aliases = {
    'pangasinan': 'pangasinan',
    'pangasinan_word': 'pangasinan',
    'word': 'pangasinan',
    'english': 'english',
    'english_meaning': 'english',
    'meaning': 'english',
    'category': 'category',
    'syllables': 'syllables',
    'stress': 'stress',
    'stressed_syllable': 'stress',
    'say_as': 'say_as',
    'sayas': 'say_as',
    'say_it_like': 'say_as',
    'picture': 'picture',
    'emoji': 'picture',
  };

  /// One map per word: pangasinan, english and (when given) category, syllables, stress, say_as, picture.
  final List<Map<String, dynamic>> rows;

  /// The pasted line each row came from (1 = first line), for messages.
  final List<int> lines;

  /// Lines left out because the Pangasinan word or the English meaning is missing.
  final List<String> problems;
  final bool hasHeader;

  factory WordImportRows.parse(String text) {
    final all = text.split(RegExp(r'\r\n|\r|\n'));
    final first = all.indexWhere((l) => l.trim().isNotEmpty);
    if (first < 0) return empty;
    final head = all[first];
    final sep = text.contains('\t') ? '\t' : (head.contains(',') ? ',' : (head.contains(';') ? ';' : ','));

    final headCells = split(head, sep).map((c) => c.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_')).toList();
    final hasHeader = headCells.any((c) => _aliases[c] == 'pangasinan' || _aliases[c] == 'english');
    final order = hasHeader ? [for (final c in headCells) _aliases[c]] : columns;

    final rows = <Map<String, dynamic>>[];
    final lines = <int>[];
    final problems = <String>[];
    for (var i = hasHeader ? first + 1 : first; i < all.length; i++) {
      if (all[i].trim().isEmpty) continue;
      final cells = split(all[i], sep);
      if (cells.every((c) => c.trim().isEmpty)) continue; // an empty spreadsheet row, e.g. ",,,"
      final row = <String, dynamic>{};
      for (var c = 0; c < cells.length && c < order.length; c++) {
        final key = order[c];
        final v = cells[c].trim();
        if (key == null || v.isEmpty || row.containsKey(key)) continue;
        if (key == 'stress') {
          final n = int.tryParse(v);
          if (n != null && n > 0) row[key] = n;
        } else {
          row[key] = v;
        }
      }
      if (row['pangasinan'] == null || row['english'] == null) {
        problems.add('Line ${i + 1}: the Pangasinan word and the English meaning are needed.');
        continue;
      }
      rows.add(row);
      lines.add(i + 1);
    }
    return WordImportRows(rows: rows, lines: lines, problems: problems, hasHeader: hasHeader);
  }

  /// Splits one line into cells. "Quoted" cells may hold the separator, and "" is a quote.
  static List<String> split(String line, String sep) {
    final out = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"' && cell.toString().trim().isEmpty) {
        quoted = true;
      } else if (ch == sep) {
        out.add(cell.toString());
        cell.clear();
      } else {
        cell.write(ch);
      }
    }
    out.add(cell.toString());
    return out;
  }

  /// The server numbers a request's rows from line 2 ("Line 5: …" = its 4th row). Turns that into
  /// the pasted line, for a request that started at row [start] of [rows].
  String fixLineNumber(String error, int start) {
    final m = RegExp(r'^Line (\d+):').firstMatch(error);
    if (m == null) return error;
    final i = start + int.parse(m.group(1)!) - 2;
    if (i < 0 || i >= lines.length) return error;
    return 'Line ${lines[i]}:${error.substring(m.end)}';
  }
}
