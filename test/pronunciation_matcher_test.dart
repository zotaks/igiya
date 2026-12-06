import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/services/pronunciation_matcher.dart';

void main() {
  group('PronunciationMatcher (Say It!)', () {
    test('exact and case-insensitive matches', () {
      expect(PronunciationMatcher.matches(['aso'], 'aso'), isTrue);
      expect(PronunciationMatcher.matches(['Abong'], 'abong'), isTrue);
    });

    test('ignores accents and punctuation', () {
      expect(PronunciationMatcher.normalize('Andëkët!'), 'andeket');
      expect(PronunciationMatcher.matches(['andeket'], 'andëkët'), isTrue);
    });

    test('accepts the word inside a longer phrase', () {
      expect(PronunciationMatcher.matches(['ang bato'], 'bato'), isTrue);
    });

    test('accepts close spellings (70% similar)', () {
      expect(PronunciationMatcher.similarity('bitewin', 'bitewen'), greaterThanOrEqualTo(0.7));
      expect(PronunciationMatcher.matches(['ngipin'], 'ngipen'), isTrue);
    });

    test('rejects different words', () {
      expect(PronunciationMatcher.matches(['aso'], 'dayat'), isFalse);
      expect(PronunciationMatcher.matches([''], 'aso'), isFalse);
    });

    test('checks every alternative from the recognizer', () {
      expect(PronunciationMatcher.matches(['ah so', 'aso'], 'aso'), isTrue);
    });

    test('a longer word that only contains the target is NOT a perfect match', () {
      expect(PronunciationMatcher.similarity('kasoy', 'aso'), lessThan(0.7));
      expect(PronunciationMatcher.similarity('baso', 'aso'), lessThan(1.0));
    });

    test('o/u and c/k spellings sound the same', () {
      expect(PronunciationMatcher.similarity('bunga', 'bonga'), 1.0);
      expect(PronunciationMatcher.similarity('kalabaw', 'carabaw'), greaterThanOrEqualTo(0.7));
    });

    test('a word split in two by the recognizer is joined', () {
      expect(PronunciationMatcher.similarity('ngi pen', 'ngipen'), 1.0);
    });
  });
}
