import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/models.dart';

void main() {
  test('Word.fromJson splits syllables and keeps picture data', () {
    final w = Word.fromJson({
      'word_id': 18,
      'topic_id': '4',
      'pangasinan': 'bato',
      'syllables': 'ba-to',
      'english': 'stone',
      'picture': '🪨',
      'color_hex': null,
    });
    expect(w.id, 18);
    expect(w.topicId, 4);
    expect(w.syllables, ['ba', 'to']);
    expect(w.isNumber, isFalse);
  });

  test('numbers are recognised from their numeral picture', () {
    final w = Word.fromJson({'word_id': 30, 'topic_id': 6, 'pangasinan': 'anem', 'syllables': 'a-nem', 'english': 'six', 'picture': '6'});
    expect(w.isNumber, isTrue);
  });

  test('bundled offline word list matches the database seed', () {
    final data = jsonDecode(File('assets/data/words.json').readAsStringSync()) as Map<String, dynamic>;
    final words = (data['words'] as List).map((e) => Word.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    final topics = (data['topics'] as List).map((e) => Topic.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    expect(words.length, greaterThanOrEqualTo(1000)); // 35 starter words + open dictionary words
    expect(topics.length, greaterThanOrEqualTo(7));
    expect(words.where((w) => w.hasPicture).length, greaterThanOrEqualTo(35)); // picture games need pictures
    for (final t in topics) {
      expect(words.where((w) => w.topicId == t.id).length, t.wordCount, reason: t.name);
    }
    for (final w in words) {
      expect(w.syllables.join(), w.pangasinan, reason: 'syllables of ${w.pangasinan}');
    }
  });

  test('ProgressReport.fromJson reads the progress.php response', () {
    final r = ProgressReport.fromJson({
      'ok': true,
      'summary': {'full_name': 'Juan', 'words_mastered': 10, 'total_words': 35, 'stars': 7, 'days_played': 1},
      'topics': [
        {'name': 'Colors', 'learned': 4, 'total': 6}
      ],
      'activities': [
        {'activity': 'listen_find', 'tries': 1, 'correct': 1}
      ],
      'quiz_levels': [
        {'difficulty': 'easy', 'tries': 1, 'best_correct': 4, 'best_total': 5},
        {'difficulty': 'hard', 'tries': 0, 'best_correct': null, 'best_total': null}
      ],
    });
    expect(r.wordsLearned, 10);
    expect(r.activity('listen_find').correct, 1);
    expect(r.activity('say_it').correct, 0);
    expect(r.level('easy').bestCorrect, 4);
    expect(r.level('hard').tries, 0);
  });

  test('A phrase: syllables split at hyphens and spaces, words kept apart', () {
    final w = Word.fromJson({
      'word_id': 11061, 'topic_id': 211, 'pangasinan': 'maabig ya agew', 'syllables': 'ma-a-big ya a-gew',
      'english': 'good day', 'example_pag': ' ', 'stress': 3,
    });
    expect(w.syllables, ['ma', 'a', 'big', 'ya', 'a', 'gew']);
    expect(w.wordBreaks, {3, 4});
    expect(w.pronunciationHint, 'ma·a·BIG ya a·gew');
    expect(w.examplePag, isNull);
  });
}
