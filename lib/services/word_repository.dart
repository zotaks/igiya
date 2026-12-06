import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

import '../models/models.dart';
import 'api_service.dart';

/// Loads topics and words from the server, or from the copy bundled in
/// assets/data/words.json when the server can't be reached.
class WordRepository {
  WordRepository(this._api);

  final ApiService _api;
  final _random = Random();
  Map<String, String> _activityWords = const {};

  Future<void> loadActivityWords() async {
    final raw = await rootBundle.loadString('assets/data/activity_words.json');
    _activityWords = Map<String, String>.from(jsonDecode(raw) as Map);
    await _loadEnglishExamples();
  }

  /// word_id → a simple English example sentence (assets/data/english_examples.json, one for every
  /// bundled word). Used when a word has no Pangasinan example: Learn Words, and as the clue in
  /// Yes or No and Smart Review.
  Map<int, String> _englishExamples = const {};

  Future<void> _loadEnglishExamples() async {
    try {
      final data = jsonDecode(await rootBundle.loadString('assets/data/english_examples.json')) as Map;
      _englishExamples = {
        for (final e in Map<String, dynamic>.from(data['examples'] as Map).entries)
          if (int.tryParse(e.key) != null) int.parse(e.key): '${e.value}',
      };
    } catch (_) {
      _englishExamples = const {};
    }
  }

  String? englishExampleFor(Word word) => _englishExamples[word.id];

  String? activityFor(Word word) => _activityWords[word.pangasinan.trim().toLowerCase()];

  Object? _lessonSource;
  final _lessonCards = <int, List<Word>>{};
  final _lessonGroups = <String, List<Topic>>{};

  void _buildLearnLessons() {
    if (identical(_lessonSource, words)) return;
    _lessonSource = words;
    _lessonCards.clear();
    _lessonGroups.clear();
    final cards = <int, List<Word>>{};
    for (final word in words) {
      if (activityFor(word) == null) (cards[word.topicId] ??= []).add(word);
    }
    final groups = <String, List<Topic>>{};
    final ordered = [...topics]..sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    if (ordered.any((topic) => topic.learnWordIds != null)) {
      final byId = {for (final word in words) word.id: word};
      for (final topic in ordered) {
        final selected = [
          for (final id in topic.learnWordIds ?? const <int>[])
            if (byId.containsKey(id)) byId[id]!,
        ];
        if (selected.isEmpty) continue;
        _lessonCards[topic.id] = selected;
        final group = _lessonGroups[topic.category] ??= [];
        group.add(Topic(id: topic.id, name: topic.name, category: topic.category,
            wordCount: selected.length, lesson: topic.lesson, sortOrder: topic.sortOrder));
      }
      return;
    }
    for (final topic in ordered) {
      (groups[topic.category] ??= []).add(topic);
    }
    for (final group in groups.values) {
      final pool = [for (final topic in group) ...?cards[topic.id]];
      if (pool.isEmpty) continue;
      // Match the server order even if the source JSON lists words differently.
      final order = {for (var i = 0; i < group.length; i++) group[i].id: i};
      pool.sort((a, b) {
        final topicOrder = order[a.topicId]!.compareTo(order[b.topicId]!);
        return topicOrder == 0 ? a.id.compareTo(b.id) : topicOrder;
      });
      final sizes = <int>[];
      var remaining = pool.length;
      for (var i = 0; i < group.length; i++) {
        final firstSize = group.first.category == 'Animals' ? 3 : 2;
        final size = min(10, i + firstSize);
        if (remaining < size) break;
        sizes.add(size);
        remaining -= size;
      }
      if (sizes.isEmpty) {
        sizes.add(remaining);
      } else {
        sizes[sizes.length - 1] += remaining;
      }
      var offset = 0;
      final lessons = <Topic>[];
      for (var i = 0; i < sizes.length; i++) {
        final original = group[i];
        final size = sizes[i];
        _lessonCards[original.id] = pool.sublist(offset, offset + size);
        lessons.add(Topic(id: original.id, name: original.name, category: original.category,
            wordCount: size, lesson: i + 1, sortOrder: original.sortOrder));
        offset += size;
      }
      _lessonGroups[group.first.category] = lessons;
    }
  }

