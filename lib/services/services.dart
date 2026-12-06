import '../theme/app_theme.dart';
import 'ai_service.dart';
import 'api_service.dart';
import 'audio_service.dart';
import 'game_service.dart';
import 'heartbeat_service.dart';
import 'level_lock_service.dart';
import 'recorder_service.dart';
import 'session_service.dart';
import 'settings_service.dart';
import 'speech_service.dart';
import 'word_repository.dart';
import '../widgets/word_widgets.dart' show PictureArt;

/// One shared instance of each service for the whole app.
class Services {
  Services._();

  static late SessionService session;
  static late AppSettings settings;
  static late ApiService api;
  static late WordRepository words;
  static late LevelLocks locks;
  static late AudioService audio;
  static late SpeechService speech;
  static late HeartbeatService heartbeat;
  static late AiService ai;
  static late GameService game;
  static final RecorderService recorder = RecorderService();

  static Future<void> init() async {
    session = await SessionService.load();
    settings = await AppSettings.load();
    api = ApiService(session);
    words = WordRepository(api);
    await words.loadActivityWords();
    // Locked levels: every progress report from the server updates them.
    locks = await LevelLocks.load(words);
    game = await GameService.load()
      ..learner = () => session.student?.id;
    // Every progress report also brings the Word Map stars, XP, coins and streak (game).
    api.onProgress = (id, report) {
      locks.update(id, report);
      game.mergeServer(report.game);
    };
    api.onAnswer = game.onAnswer;
    api.onRules = locks.updateRules;
    final student = session.student;
    if (student != null) {
      locks.loadFor(student.id);
      api.voiceVersion = locks.rules.voiceVersion; // last known Giya voice version, until the server answers
    }
    audio = AudioService(session, settings, api);
    await audio.loadRecordings(); // the native speaker's recordings built into the app
    AppLook.tapSound = audio.click;
    speech = SpeechService();
    heartbeat = HeartbeatService(session, api);
    ai = AiService(api);
    await PictureArt.load(); // the drawn pictures of the words
  }
}
