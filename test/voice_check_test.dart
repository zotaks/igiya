import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/admin_models.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/services/mic_check.dart';
import 'package:igiya_alpha/services/pronunciation_matcher.dart';
import 'package:igiya_alpha/services/recorder_service.dart';

/// 16 kHz WAV: [quietSeconds] of soft noise, then [loudSeconds] of a tone at [amplitude] (0-1).
Uint8List _wav({double quietSeconds = 2, double loudSeconds = 2, double noise = 0.001, double amplitude = 0.2}) {
  const sr = 16000;
  final rnd = math.Random(1);
  final n = ((quietSeconds + loudSeconds) * sr).round();
  final pcm = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    var v = (rnd.nextDouble() * 2 - 1) * noise;
    if (i >= quietSeconds * sr) v += amplitude * math.sin(2 * math.pi * 220 * i / sr);
    pcm.setInt16(i * 2, (v.clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return wavFromPcm16(pcm.buffer.asUint8List(), sr);
}

void main() {
  group('Microphone check', () {
    test('quiet room and clear voice is good', () {
      final m = MicCheck.analyze(_wav())!;
      expect(m.noiseDb, lessThan(-50));
      expect(m.speechDb, greaterThan(-20));
      expect(m.gapDb, greaterThan(30));
      expect(m.verdict, 'good');
      expect(m.seconds, closeTo(4, 0.01));
    });

    test('noisy room', () => expect(MicCheck.analyze(_wav(noise: 0.08, amplitude: 0.1))!.verdict, 'noisy'));

    test('too quiet', () => expect(MicCheck.analyze(_wav(amplitude: 0.01, noise: 0.0002))!.verdict, 'quiet'));

    test('too loud (clipped)', () => expect(MicCheck.analyze(_wav(amplitude: 1.5))!.verdict, 'loud'));

    test('silence', () => expect(MicCheck.analyze(_wav(amplitude: 0, noise: 0.0001))!.verdict, 'silent'));

    test('not a WAV', () => expect(MicCheck.analyze(Uint8List(40000)), isNull));
  });

  group('Tablet recognizer match (Voice check)', () {
    test('best guess and class minimum', () {
      expect(PronunciationMatcher.best(['bata', 'bato'], 'bato'), 1.0);
      expect(PronunciationMatcher.best(['bata'], 'bato'), closeTo(0.75, 0.001));
      expect(PronunciationMatcher.matches(['bata'], 'bato'), isTrue); // default 70 %
      expect(PronunciationMatcher.matches(['bata'], 'bato', minimum: 0.8), isFalse);
      expect(PronunciationMatcher.best(const [], 'bato'), 0.0);
    });

    test('Say It! uses the same whole-percent score as the saved tests', () {
      expect(PronunciationMatcher.percent(['bata'], 'bato'), 75);
      expect(PronunciationMatcher.matchesPercent(['bata'], 'bato', 75), isTrue);
      expect(PronunciationMatcher.matchesPercent(['bata'], 'bato', 80), isFalse);
      // 'ase' for 'aso' is 66.7 % similar: saved as 67, so a match needed of 67 accepts it.
      expect(PronunciationMatcher.percent(['ase'], 'aso'), 67);
      expect(PronunciationMatcher.matchesPercent(['ase'], 'aso', 67), isTrue);
      expect(PronunciationMatcher.percent(const [], 'aso'), 0);
    });
  });

  test('Class rules carry the voice settings', () {
    final r = ClassRules.fromJson({'lock_levels': true, 'pass_rate': 70, 'ai_pass_score': 65, 'device_match': 80, 'voice_version': 3});
    expect(r.aiPassScore, 65);
    expect(r.deviceMatch, 80);
    expect(r.voiceVersion, 3);
    final again = ClassRules.fromJson(r.toJson());
    expect(again.deviceMatch, 80);
    expect(const ClassRules().deviceMatch, 70);
  });

  test('Stars follow the class pass score', () {
    expect(PronunciationResult.fromJson({'score': 62, 'passed': true, 'pass_score': 60}).stars, 2);
    expect(PronunciationResult.fromJson({'score': 75, 'passed': false, 'pass_score': 80}).stars, 1);
    expect(PronunciationResult.fromJson({'score': 95, 'passed': true}).stars, 3);
  });

  test('Voice check data parses', () {
    final d = VoiceCheckData.fromJson({
      'voice': {'ai_pass_score': 70, 'device_match': 75, 'voice_speed': 0.9, 'slow_speed': '0.7', 'voice_version': 2},
      'stats': {
        'ai': {
          'engine': 'ai',
          'tests': 12,
          'said_right': 8,
          'said_wrong': 4,
          'current': {'pass_score': 70, 'accuracy': 83, 'false_accepts': 1, 'false_rejects': 1},
          'suggested': {'pass_score': 65, 'accuracy': 92, 'false_accepts': 1, 'false_rejects': 0},
          'curve': [
            {'pass_score': 40, 'accuracy': 67, 'false_accepts': 4, 'false_rejects': 0},
          ],
        },
        'device': {'engine': 'device', 'tests': 0, 'said_right': 0, 'said_wrong': 0, 'current': {'pass_score': 75, 'accuracy': null}, 'suggested': null},
      },
      'recent': [
        {'engine': 'ai', 'pangasinan': 'bato', 'heard': 'bato', 'score': 100, 'said_right': 1, 'speaker': 'child', 'created_at': '2026-10-20 09:00:00'},
      ],
      'words': [
        {'word_id': 5, 'pangasinan': 'bato', 'english': 'stone'},
      ],
    });
    expect(d.settings.voiceSpeed, 0.9);
    expect(d.settings.slowSpeed, 0.7);
    expect(d.ai.suggested?.passScore, 65);
    expect(d.ai.current.accuracy, 83);
    expect(d.device.suggested, isNull);
    expect(d.device.current.accuracy, isNull);
    expect(d.recent.single.saidRight, isTrue);
    expect(d.words.single.id, 5);
    expect(CalibrationResult.fromJson({'heard': 'bato', 'score': 90, 'passed': true, 'pass_score': 70, 'level_db': -18.5}).levelDb, -18.5);
  });
}
