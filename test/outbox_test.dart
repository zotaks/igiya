import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:igiya_alpha/config.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/services/api_service.dart';
import 'package:igiya_alpha/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A JSON reply like the PHP API sends (UTF-8, so emoji work), with the server version.
http.Response _json(Map<String, dynamic> body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode({'server_version': AppConfig.minServerVersion, ...body})), status,
    headers: {'content-type': 'application/json; charset=utf-8'});

const _progress = {
  'ok': true,
  'summary': {'full_name': 'Ana', 'words_mastered': 1, 'total_words': 35, 'stars': 0, 'days_played': 1},
  'rules': {'lock_levels': false, 'pass_rate': 70},
};

/// Ana (id 1) is logged in on this tablet; [handler] plays the server.
Future<(ApiService, SessionService)> _api(MockClientHandler handler) async {
  SharedPreferences.setMockInitialValues({});
  final session = await SessionService.load();
  await session.signIn(const Student(id: 1, name: 'Ana'), 'tok');
  return (ApiService(session, client: MockClient(handler)), session);
}

void main() {
  test('Answers reach the server before progress is read (POST before GET)', () async {
    final log = <String>[];
    final (api, session) = await _api((req) async {
      log.add('${req.method} ${req.url.pathSegments.last}');
      if (req.url.path.endsWith('save_result.php')) {
        await Future<void>.delayed(const Duration(milliseconds: 20)); // a slow save
        return _json({'ok': true, 'quests_completed': []});
      }
      return _json(_progress);
    });
    // Games don't wait for saveResult; the screen reads progress right after.
    unawaited(api.saveResult(wordId: 5, activity: Activity.quiz, isCorrect: true));
    unawaited(api.saveResult(wordId: 6, activity: Activity.quiz, isCorrect: false));
    final r = await api.progress(1);
    expect(r.studentName, 'Ana');
    expect(log, ['POST save_result.php', 'POST save_result.php', 'GET progress.php']);
    expect(session.pendingResults, isEmpty);
  });

  test('Quick answers with no Wi-Fi are kept in order and wait for the server only once', () async {
    final gate = Completer<void>();
    var tries = 0;
    final (api, session) = await _api((req) async {
      tries++;
      await gate.future;
      throw http.ClientException('no Wi-Fi');
    });
    final saves = [for (var i = 1; i <= 5; i++) api.saveResult(wordId: i, activity: Activity.quiz, isCorrect: true)];
    await Future<void>.delayed(const Duration(milliseconds: 10));
    gate.complete();
    await Future.wait(saves);
    expect(tries, inInclusiveRange(1, 2)); // not one wait per answer
    expect(session.pendingResults.map((b) => b['word_id']), [1, 2, 3, 4, 5]);
    expect(session.pendingResults.map((b) => b['client_ref']).toSet(), hasLength(5));
  });

  test('An answer whose reply was lost is sent again with the same client_ref', () async {
    final refs = <String>[];
    var online = false;
    final (api, _) = await _api((req) async {
      refs.add('${(jsonDecode(req.body) as Map)['client_ref']}');
      if (!online) throw http.ClientException('reply lost');
      return _json({'ok': true, 'duplicate': true});
    });
    await api.saveResult(wordId: 5, activity: Activity.buildWord, isCorrect: true);
    expect(api.pendingCount, 1);
    online = true;
    expect(await api.flushAnswers(), 1);
    expect(refs, hasLength(2));
    expect(refs[1], refs[0]);
    expect(api.pendingCount, 0);
  });

  test('A saved answer that finishes all quests is announced', () async {
    final (api, _) = await _api((req) async => _json({'ok': true, 'quests_completed': ['daily']}));
    final heard = <String>[];
    final sub = api.questsCompleted.stream.listen(heard.add);
    await api.saveResult(wordId: 5, activity: Activity.listenFind, isCorrect: true);
    await Future<void>.delayed(Duration.zero);
    expect(heard, ['daily']);
    await sub.cancel();
  });

  test('quests.php: board, quest badges and class rules', () async {
    ClassRules? rules;
    final (api, _) = await _api((req) async => _json({
          'ok': true,
          'quests': {
            'daily': {
              'starts': '2026-10-20',
              'ends_in_seconds': 600,
              'done': true,
              'quests': [
                {'key': 'd_correct', 'metric': 'correct', 'emoji': '✅', 'title': 'Get 10 answers right', 'progress': 10, 'goal': 10, 'done': true},
              ],
            },
            'weekly': {
              'starts': '2026-10-19',
              'ends_in_seconds': 400000,
              'done': false,
              'quests': [
                {'key': 'w_days', 'metric': 'days', 'emoji': '📅', 'title': 'Play on 4 different days', 'progress': 1, 'goal': 4, 'done': false},
              ],
            },
            'daily_sets': 1,
            'weekly_sets': 0,
            'streak': 1,
          },
          'badges': [
            {'key': 'quest_day', 'emoji': '🎯', 'title': 'Quest starter', 'description': 'Finish all your daily quests', 'progress': 1, 'goal': 1, 'earned': true},
          ],
          'rules': {'lock_levels': true, 'pass_rate': 80, 'ai_pass_score': 70, 'device_match': 75, 'voice_version': 4},
        }));
    api.onRules = (id, r) => rules = r;
    final b = await api.quests();
    expect(b.daily.done, isTrue);
    expect(b.daily.doneCount, 1);
    expect(b.weekly.quests.single.metric, 'days');
    expect(b.streak, 1);
    expect(b.dailySets, 1);
    expect(b.badges.single.earned, isTrue);
    expect(rules?.passRate, 80);
    expect(rules?.deviceMatch, 75);
    expect(api.voiceVersion, 4);
  });

  test('An old XAMPP copy (404 page) gives a clear message and keeps the answers', () async {
    final (api, _) = await _api((req) async => http.Response('<html><body>Not Found</body></html>', 404));
    await api.saveResult(wordId: 5, activity: Activity.sayIt, isCorrect: true);
    expect(api.pendingCount, 1);
    await expectLater(api.quests(), throwsA(isA<OldServerException>()));
  });

  test('A server from before quests (no "quests" in the reply) is an old server, not a crash', () async {
    final (api, _) = await _api((req) async => _json({'ok': true}));
    await expectLater(api.quests(), throwsA(isA<OldServerException>()));
  });

  test('A progress report without voice_version keeps the known voice version', () async {
    final (api, _) = await _api((req) async => _json(_progress));
    api.voiceVersion = 3;
    await api.progress(1);
    expect(api.voiceVersion, 3);
  });

  test('An older server copy in XAMPP ("Use POST for this action.", no server_version) says to update it', () async {
    final (api, _) = await _api((req) async => http.Response.bytes(
        utf8.encode(jsonEncode({'ok': false, 'error': 'Use POST for this action.'})), 405,
        headers: {'content-type': 'application/json'}));
    await expectLater(
      api.quests(),
      throwsA(isA<OldServerException>().having((e) => e.message, 'message', contains('older than this app'))),
    );
  });
}
