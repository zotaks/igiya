import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/admin_models.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/services/api_service.dart';
import 'package:igiya_alpha/services/level_lock_service.dart';
import 'package:igiya_alpha/services/session_service.dart';
import 'package:igiya_alpha/services/word_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A progress report like progress.php sends it (locked levels on, pass 70%).
Map<String, dynamic> _report({bool easyPassed = false, bool bodyOpen = false, bool lock = true}) => {
      'summary': {'full_name': 'Ana', 'words_mastered': 4, 'total_words': 8, 'stars': 3, 'days_played': 1},
      'rules': {'lock_levels': lock, 'pass_rate': 70},
      'topics': [
        {'topic_id': 1, 'name': 'Animals', 'total': 4, 'learned': 2, 'seen': bodyOpen ? 4 : 2, 'finished': bodyOpen, 'unlocked': true, 'needs': null},
        {'topic_id': 2, 'name': 'Body', 'total': 4, 'learned': 0, 'seen': 0, 'finished': false, 'unlocked': bodyOpen || !lock, 'needs': bodyOpen || !lock ? null : 'Animals'},
      ],
      'activities': [],
      'quiz_levels': [
        {'difficulty': 'easy', 'tries': 1, 'best_correct': easyPassed ? 4 : 3, 'best_total': 5, 'best_percent': easyPassed ? 80 : 60, 'passed': easyPassed, 'unlocked': true, 'needs': null},
        {'difficulty': 'medium', 'tries': 0, 'best_correct': null, 'best_total': null, 'best_percent': null, 'passed': false, 'unlocked': easyPassed || !lock, 'needs': easyPassed || !lock ? null : 'Easy'},
        {'difficulty': 'hard', 'tries': 0, 'best_correct': null, 'best_total': null, 'best_percent': null, 'passed': false, 'unlocked': !lock, 'needs': lock ? 'Medium' : null},
      ],
      'quests': {
        'daily': {
          'starts': '2026-10-15',
          'ends_in_seconds': 3600,
          'done': false,
          'quests': [
            {'key': 'd_correct', 'metric': 'correct', 'emoji': '✅', 'title': 'Get 10 answers right', 'progress': 10, 'goal': 10, 'done': true},
            {'key': 'd_cards', 'metric': 'cards', 'emoji': '📖', 'title': 'Look at 5 word cards', 'progress': 2, 'goal': 5, 'done': false},
            {'key': 'd_quiz', 'metric': 'quizzes', 'emoji': '📝', 'title': 'Take a quiz', 'progress': 1, 'goal': 1, 'done': true},
          ],
        },
        'weekly': {'starts': '2026-10-12', 'ends_in_seconds': 300000, 'done': false, 'quests': []},
        'daily_sets': 3,
        'weekly_sets': 1,
        'streak': 2,
      },
    };

Word _w(int id, int topic, String p) => Word(id: id, topicId: topic, pangasinan: p, syllables: [p], english: 'e$id');

