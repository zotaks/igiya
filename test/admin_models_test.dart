import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/admin_models.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/services/api_service.dart';

void main() {
  test('DashboardOverview.fromJson reads admin.php?action=overview', () {
    final o = DashboardOverview.fromJson({
      'ok': true,
      'admin': {'label': 'Main Admin'},
      'stats': {
        'total_students': 2,
        'online_now': 1,
        'active_today': 2,
        'answers_today': 4,
        'correct_today': 3,
        'quizzes_today': 1,
        'total_words': 35,
        'daily_quests_done': 2,
      },
      'rules': {'lock_levels': false, 'pass_rate': 80},
      'students': [
        {
          'student_id': 2,
          'full_name': 'Juan Cruz',
          'last_seen': '2026-10-08 22:00:27',
          'words_mastered': 1,
          'say_it_correct': 1,
          'online': true,
          'seconds_since_seen': 0,
          'answers_today': 1,
          'stars': 0,
          'total_words': 35,
          'created_at': '2026-10-08 22:00:27',
        },
        {'student_id': 1, 'full_name': 'Maria Santos', 'online': false, 'seconds_since_seen': null, 'stars': 3, 'total_words': 35},
      ],
      'recent': [
        {'result_id': 4, 'student_id': 2, 'full_name': 'Juan Cruz', 'activity': 'say_it', 'pangasinan': 'olo', 'is_correct': 1, 'created_at': '2026-10-08 22:00:27'}
      ],
    });
    expect(o.adminLabel, 'Main Admin');
    expect(o.stats.onlineNow, 1);
    expect(o.students.first.online, isTrue);
    expect(o.students.first.joined, DateTime(2026, 10, 8, 22, 0, 27));
    expect(o.students.last.secondsSinceSeen, isNull);
    expect(o.recent.single.isCorrect, isTrue);
    expect(o.recent.single.studentName, 'Juan Cruz');
    expect(o.stats.dailyQuestsDone, 2);
    expect(o.rules!.lockLevels, isFalse);
    expect(o.rules!.passRate, 80);
  });

  test('every saved activity has a name for the teacher', () {
    for (final key in [Activity.learnWords, Activity.listenFind, Activity.sayIt, Activity.buildWord, Activity.quiz, Activity.review]) {
      expect(activityNames[key], isNotNull, reason: key);
    }
    expect(activityNames[Activity.review], 'Smart Review');
  });

  test('StudentDetail.fromJson reuses the progress report', () {
    final d = StudentDetail.fromJson({
      'summary': {'student_id': 1, 'full_name': 'Maria', 'words_mastered': 3, 'total_words': 35, 'stars': 3, 'days_played': 1, 'online': false, 'quizzes_taken': 1},
      'topics': [],
      'activities': [],
      'quiz_levels': [
        {'difficulty': 'easy', 'tries': 1, 'best_correct': 3, 'best_total': 5}
      ],
      'answers': [
        {'activity': 'quiz', 'pangasinan': 'aso', 'english': 'dog', 'is_correct': 0, 'difficulty': 'easy', 'answer_given': 'manok'}
      ],
    });
    expect(d.id, 1);
    expect(d.report.studentName, 'Maria');
    expect(d.report.level('easy').bestCorrect, 3);
    expect(d.answers.single.answerGiven, 'manok');
    expect(d.answers.single.isCorrect, isFalse);
  });

  test('LoginResult tells students, teachers and admins apart', () {
    const s = LoginResult(student: Student(id: 1, name: 'Maria'), token: 't', isNew: true);
    const t = LoginResult.teacher('Teacher Ana');
    const a = LoginResult.admin(AdminSession(label: 'Teacher Ana', token: 'abc'));
    expect(s.isAdmin, isFalse);
    expect(s.needsPasskey, isFalse);
    expect(s.student.name, 'Maria');
    expect(t.needsPasskey, isTrue);
    expect(t.teacherName, 'Teacher Ana');
    expect(t.isAdmin, isFalse);
    expect(a.isAdmin, isTrue);
    expect(a.admin!.label, 'Teacher Ana');
  });

  test('SecurityReport reads admin.php?action=log', () {
    final r = SecurityReport.fromJson({
      'log': [
        {'admin_label': 'Teacher Ana', 'action': 'change_passkey', 'details': null, 'ip': '127.0.0.1', 'created_at': '2026-10-11 10:00:00'}
      ],
      'open_dashboards': 1,
      'devices_with_wrong_keys': 2,
      'idle_minutes': 30,
    });
    expect(r.devicesWithWrongKeys, 2);
    expect(r.log.single.label, contains('secret key'));
  });

  test('StudentRow reads the tablet link', () {
    final r = StudentRow.fromJson({'student_id': 3, 'full_name': 'Ana', 'online': false, 'tablet_linked': true});
    expect(r.tabletLinked, isTrue);
    expect(r.avatar, isNull);
  });

  test('StudentRow and the student report read the avatar', () {
    final r = StudentRow.fromJson({
      'student_id': 3,
      'full_name': 'Ana',
      'avatar': {'hair': 'curly', 'shirt': 'teal'},
    });
    expect(r.avatar!.hair, 'curly');
    final d = StudentDetail.fromJson({
      'summary': {
        'student_id': 3,
        'full_name': 'Ana',
        'avatar': {'hair': 'bun'},
      },
    });
    expect(d.report.avatar!.hair, 'bun');
  });

  test('WordList reads lessons, stress and "say it like" (admin.php?action=words)', () {
    final l = WordList.fromJson({
      'topics': [
        {'topic_id': 1, 'name': 'Animals', 'category': 'Animals', 'lesson': 1, 'sort_order': 1},
        {'topic_id': 40, 'name': 'Animals 2', 'category': 'Animals', 'lesson': 2, 'sort_order': 40},
      ],
      'words': [
        {
          'word_id': 1,
          'topic_id': 1,
          'topic': 'Animals',
          'category': 'Animals',
          'pangasinan': 'aso',
          'syllables': 'a-so',
          'stress': 2,
          'say_as': null,
          'english': 'dog',
          'source': 'B',
          'times_answered': 4,
        },
        {
          'word_id': 10466,
          'topic_id': 40,
          'topic': 'Animals 2',
          'category': 'Animals',
          'pangasinan': 'bayar',
          'syllables': 'ba-yar',
          'stress': null,
          'say_as': 'baiyar',
          'english': 'to pay',
          'source': 'Benton 1971 via ACD (CC BY 4.0)',
        },
      ],
    });
    expect(l.topics.last.category, 'Animals');
    expect(l.topics.last.lesson, 2);
    expect(l.topics.last.sortOrder, 40);
    final aso = l.words.first;
    expect(aso.stress, 2);
    expect(aso.sayAs, isNull);
    expect(aso.stressed, 'a·SO');
    expect(aso.syllableList, ['a', 'so']);
    expect(aso.needsReview, isFalse);
    final bayar = l.words.last;
    expect(bayar.category, 'Animals');
    expect(bayar.topic, 'Animals 2');
    expect(bayar.stress, isNull);
    expect(bayar.stressed, 'ba·yar');
    expect(bayar.sayAs, 'baiyar');
    expect(bayar.needsReview, isTrue);
  });

  test('an older server (no category, lesson or stress) still works', () {
    final t = AdminTopic.fromJson({'topic_id': 2, 'name': 'Colors'});
    expect(t.category, 'Colors');
    expect(t.lesson, 1);
    final w = AdminWord.fromJson(
        {'word_id': 5, 'topic_id': 2, 'topic': 'Colors', 'pangasinan': 'ambalanga', 'syllables': 'am-ba-la-nga', 'english': 'red'});
    expect(w.category, 'Colors');
    expect(w.stress, isNull);
    expect(w.sayAs, isNull);
    expect(w.needsReview, isFalse);
  });

  test('words from open dictionaries need a check', () {
    expect(sourceNeedsReview('B'), isFalse);
    expect(sourceNeedsReview('W'), isFalse);
    expect(sourceNeedsReview('B, C'), isFalse);
    expect(sourceNeedsReview(null), isFalse);
    expect(sourceNeedsReview('Added by Teacher Ana'), isFalse);
    expect(sourceNeedsReview('G'), isTrue);
    expect(sourceNeedsReview('ABVD (CC BY 4.0)'), isTrue);
    expect(sourceNeedsReview('Benton 1971 via ACD (CC BY 4.0)'), isTrue);
    expect(sourceNeedsReview('Imported by Teacher Ana'), isTrue);
    expect(stressedSyllables('ba-to', 1), 'BA·to');
    expect(stressedSyllables('ba-to', 5), 'ba·to');
  });

  test('WordImportRows reads rows pasted from Excel (tabs, with a header)', () {
    final r = WordImportRows.parse('Pangasinan\tEnglish\tCategory\tSyllables\tStress\tSay as\n'
        'aso\tdog\tAnimals\ta-so\t2\t\n'
        '\n'
        'bato\t\tNature\n'
        'danum\twater\t\t\tx\tdanom\n');
    expect(r.hasHeader, isTrue);
    expect(r.rows.length, 2);
    expect(r.rows.first, {'pangasinan': 'aso', 'english': 'dog', 'category': 'Animals', 'syllables': 'a-so', 'stress': 2});
    expect(r.rows.last, {'pangasinan': 'danum', 'english': 'water', 'say_as': 'danom'});
    expect(r.lines, [2, 5]);
    expect(r.problems.single, startsWith('Line 4:'));
    // The server numbers a request's rows from line 2.
    expect(r.fixLineNumber('Line 3: "danum" can only have letters.', 0), 'Line 5: "danum" can only have letters.');
    expect(r.fixLineNumber('Something else', 0), 'Something else');
  });

  test('WordImportRows reads CSV lines without a header', () {
    final r = WordImportRows.parse('manok,chicken,Animals\r\n"bale","house, home",Home,ba-le,1,,🏠\r\n,,,\r\n');
    expect(r.hasHeader, isFalse);
    expect(r.rows.length, 2);
    expect(r.rows.last['english'], 'house, home');
    expect(r.rows.last['stress'], 1);
    expect(r.rows.last['picture'], '🏠');
    expect(r.problems, isEmpty);
    expect(WordImportRows.parse('   ').rows, isEmpty);
    expect(WordImportRows.split('a;"b;""c""";d', ';'), ['a', 'b;"c"', 'd']);
  });

  test('seenAgo', () {
    expect(seenAgo(5, online: true), 'online now');
    expect(seenAgo(null), 'never');
    expect(seenAgo(30), 'just now');
    expect(seenAgo(600), '10 min ago');
    expect(seenAgo(7200), '2 h ago');
    expect(seenAgo(86400), 'yesterday');
    expect(seenAgo(3 * 86400), '3 days ago');
  });
}
