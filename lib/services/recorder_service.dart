import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

/// Records the child's voice for Say It! as a 16 kHz mono WAV (what Meta MMS expects).
/// Works on Android and in the browser. Recordings stay in memory only: they are
/// sent for the pronunciation score and never saved.
class RecorderService {
  /// What Meta MMS expects (Say It!, Voice check tests).
  static const sampleRate = 16000;

  /// Native-speaker recordings that learners will hear: better sound.
  static const recordingRate = 44100;
  static const maxLength = Duration(seconds: 4);

  /// Sample rate of the recording in progress.
  int _rate = sampleRate;

  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _sub;
  final BytesBuilder _pcm = BytesBuilder(copy: false);
  Timer? _limit;
  Completer<Uint8List?>? _done;
  bool _starting = false;

  /// Goes up on every start and cancel, so a start that finishes after cancel() releases the microphone.
  int _generation = 0;

  bool get isRecording => _sub != null;

  /// Starts recording. Returns false if the microphone isn't allowed or available.
  /// [onAutoStop] is called if the recording reaches [limit] (default [maxLength]), or, with
  /// [stopAfterSilence], once the child has spoken and then been quiet that long (no need to tap
  /// Stop: the answer comes sooner). [rate]: [sampleRate] (default) or [recordingRate].
  Future<bool> start({VoidCallback? onAutoStop, Duration? limit, int rate = sampleRate, Duration? stopAfterSilence}) async {
    if (isRecording || _starting) return true;
    _starting = true;
    final id = ++_generation;
    try {
      _rec ??= AudioRecorder();
      if (!await _rec!.hasPermission() || id != _generation) return false;
      _pcm.clear();
      _rate = rate;
      final stream = await _rec!.startStream(RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: rate,
        numChannels: 1,
      ));
      if (id != _generation) {
        // cancel() was called while the microphone was starting (the screen closed): release it.
        await _rec?.stop();
        return false;
      }
      _resetSpeechDetector();
      _sub = stream.listen((chunk) {
        _pcm.add(chunk);
        if (stopAfterSilence != null && _speechEnded(chunk, stopAfterSilence)) onAutoStop?.call();
      });
      _limit = Timer(limit ?? maxLength, () => onAutoStop?.call());
      return true;
    } catch (e) {
      debugPrint('iGiya: could not start recording: $e');
      await _cleanup();
      return false;
    } finally {
      _starting = false;
    }
  }

  /// Stops and returns the recording as WAV bytes (null if nothing was recorded).
  Future<Uint8List?> stop() async {
    if (_done != null) return _done!.future;
    if (!isRecording) return null;
    _done = Completer<Uint8List?>();
    _limit?.cancel();
    try {
      await _rec?.stop();
      await Future<void>.delayed(const Duration(milliseconds: 120)); // let the last bytes arrive
    } catch (e) {
      debugPrint('iGiya: could not stop recording: $e');
    }
    final pcm = _pcm.takeBytes();
    await _cleanup();
    final wav = pcm.length < _rate * 2 * 0.2 ? null : wavFromPcm16(pcm, _rate); // under 0.2 s = nothing
    final c = _done!;
    _done = null;
    c.complete(wav);
    return wav;
  }

  // ---- end of speech (simple energy detector)
  double _noise = 1.0; // quietest level heard so far (room noise)
  int _speechMs = 0;
  int _quietMs = 0;
  bool _fired = false;

  void _resetSpeechDetector() {
    _noise = 1.0;
    _speechMs = 0;
    _quietMs = 0;
    _fired = false;
  }

  /// True once: after at least 0.15 s of speech, [silence] of quiet.
  bool _speechEnded(Uint8List chunk, Duration silence) {
    final n = chunk.length ~/ 2;
    if (n == 0 || _fired) return false;
    final data = ByteData.sublistView(chunk, 0, n * 2);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final v = data.getInt16(i * 2, Endian.little) / 32768.0;
      sum += v * v;
    }
    final rms = math.sqrt(sum / n);
    final ms = (n * 1000 / _rate).round();
    _noise = math.min(_noise, math.max(rms, 0.002));
    final loud = rms > math.max(0.02, _noise * 4);
    if (loud) {
      _speechMs += ms;
      _quietMs = 0;
    } else if (_speechMs >= 150) {
      _quietMs += ms;
    }
    if (_speechMs >= 150 && _quietMs >= silence.inMilliseconds) {
      _fired = true;
      return true;
    }
    return false;
  }

  Future<void> cancel() async {
    _generation++;
    _limit?.cancel();
    try {
      await _rec?.stop();
    } catch (_) {}
    _pcm.clear();
    await _cleanup();
  }

  Future<void> _cleanup() async {
    await _sub?.cancel();
    _sub = null;
  }

  Future<void> dispose() async {
    await cancel();
    await _rec?.dispose();
    _rec = null;
  }
}

