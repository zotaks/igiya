import 'dart:math' as math;
import 'dart:typed_data';

/// Microphone check (Teacher Dashboard → Voice check).
///
/// The teacher records about 5 seconds: quiet first, then a word. From the
/// 16-bit WAV we measure, in 50 ms pieces:
///   * noise  – the quietest pieces (room noise), in dBFS
///   * speech – the loudest pieces (the voice), in dBFS
///   * gap    – speech minus noise (signal-to-noise ratio), in dB
///   * clipped – share of samples at the very top (too loud / too close)
/// dBFS: 0 is the loudest a recording can be; -20 is a good speaking level;
/// -60 is a very quiet room.
class MicCheck {
  const MicCheck({required this.noiseDb, required this.speechDb, required this.clippedPercent, required this.seconds});

  final double noiseDb;
  final double speechDb;
  final double clippedPercent;
  final double seconds;

  double get gapDb => speechDb - noiseDb;

  /// 'good', 'quiet' (speak up / move closer), 'loud' (too close), 'noisy' (room too loud),
  /// 'silent' (nothing heard: check the microphone permission).
  String get verdict {
    if (speechDb < -50) return 'silent';
    if (clippedPercent > 0.5) return 'loud';
    if (speechDb < -35) return 'quiet';
    if (gapDb < 15) return 'noisy';
    return 'good';
  }

  String get advice => switch (verdict) {
        'silent' => 'Nothing was heard. Allow the microphone for this app or browser, and check that the right microphone is used.',
        'loud' => 'Too loud: the voice is cut off. Hold the tablet a little farther away (about 20–30 cm) or speak softer.',
        'quiet' => 'Too quiet. Hold the tablet closer (about 20 cm from the mouth) and speak up.',
        'noisy' => 'The room is too noisy for the voice. Move to a quieter place, close windows or turn off fans near the tablet.',
        _ => 'Good! The voice is clear and the room is quiet enough.',
      };

  /// Measures a 16-bit mono WAV (as made by RecorderService). Returns null for anything else.
  static MicCheck? analyze(Uint8List wav, {int sampleRate = 16000}) {
    if (wav.length < 44 + sampleRate) return null; // under ~0.5 s
    if (String.fromCharCodes(wav.sublist(0, 4)) != 'RIFF') return null;
    final data = ByteData.sublistView(wav, 44);
    final n = data.lengthInBytes ~/ 2;
    if (n == 0) return null;
    final frame = sampleRate ~/ 20; // 50 ms
    final levels = <double>[];
    var clipped = 0;
    for (var start = 0; start + frame <= n; start += frame) {
      var sum = 0.0;
      for (var i = start; i < start + frame; i++) {
        final v = data.getInt16(i * 2, Endian.little);
        if (v >= 32700 || v <= -32700) clipped++;
        sum += (v / 32768) * (v / 32768);
      }
      levels.add(_db(math.sqrt(sum / frame)));
    }
    if (levels.isEmpty) return null;
    levels.sort();
    double avg(Iterable<double> xs) => xs.reduce((a, b) => a + b) / xs.length;
    final k = math.max(1, levels.length ~/ 5); // quietest and loudest 20 %
    return MicCheck(
      noiseDb: avg(levels.take(k)),
      speechDb: avg(levels.skip(levels.length - k)),
      clippedPercent: 100 * clipped / n,
      seconds: n / sampleRate,
    );
  }

  static double _db(double rms) => 20 * math.log(math.max(rms, 1e-5)) / math.ln10;
}