void main() {
  test('Progress report reads class rules, locks and quests', () {
    final r = ProgressReport.fromJson(_report());
    expect(r.rules.lockLevels, isTrue);
    expect(r.rules.passRate, 70);
    expect(r.level('easy').bestPercent, 60);
    expect(r.level('medium').unlocked, isFalse);
    expect(r.level('medium').needs, 'Easy');
    expect(r.topic(2)?.needs, 'Animals');
    expect(r.topic(1)?.seen, 2);
    final q = r.quests!;
    expect(q.daily.doneCount, 2);
    expect(q.daily.done, isFalse);
    expect(q.daily.quests[1].metric, 'cards');
    expect(q.dailySets, 3);
    expect(q.streak, 2);
  });

  test('An older server (no rules) locks nothing', () {
    final r = ProgressReport.fromJson({'summary': {'full_name': 'Ana'}, 'quiz_levels': [{'difficulty': 'medium', 'tries': 0}]});
    expect(r.rules.lockLevels, isFalse);
    expect(r.level('medium').unlocked, isTrue);
    expect(r.quests, isNull);
  });

  test('Teacher settings parse', () {
    final s = LevelSettings.fromJson({
      'rules': {'lock_levels': false, 'pass_rate': 80, 'updated_by': 'Teacher Ana', 'updated_at': '2026-10-15 08:00:00'},
      'quiz_questions': {'easy': 5, 'medium': 8, 'hard': 10},
      'quests': {
        'daily': [{'emoji': '✅', 'title': 'Get 10 answers right'}],
        'weekly': [{'emoji': '📅', 'title': 'Play on 4 different days'}],
      },
    });
    expect(s.rules.lockLevels, isFalse);
    expect(s.rules.passRate, 80);
    expect(s.rules.updatedBy, 'Teacher Ana');
    expect(s.quizQuestions['medium'], 8);
    expect(s.dailyQuests.single.title, 'Get 10 answers right');
    expect(logActionNames['save_settings'], isNotNull);
  });

  group('LevelLocks', () {
    late LevelLocks locks;
    late WordRepository words;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final session = await SessionService.load();
      words = WordRepository(ApiService(session))
        ..topics = const [Topic(id: 1, name: 'Animals', wordCount: 4), Topic(id: 2, name: 'Body', wordCount: 4), Topic(id: 3, name: 'Home', wordCount: 4)]
        ..words = [
          for (var i = 1; i <= 4; i++) _w(i, 1, 'a$i'),
          for (var i = 5; i <= 8; i++) _w(i, 2, 'b$i'),
          for (var i = 9; i <= 12; i++) _w(i, 3, 'c$i'),
        ];
      locks = await LevelLocks.load(words);
      locks.loadFor(7);
    });

    test('Nothing is locked before the server answers', () {
      expect(locks.active, isFalse);
      expect(locks.levelOpen('hard'), isTrue);
      expect(words.openTopicIds, isNull);
    });

    test('Follows the server and remembers it (offline)', () async {
      locks.update(7, ProgressReport.fromJson(_report()));
      expect(locks.active, isTrue);
      expect(locks.levelOpen('easy'), isTrue);
      expect(locks.levelOpen('medium'), isFalse);
      expect(locks.levelNeeds('medium'), 'Easy');
      expect(locks.topicOpen(2), isFalse);
      expect(locks.topicNeeds(2), 'Animals');
      expect(words.openTopicIds, {1});

      // A new LevelLocks (app restarted, offline) reads the saved copy.
      final again = await LevelLocks.load(words);
      again.loadFor(7);
      expect(again.levelOpen('medium'), isFalse);
      // Another student on the same tablet starts with nothing locked.
      again.loadFor(8);
      expect(again.levelOpen('medium'), isTrue);
    });

    test('Announces what opened', () {
      locks.update(7, ProgressReport.fromJson(_report()));
      expect(locks.takeNewlyUnlocked(), isEmpty);
      locks.update(7, ProgressReport.fromJson(_report(easyPassed: true, bodyOpen: true)));
      expect(locks.takeNewlyUnlocked(), containsAll(['Medium quiz', 'Body']));
      expect(locks.takeNewlyUnlocked(), isEmpty);
    });

    test('Teacher turned the lock off: everything open', () {
      locks.update(7, ProgressReport.fromJson(_report(lock: false)));
      expect(locks.active, isFalse);
      expect(locks.levelOpen('hard'), isTrue);
      expect(words.openTopicIds, isNull);
    });

    test('Games use the open topics, topped up in topic order', () {
      locks.update(7, ProgressReport.fromJson(_report()));
      expect(words.pool(3).map((w) => w.topicId).toSet(), {1});
      final six = words.pool(6);
      expect(six.length, 6);
      expect(six.where((w) => w.topicId == 1).length, 4);
      expect(six.where((w) => w.topicId == 2).length, 2); // Body before Home
      expect(words.sample(4).every((w) => w.topicId == 1), isTrue);
    });
  });
}
