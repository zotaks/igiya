import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/services/audio_service.dart';
import 'package:igiya_alpha/services/recorder_service.dart';

void main() {
  test('Meta MMS voice file names match ai.php and pregenerate_audio.py', () {
    expect(AudioService.mmsSlug('andëkët'), 'andeket');
    expect(AudioService.mmsSlug('Maabig ya agew'), 'maabig_ya_agew');
    expect(AudioService.mmsSlug(' Bato '), 'bato');
  });

  test('WAV header for the Say It! recording', () {
    final pcm = Uint8List(32000); // 1 second of 16 kHz 16-bit mono
    final wav = wavFromPcm16(pcm, 16000);
    expect(wav.length, 44 + 32000);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    final h = ByteData.sublistView(wav);
    expect(h.getUint32(24, Endian.little), 16000);
    expect(h.getUint16(34, Endian.little), 16);
    expect(h.getUint32(40, Endian.little), 32000);
  });

  test('Pronunciation score → stars', () {
    expect(PronunciationResult.fromJson({'heard': 'bato', 'score': 95, 'passed': true}).stars, 3);
    expect(PronunciationResult.fromJson({'heard': 'bata', 'score': 75, 'passed': true}).stars, 2);
    expect(PronunciationResult.fromJson({'heard': 'ba', 'score': 50, 'passed': false}).stars, 1);
    expect(PronunciationResult.fromJson({'heard': '', 'score': 0, 'passed': false}).stars, 1); // trying earns a star
    // Children see a kind message, never the number.
    expect(PronunciationResult.fromJson({'heard': 'bato', 'score': 95, 'passed': true}).cheer, 'Maong! Perfect!');
    expect(PronunciationResult.fromJson({'heard': 'ba', 'score': 30, 'passed': false}).cheer, 'Almost there!');
  });

  test('Progress report reads badges, Smart Review and pronunciation', () {
    final r = ProgressReport.fromJson({
      'summary': {'full_name': 'Maria', 'words_mastered': 1, 'total_words': 35, 'stars': 0, 'days_played': 1,
                  'pronunciation_avg': 82, 'pronunciation_tries': 3},
      'topics': [],
      'activities': [],
      'quiz_levels': [],
      'badges': [
        {'key': 'first_word', 'emoji': '🌱', 'title': 'First word', 'description': 'Learn your first word', 'progress': 1, 'goal': 1, 'earned': true},
        {'key': 'ten_words', 'emoji': '📚', 'title': 'Word collector', 'description': 'Learn 10 words', 'progress': 1, 'goal': 10, 'earned': false},
      ],
      'review': [
        {'word_id': 1, 'pangasinan': 'aso', 'reason': 'Missed last time'},
        {'word_id': 4, 'pangasinan': 'oleg', 'reason': 'New word'},
      ],
    });
    expect(r.badgesEarned, 1);
    expect(r.review.first.isNew, isFalse);
    expect(r.review.last.isNew, isTrue);
    expect(r.pronunciationAvg, 82);
  });

  test('AI status', () {
    final s = AiStatus.fromJson({'running': true, 'tts': 'ready', 'asr': 'loading', 'saved_voices': 12});
    expect(s.voiceReady, isTrue);
    expect(s.canScore, isFalse);
    expect(AiStatus.off.canScore, isFalse);
  });
}