  List<Word> learnWordsInTopic(int topicId) {
    _buildLearnLessons();
    return _lessonCards[topicId] ?? const [];
  }

  List<Word> activityPool(String activity, int need, {bool Function(Word)? where}) =>
      pool(need, where: (word) => activityFor(word) == activity && (where == null || where(word)));

  List<Topic> topics = [];
  List<Word> words = [];
  bool usingOfflineCopy = false;

  /// Topics the student may practise (locked levels on), or null for all topics.
  /// Set by LevelLocks.
  Set<int>? openTopicIds;

  bool get isLoaded => words.isNotEmpty;

  Future<void> load({bool force = false}) async {
    if (isLoaded && !force) return;
    try {
      final results = await Future.wait([_api.topics(), _api.words()]);
      topics = results[0] as List<Topic>;
      words = results[1] as List<Word>;
      usingOfflineCopy = false;
    } on OfflineException {
      if (!isLoaded) await _loadBundled();
    }
  }

  /// Temporarily uses the bundled catalog for practice without a server session.
  Future<void> practiceOffline(Future<void> Function() showPractice) async {
    final previousTopics = topics;
    final previousWords = words;
    final previousOffline = usingOfflineCopy;
    final previousOpenTopics = openTopicIds;
    try {
      await _loadBundled();
      openTopicIds = null;
      await showPractice();
    } finally {
      topics = previousTopics;
      words = previousWords;
      usingOfflineCopy = previousOffline;
      openTopicIds = previousOpenTopics;
    }
  }

  Future<void> _loadBundled() async {
    final raw = await rootBundle.loadString('assets/data/words.json');
    final data = await compute(_decodeWords, raw); // in the background: the screen keeps moving
    topics = (data['topics'] as List).map((e) => Topic.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    words = (data['words'] as List).map((e) => Word.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    usingOfflineCopy = true;
  }

  List<Word> wordsInTopic(int topicId) => words.where((w) => w.topicId == topicId).toList();

  /// One entry per spelling ("lima" is both hand and five — keep only one).
  List<Word> get uniqueWords {
    final seen = <String>{};
    return words.where((w) => seen.add(w.pangasinan)).toList();
  }

  List<T> shuffled<T>(Iterable<T> items) => items.toList()..shuffle(_random);

  /// Words a game may use: the open topics' words (locked levels on). If a game
  /// needs more than [need] words, the next topics (in order) top it up.
  /// [where] keeps only some words (e.g. Build the Word: 2 or 3 syllables).
  List<Word> pool(int need, {bool Function(Word)? where}) {
    final seen = <String>{};
    final all = words.where((word) =>
        (where == null || where(word)) && seen.add(word.pangasinan.trim().toLowerCase())).toList();
    final open = openTopicIds;
    if (open == null) return all;
    final inOpen = all.where((w) => open.contains(w.topicId)).toList();
    if (inOpen.length >= need) return inOpen;
    final order = {for (var i = 0; i < topics.length; i++) topics[i].id: i};
    final rest = all.where((w) => !open.contains(w.topicId)).toList()
      ..sort((a, b) => (order[a.topicId] ?? 999).compareTo(order[b.topicId] ?? 999));
    return [...inOpen, ...rest.take(need - inOpen.length)];
  }

  /// Words that have a picture (for picture games: Listen & Find, the Easy quiz), from the open
  /// lessons first. Many of the 1000+ words (e.g. "to pay") have no picture yet.
  List<Word> picturePool(int need) => pool(need, where: (w) => w.hasPicture);

  /// Lessons grouped by category, in lesson order: {"Animals": [Animals 1, Animals 2, …], …}.
  Map<String, List<Topic>> get topicsByCategory {
    _buildLearnLessons();
    return _lessonGroups;
  }

  List<Word> sample(int n, {List<Word>? from}) => shuffled(from ?? pool(n)).take(n).toList();

  /// Wrong answers that never share the target's spelling or meaning.
  List<Word> distractors(Word target, int n, {List<Word>? from}) => shuffled((from ?? pool(n + 4)).where(
        (w) => w.id != target.id && w.pangasinan != target.pangasinan && w.english != target.english,
      )).take(n).toList();
}

Map<String, dynamic> _decodeWords(String raw) => Map<String, dynamic>.from(jsonDecode(raw) as Map);
