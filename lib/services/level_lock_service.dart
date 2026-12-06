import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'word_repository.dart';

/// Locked levels: which quiz levels and Learn Words topics the student may open.
///
/// The server decides (see backend levels_lib.php). Every progress report that
/// reaches the app is passed to [update] (ApiService.onProgress), and the answer
/// is remembered on the tablet per student, so the locks still work offline.
/// If the app has never heard from the server, nothing is locked.
///
/// Activities and quizzes practise words from the open topics (topped up with
/// the next topics when a game needs more words); see WordRepository.pool.
class LevelLocks {
  LevelLocks(this._prefs, this._words);

  static const _kPrefix = 'igiya_locks_';

  final SharedPreferences _prefs;
  final WordRepository _words;

  int? _studentId;
  ClassRules rules = const ClassRules(lockLevels: false);
  bool _known = false;
  bool unlockAll = false;
  Map<String, QuizLevelProgress> _levels = {};
  Map<int, TopicProgress> _topics = {};
  final List<String> _newlyUnlocked = [];

  static Future<LevelLocks> load(WordRepository words) async => LevelLocks(await SharedPreferences.getInstance(), words);

  /// True when levels open in order (and the app knows the student's progress).
  bool get active => _known && rules.lockLevels;

  int get passRate => rules.passRate;

  /// Loads what this tablet last heard about [studentId] (call after login / at Home).
  void loadFor(int studentId) {
    if (_studentId == studentId) return;
    _studentId = studentId;
    _known = false;
    unlockAll = false;
    _levels = {};
    _topics = {};
    rules = const ClassRules(lockLevels: false);
    _newlyUnlocked.clear();
    final raw = _prefs.getString('$_kPrefix$studentId');
    if (raw != null) {
      try {
        _apply(Map<String, dynamic>.from(jsonDecode(raw) as Map), announce: false);
      } catch (_) {
        // Broken copy: wait for the server.
      }
    }
    _pushToWords();
  }

  /// New progress from the server for [studentId].
  void update(int studentId, ProgressReport r) {
    if (_studentId != studentId) loadFor(studentId);
    final data = {
      'rules': r.rules.toJson(),
      'unlock_all': r.unlockAll,
      'levels': [
        for (final l in r.quizLevels)
          {'difficulty': l.difficulty, 'tries': l.tries, 'unlocked': l.unlocked, 'passed': l.passed, 'needs': l.needs, 'best_percent': l.bestPercent},
      ],
      'topics': [
        for (final t in r.topics)
          {'topic_id': t.topicId, 'name': t.name, 'total': t.total, 'seen': t.seen, 'learned': t.learned, 'finished': t.finished, 'unlocked': t.unlocked, 'needs': t.needs},
      ],
    };
    _apply(data, announce: _known);
    _prefs.setString('$_kPrefix$studentId', jsonEncode(data));
    _pushToWords();
  }

  /// New rules only (from quests.php).
  void updateRules(int studentId, ClassRules newRules) {
    if (_studentId != studentId) loadFor(studentId);
    rules = newRules;
    // Keep the saved copy in step, so the new rules also apply offline after a restart.
    final raw = _prefs.getString('$_kPrefix$studentId');
    if (raw != null) {
      try {
        final data = Map<String, dynamic>.from(jsonDecode(raw) as Map)..['rules'] = newRules.toJson();
        _prefs.setString('$_kPrefix$studentId', jsonEncode(data));
      } catch (_) {
        // Broken copy: the next progress report replaces it.
      }
    }
    _pushToWords();
  }

  void _apply(Map<String, dynamic> data, {required bool announce}) {
    final oldLevels = _levels;
    final oldTopics = _topics;
    rules = ClassRules.fromJson(Map<String, dynamic>.from(data['rules'] as Map));
    unlockAll = data['unlock_all'] == true;
    _levels = {
      for (final e in (data['levels'] as List? ?? const []))
        '${(e as Map)['difficulty']}': QuizLevelProgress.fromJson(Map<String, dynamic>.from(e)),
    };
    _topics = {};
    for (final e in (data['topics'] as List? ?? const [])) {
      final t = TopicProgress.fromJson(Map<String, dynamic>.from(e as Map));
      if (t.topicId > 0) _topics[t.topicId] = t;
    }
    if (announce && rules.lockLevels) {
      for (final l in _levels.values) {
        if (l.unlocked && oldLevels[l.difficulty]?.unlocked == false) _newlyUnlocked.add('${_levelName(l.difficulty)} quiz');
      }
      for (final t in _topics.values) {
        if (t.unlocked && oldTopics[t.topicId]?.unlocked == false) _newlyUnlocked.add(t.name);
      }
    }
    _known = true;
  }

  void _pushToWords() {
    _words.openTopicIds = active ? {for (final t in _topics.values) if (t.unlocked) t.topicId} : null;
  }

  static String _levelName(String key) => key.isEmpty ? key : key[0].toUpperCase() + key.substring(1);

  // ---------------------------------------------------------------- questions

  bool levelOpen(String key) => unlockAll || !active || (_levels[key]?.unlocked ?? true);

  /// "Easy" when [key] is locked behind the Easy quiz.
  String? levelNeeds(String key) => levelOpen(key) ? null : (_levels[key]?.needs ?? 'the level before');

  QuizLevelProgress? level(String key) => _levels[key];

  bool topicOpen(int topicId) => unlockAll || !active || (_topics[topicId]?.unlocked ?? true);

  String? topicNeeds(int topicId) => topicOpen(topicId) ? null : (_topics[topicId]?.needs ?? 'the topic before');

  TopicProgress? topic(int topicId) => _topics[topicId];

  /// Names of levels/topics that opened since the last call (for a celebration).
  List<String> takeNewlyUnlocked() {
    final list = List<String>.from(_newlyUnlocked);
    _newlyUnlocked.clear();
    return list;
  }
}
