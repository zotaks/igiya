import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every animal sound is a real file with credits, for a word in the list', () {
    final map = jsonDecode(File('assets/audio/animals/animals.json').readAsStringSync()) as Map;
    final credits = jsonDecode(File('assets/audio/animals/CREDITS.json').readAsStringSync()) as Map;
    final words = (jsonDecode(File('assets/data/words.json').readAsStringSync())['words'] as List)
        .map((w) => '${(w as Map)['pangasinan']}'.toLowerCase())
        .toSet();
    final sounds = Map<String, String>.from(map['sounds'] as Map);
    expect(sounds, isNotEmpty);
    sounds.forEach((word, file) {
      expect(words, contains(word), reason: '$word is not in the word list');
      expect(File('assets/audio/animals/$file').existsSync(), isTrue, reason: '$file is missing');
      expect(credits[file], isNotNull, reason: '$file has no credit (author, license, source)');
    });
  });
}