/// Wraps raw 16-bit little-endian mono PCM in a WAV header.
Uint8List wavFromPcm16(Uint8List pcm, int sampleRate) {
  final header = ByteData(44);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little); // PCM chunk size
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little); // bytes per second
  header.setUint16(32, 2, Endian.little); // block align
  header.setUint16(34, 16, Endian.little); // bits per sample
  ascii(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}

/// A native-speaker recording made ready to keep (Voice check → Native speaker recordings):
/// the silence before and after the word is cut (0.15 s kept before it and 0.25 s after it, so no
/// sound is clipped), any DC offset removed, 15 ms fades (no clicks), and every word brought to the
/// same loudness (peak at −1 dBFS, at most 20× louder). [ms] is the length of the speech itself,
/// used to measure the speaker's pace (syllables per second). Null when no speech was found.
({Uint8List wav, int ms})? tidyRecording(Uint8List wav) {
  if (wav.length <= 44) return null;
  final bd = ByteData.sublistView(wav);
  final rate = bd.getUint32(24, Endian.little);
  final n = (wav.length - 44) ~/ 2;
  if (rate <= 0 || n <= 0) return null;
  final x = Float64List(n);
  for (var i = 0; i < n; i++) {
    x[i] = bd.getInt16(44 + 2 * i, Endian.little) / 32768.0;
  }
  // Loudness of every 10 ms.
  final frame = math.max(1, (rate * 0.01).round());
  final frames = n ~/ frame;
  if (frames < 5) return null;
  final rms = Float64List(frames);
  for (var f = 0; f < frames; f++) {
    var sum = 0.0;
    for (var i = f * frame; i < (f + 1) * frame; i++) {
      sum += x[i] * x[i];
    }
    rms[f] = math.sqrt(sum / frame);
  }
  final sorted = List<double>.of(rms)..sort();
  final noise = sorted[(frames * 0.1).floor()];
  final loudest = sorted.last;
  final threshold = math.max(math.max(loudest * 0.08, noise * 3), 0.003);
  var first = -1, last = -1;
  for (var f = 0; f < frames; f++) {
    if (rms[f] > threshold) {
      if (first < 0) first = f;
      last = f;
    }
  }
  if (first < 0) return null;
  final speechStart = first * frame, speechEnd = (last + 1) * frame;
  final ms = ((speechEnd - speechStart) * 1000 / rate).round();
  final a = math.max(0, speechStart - (rate * 0.15).round());
  final b = math.min(n, speechEnd + (rate * 0.25).round());
  var mean = 0.0;
  for (var i = a; i < b; i++) {
    mean += x[i];
  }
  mean /= (b - a);
  var peak = 0.0;
  for (var i = a; i < b; i++) {
    peak = math.max(peak, (x[i] - mean).abs());
  }
  final gain = peak > 0 ? math.min(20.0, 0.89 / peak) : 1.0;
  final fade = math.min((rate * 0.015).round(), (b - a) ~/ 4);
  final out = ByteData((b - a) * 2);
  for (var i = a; i < b; i++) {
    var v = (x[i] - mean) * gain;
    final k = i - a;
    if (k < fade) v *= k / fade;
    if (b - 1 - i < fade) v *= (b - 1 - i) / fade;
    out.setInt16(2 * k, (v.clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return (wav: wavFromPcm16(out.buffer.asUint8List(), rate), ms: ms);
}
