import 'dart:math' as math;

/// Decides whether what the TABLET's speech recognizer heard matches the target word
/// (Say It! when Giya AI / Meta MMS is not running).
///
/// The tablet has no Pangasinan model, so it listens with Filipino and may spell a
/// Pangasinan word differently. We compare:
///   * each heard word, and each pair of neighbouring heard words joined ("a so" → "aso"),
///   * by spelling (accents removed, ë → e) AND by sound (o/u, c/k, f/p … are the same
///     sound in Pangasinan spelling, double letters count once),
/// and take the best edit-distance similarity. The word is accepted at [threshold]
/// (teachers change it in Teacher Dashboard → Voice check, "Tablet recognizer match").
///
/// Earlier versions accepted ANY heard text that merely contained the word, so
/// "kasoy" or "baso" counted as a perfect "aso". Now a longer word only counts
/// as far as its letters really match.
class PronunciationMatcher {
  PronunciationMatcher._();

  /// Default: 70 % similar.
  static const threshold = 0.7;

  static const _accents = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ñ': 'n',
  };

  static String _deaccent(String s) {
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      b.write(_accents[ch] ?? ch);
    }
    return b.toString();
  }

  /// Letters only (a-z), accents removed: "Andëkët!" → "andeket".
  static String normalize(String s) => _deaccent(s).replaceAll(RegExp(r'[^a-z]'), '');

  /// The heard text as words of letters: "Ang bato!" → ["ang", "bato"].
  static List<String> _words(String s) =>
      _deaccent(s).replaceAll(RegExp(r'[^a-z]+'), ' ').trim().split(' ').where((w) => w.isNotEmpty).toList();

  /// How a Pangasinan word sounds (same rule as sound_key() in backend/ai_service/scoring.py).
  static String soundKey(String s) {
    var k = normalize(s);
    k = k.replaceAllMapped(RegExp(r'c(?=[eiy])'), (_) => 's');
    for (final pair in const [
      ['ch', 'ts'], ['c', 'k'], ['q', 'k'], ['f', 'p'], ['v', 'b'], ['z', 's'], ['j', 'dy'], ['x', 'ks'], ['u', 'o'],
    ]) {
      k = k.replaceAll(pair[0], pair[1]);
    }
    k = k.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
    if (k.length > 1 && k.startsWith('h') && 'aeio'.contains(k[1])) k = k.substring(1);
    return k;
  }

  static double _ratio(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 1;
    var prev = List<int>.generate(b.length + 1, (j) => j);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = math.min(math.min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost);
      }
      prev = cur;
    }
    return 1 - prev[b.length] / math.max(a.length, b.length);
  }

  /// 0-1: how close [heard] is to [target].
  static double similarity(String heard, String target) {
    final t = normalize(target);
    final words = _words(heard);
    if (t.isEmpty || words.isEmpty) return 0;
    final candidates = <String>{
      words.join(),
      ...words,
      for (var i = 0; i + 1 < words.length; i++) words[i] + words[i + 1],
    };
    final tk = soundKey(t);
    var best = 0.0;
    for (final c in candidates) {
      best = math.max(best, math.max(_ratio(c, t), _ratio(soundKey(c), tk)));
      if (best == 1) break;
    }
    return best;
  }

  /// The best similarity (0-1) of the recognizer's guesses to [target].
  static double best(Iterable<String> heardAlternatives, String target) =>
      heardAlternatives.fold(0.0, (b, h) => math.max(b, similarity(h, target)));

  /// The best similarity as a whole percent (0-100): the score saved in Voice check tests.
  static int percent(Iterable<String> heardAlternatives, String target) => (best(heardAlternatives, target) * 100).round();

  /// Say It! with the tablet's recognizer: right when [percent] reaches the class
  /// "match needed" (Voice check), so Say It! and the Voice check tests always agree.
  static bool matchesPercent(Iterable<String> heardAlternatives, String target, int minimumPercent) =>
      percent(heardAlternatives, target) >= minimumPercent;

  /// True when any of the recognizer's guesses is close enough to [target].
  static bool matches(Iterable<String> heardAlternatives, String target, {double? minimum}) =>
      best(heardAlternatives, target) >= (minimum ?? threshold);
}
