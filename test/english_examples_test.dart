import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every bundled word has a simple English example sentence', () {
    final words = (jsonDecode(File('assets/data/words.json').readAsStringSync())['words'] as List).cast<Map>();
    final examples = Map<String, dynamic>.from(
        (jsonDecode(File('assets/data/english_examples.json').readAsStringSync()) as Map)['examples'] as Map);
    for (final w in words) {
      final sentence = examples['${w['word_id']}'];
      expect(sentence, isA<String>(), reason: '${w['pangasinan']} (${w['word_id']}) has no example sentence');
      expect((sentence as String).trim(), isNotEmpty);
      // English only: the clue must never give away the Pangasinan answer.
      final pag = '${w['pangasinan']}'.toLowerCase();
      expect(sentence.toLowerCase().split(RegExp(r'[^a-z]+')).contains(pag), isFalse,
          reason: 'the clue for $pag names the Pangasinan word');
    }
  });
}
