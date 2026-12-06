import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// The game side of iGiya kept on this device: hearts, Word Map stars, coins and XP shown at once
/// (before the server has counted them), and the owl guide's settings.
///
/// The server stays the real record (progress.php → game): every progress report replaces the local
/// numbers ([mergeServer]); answers saved offline are sent first by the outbox, so nothing is lost.
class GameService extends ChangeNotifier {
  GameService(this._prefs);

  static Future<GameService> load() async => GameService(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  static const _kHearts = 'igiya_hearts';
  static const _kHeartsAt = 'igiya_hearts_at';
  static const _kMap = 'igiya_map_stars';
  static const _kCoins = 'igiya_coins';
  static const _kXp = 'igiya_xp';
  static const _kStreak = 'igiya_streak';
  static const _kOwned = 'igiya_owned';
  static const _kGuide = 'igiya_guide_on';
  static const _kSeen = 'igiya_guide_seen';
  static const _kFirstToday = 'igiya_streak_day';
  static const _kBest = 'igiya_best_streak';

  // ---------------------------------------------------------------- hearts (lives)

  /// Hearts at the start of a level: a wrong answer costs one; at none the level stops.
  static const maxHearts = 5;

  /// One heart comes back every 10 minutes; a right answer in any Activities game gives one back too.
  static const heartRefill = Duration(minutes: 10);

  int get hearts {
    final saved = _prefs.getInt(_kHearts) ?? maxHearts;
    if (saved >= maxHearts) return maxHearts;
    final at = DateTime.fromMillisecondsSinceEpoch(_prefs.getInt(_kHeartsAt) ?? 0);
    final back = DateTime.now().difference(at).inMinutes ~/ heartRefill.inMinutes;
    return (saved + back).clamp(0, maxHearts);
  }

  /// Time until the next heart comes back (null when hearts are full).
  Duration? get nextHeartIn {
    if (hearts >= maxHearts) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(_prefs.getInt(_kHeartsAt) ?? 0);
    final passed = DateTime.now().difference(at);
    final left = heartRefill - Duration(milliseconds: passed.inMilliseconds % heartRefill.inMilliseconds);
    return left;
  }

  Future<void> _setHearts(int value) async {
    final now = hearts;
    // Keep the refill clock running from the last full refill step.
    final at = DateTime.fromMillisecondsSinceEpoch(_prefs.getInt(_kHeartsAt) ?? 0);
    final steps = DateTime.now().difference(at).inMinutes ~/ heartRefill.inMinutes;
    final start = (now >= maxHearts || steps > 100000) ? DateTime.now() : at.add(heartRefill * steps);
    // Both start together, so [hearts] reads the new pair at once (the cache changes before the disk).
    await Future.wait([
      _prefs.setInt(_kHeartsAt, start.millisecondsSinceEpoch),
      _prefs.setInt(_kHearts, value.clamp(0, maxHearts)),
    ]);
    notifyListeners();
  }

  Future<void> loseHeart() => _setHearts(hearts - 1);

  Future<void> gainHeart() async {
    if (hearts < maxHearts) await _setHearts(hearts + 1);
  }

  // ---------------------------------------------------------------- Word Map, coins, XP

  Map<int, int> get mapStars {
    final out = <int, int>{};
    for (final e in (_prefs.getStringList(_kMap) ?? const [])) {
      final p = e.split(':');
      if (p.length == 2) out[int.tryParse(p[0]) ?? 0] = int.tryParse(p[1]) ?? 0;
    }
    out.remove(0);
    return out;
  }

  Future<void> _saveMap(Map<int, int> m) =>
      _prefs.setStringList(_kMap, [for (final e in m.entries) '${e.key}:${e.value}']);

  int get coins => _prefs.getInt(_kCoins) ?? 0;
  int get xp => _prefs.getInt(_kXp) ?? 0;
  int get streak => _prefs.getInt(_kStreak) ?? 0;
  int get bestStreak => (_prefs.getInt(_kBest) ?? 0) > streak ? _prefs.getInt(_kBest)! : streak;
  List<String> get owned => _prefs.getStringList(_kOwned) ?? const [];

  /// A level was finished: its stars count at once on this device (the server counts them too).
  Future<void> recordLevel(int level, int stars, {required int xp, required int coins}) async {
    final m = mapStars;
    m[level] = stars > (m[level] ?? 0) ? stars : (m[level] ?? 0);
    await _saveMap(m);
    await _prefs.setInt(_kCoins, this.coins + coins);
    await _prefs.setInt(_kXp, this.xp + xp);
    notifyListeners();
  }

  Future<void> addXp(int amount) async {
    await _prefs.setInt(_kXp, xp + amount);
    notifyListeners();
  }

  Future<void> setOwned(List<String> items, int coinsLeft) async {
    await _prefs.setStringList(_kOwned, items);
    await _prefs.setInt(_kCoins, coinsLeft);
    notifyListeners();
  }

  /// The server's numbers win (they include every device's answers and the outbox).
  Future<void> mergeServer(GameSummary? g) async {
    if (g == null) return;
    final m = mapStars;
    g.mapStars.forEach((level, stars) {
      if (stars > (m[level] ?? 0)) m[level] = stars;
    });
    await _saveMap(m);
    await _prefs.setInt(_kCoins, g.coins);
    await _prefs.setInt(_kXp, g.xp);
    await _prefs.setInt(_kStreak, g.streak);
    await _prefs.setInt(_kBest, g.bestStreak);
    if (g.playedToday) await _prefs.setString(_kFirstToday, _today);
    await _prefs.setStringList(_kOwned, g.owned);
    notifyListeners();
  }

  static String get _today {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  /// Answered at least once today (this device or, from the server, any device).
  bool get playedToday => _prefs.getString(_kFirstToday) == _today;

  /// Goes to the new streak length when the learner's first answer of the day keeps the streak going
  /// (main.dart shows the 🔥 celebration).
  final ValueNotifier<int> streakGrew = ValueNotifier(0);

  int _rightInPractice = 0;

  /// Every answer, as it happens (the owl buddy reacts: "Almost! Try once more." / "Maong!").
  final ValueNotifier<({int n, bool correct})?> answered = ValueNotifier(null);
  int _answers = 0;

  /// Every saved answer (ApiService.onAnswer): XP shows at once, a right answer outside the Word Map
  /// gives a heart back every 2 answers, and the first answer of the day lights the streak.
  void onAnswer(String activity, bool correct) {
    if (activity == 'learn_words' || activity == 'map_done') return;
    answered.value = (n: ++_answers, correct: correct);
    if (correct) {
      _prefs.setInt(_kXp, xp + 10);
      if (activity != 'map' && ++_rightInPractice % 2 == 0) gainHeart();
    }
    if (!playedToday) {
      _prefs.setString(_kFirstToday, _today);
      final days = streak + 1;
      _prefs.setInt(_kStreak, days);
      streakGrew.value = days;
    }
    notifyListeners();
  }

  /// A new learner on this device: nothing of the previous one stays.
  Future<void> clear() async {
    for (final k in [_kHearts, _kHeartsAt, _kMap, _kCoins, _kXp, _kStreak, _kBest, _kOwned, _kFirstToday]) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- owl guide

  /// Giya's tips and cheers (Settings → Me; or "No more tips" on a tip). Giya herself always stays, to help.
  bool get guideOn => _prefs.getBool(_kGuide) ?? true;

  /// Where the learner put Giya: the right side (else the left), and how high above the bottom (0 … 1).
  bool get owlRight => _prefs.getBool('igiya_owl_right') ?? false;
  double get owlLift => (_prefs.getDouble('igiya_owl_lift') ?? 0).clamp(0.0, 1.0);

  Future<void> setOwlPlace({required bool right, required double lift}) async {
    await _prefs.setBool('igiya_owl_right', right);
    await _prefs.setDouble('igiya_owl_lift', lift.clamp(0.0, 1.0));
  }

  Future<void> setGuideOn(bool on) async {
    await _prefs.setBool(_kGuide, on);
    if (on) await _prefs.remove(_seenKey); // all tips again
    notifyListeners();
  }

  /// The learner using the app now (set by Services), so every learner on a shared tablet sees the tips once.
  int? Function() learner = () => null;

  String get _seenKey => '${_kSeen}_${learner() ?? 0}';

  bool seen(String tip) => (_prefs.getStringList(_seenKey) ?? const []).contains(tip);

  Future<void> markSeen(String tip) async {
    final list = [...(_prefs.getStringList(_seenKey) ?? const <String>[])];
    if (!list.contains(tip)) list.add(tip);
    await _prefs.setStringList(_seenKey, list);
  }
}

/// "How much Pangasinan do you know?" (asked on the first open; changed in Settings).
/// The app adjusts to it: how many choices a question has and which hints appear.
class ExperienceLevel {
  const ExperienceLevel(this.key, this.emoji, this.title, this.subtitle, {required this.choices, required this.hints});

  final String key;
  final String emoji;
  final String title;
  final String subtitle;

  /// Answer choices in a Word Map question.
  final int choices;

  /// The English meaning and the syllables are shown before answering.
  final bool hints;

  /// Everyone begins at level 1; experience changes hints and choices, not unlocked progress.
  int get mapStart => 1;

  static const all = [
    ExperienceLevel('new', '🌱', 'I’m new to Pangasinan', 'Start from the very first words', choices: 3, hints: true),
    ExperienceLevel('some', '🌿', 'I know some words', 'Try questions with more choices', choices: 4, hints: true),
    ExperienceLevel('fluent', '🌳', 'I speak it at home', 'Try questions with fewer hints', choices: 4, hints: false),
  ];

  static ExperienceLevel of(String? key) => all.firstWhere((e) => e.key == key, orElse: () => all.first);
}
