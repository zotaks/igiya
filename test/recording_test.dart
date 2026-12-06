import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/services/recorder_service.dart';

/// 0.6 s quiet, a 0.8 s "word" (tone), 0.7 s quiet, with a little room noise and DC offset.
Uint8List _recording(int rate) {
  final rnd = math.Random(1);
  final n = (rate * 2.1).round();
  final pcm = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    var v = 0.01 + (rnd.nextDouble() - 0.5) * 0.006;
    if (t >= 0.6 && t < 1.4) v += 0.3 * math.sin(2 * math.pi * 220 * t);
    pcm.setInt16(i * 2, (v * 32767).round(), Endian.little);
  }
  return wavFromPcm16(pcm.buffer.asUint8List(), rate);
}

void main() {
  test('a native-speaker recording is trimmed, measured and evened out', () {
    const rate = RecorderService.recordingRate;
    final r = tidyRecording(_recording(rate));
    expect(r, isNotNull);
    expect(r!.ms, inInclusiveRange(780, 820)); // the word itself: 0.8 s
    final data = ByteData.sublistView(r.wav);
    final samples = (r.wav.length - 44) ~/ 2;
    expect(samples / rate, closeTo(0.8 + 0.15 + 0.25, 0.05)); // kept 0.15 s before and 0.25 s after
    var peak = 0;
    for (var i = 0; i < samples; i++) {
      peak = math.max(peak, data.getInt16(44 + i * 2, Endian.little).abs());
    }
    expect(peak / 32767, closeTo(0.89, 0.02)); // same loudness for every word
  });

  test('silence is not a recording', () {
    final silent = wavFromPcm16(Uint8List(RecorderService.recordingRate), RecorderService.recordingRate);
    expect(tidyRecording(silent), isNull);
  });
}
