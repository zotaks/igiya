import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Result of one "Say It!" attempt.
class HeardResult {
  const HeardResult({this.alternatives = const [], this.error});

  /// What the recognizer thinks was said, best guess first.
  final List<String> alternatives;

  /// Set when nothing was heard or the microphone failed.
  final String? error;

  bool get heardSomething => alternatives.isNotEmpty;
}

/// "Say It!" speech recognition with the device's own recognizer (used when Giya AI is off).
/// Needs a microphone and, on most devices and in Chrome, internet (Google's recognizer).
///
/// One short word ("aso") is the hardest case for these recognizers: Chrome often hears it while
/// it is said (a "partial" result) but then ends with no final answer. So partial results are kept,
/// and the last one is used when no final answer comes.
class SpeechService {
  final SpeechToText _stt = SpeechToText();
  bool _initialized = false;
  bool _available = false;
  String? _localeId;
  Completer<HeardResult>? _pending;

  /// What the recognizer heard while the word was said (best guess first).
  List<String> _partial = const [];

  bool get isAvailable => _available;

  /// The language the recognizer listens in, e.g. "fil-PH" (null = the device's default).
  String? get localeId => _localeId;

  Future<bool> init() async {
    if (_initialized) return _available;
    _initialized = true;
    try {
      _available = await _stt.initialize(onError: _onError, onStatus: _onStatus);
      if (_available) {
        final locales = await _stt.locales();
        // No Pangasinan model exists; use Filipino when the device has it.
        for (final prefix in ['fil', 'tl']) {
          final match = locales.where((l) => l.localeId.toLowerCase().startsWith(prefix));
          if (match.isNotEmpty) {
            _localeId = match.first.localeId;
            break;
          }
        }
        // Chrome lists only the browser's own language but understands Filipino when asked for it.
        if (_localeId == null && kIsWeb) _localeId = 'fil-PH';
      }
    } catch (e) {
      debugPrint('iGiya: speech recognition unavailable: $e');
      _available = false;
    }
    return _available;
  }

  /// Listens once and returns what was heard.
  Future<HeardResult> listenOnce({VoidCallback? onStarted}) async {
    if (!await init()) return const HeardResult(error: 'unavailable');
    if (_stt.isListening) await _stt.stop();
    final completer = Completer<HeardResult>();
    _pending = completer;
    _partial = const [];
    try {
      await _stt.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenFor: const Duration(seconds: 6),
          pauseFor: const Duration(seconds: 3),
          partialResults: true, // kept as a fallback: Chrome often gives no final answer for one word
          cancelOnError: true,
          // Short-phrase ("search") model: better than dictation for one word, and it
          // returns several guesses, which PronunciationMatcher checks one by one.
          listenMode: ListenMode.search,
        ),
      );
    } catch (e) {
      // e.g. ListenFailedException: the recognizer is busy or the microphone is blocked.
      debugPrint('iGiya: speech recognition failed: $e');
      _pending = null;
      return const HeardResult(error: 'listen_failed');
    }
    onStarted?.call();
    return completer.future.timeout(const Duration(seconds: 10), onTimeout: () {
      _stt.stop();
      return _partial.isNotEmpty ? HeardResult(alternatives: _partial) : const HeardResult(error: 'no_match');
    });
  }

  Future<void> stop() async {
    if (_stt.isListening) await _stt.stop();
    final c = _pending;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (identical(c, _pending)) {
      _finish(_partial.isNotEmpty
          ? HeardResult(alternatives: _partial)
          : const HeardResult(error: 'no_match'));
    }
  }

  Future<void> cancel() async {
    _finish(const HeardResult(error: 'cancelled'));
    _pending = null;
    await _stt.cancel();
  }

  void _onResult(SpeechRecognitionResult r) {
    final words = <String>[
      r.recognizedWords,
      ...r.alternates.map((a) => a.recognizedWords),
    ].where((w) => w.trim().isNotEmpty).toSet().toList();
    if (!r.finalResult) {
      if (words.isNotEmpty) _partial = words; // heard while speaking
      return;
    }
    final all = [...words, ..._partial.where((w) => !words.contains(w))];
    _finish(all.isEmpty ? const HeardResult(error: 'no_match') : HeardResult(alternatives: all));
  }

  void _onError(SpeechRecognitionError e) {
    // "no match" / "no speech" after a partial result: use what was heard.
    if (_partial.isNotEmpty && !e.errorMsg.contains('permission') && !e.errorMsg.contains('not-allowed')) {
      _finish(HeardResult(alternatives: _partial));
      return;
    }
    _finish(HeardResult(error: e.errorMsg));
  }

  void _onStatus(String status) {
    // Listening ended: wait a moment for the final answer (it can come after "done" in Chrome),
    // then use what was heard while speaking, or report that nothing was heard.
    if (status == 'done' || status == 'notListening') {
      final c = _pending;
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (c != null && !c.isCompleted) {
          c.complete(_partial.isNotEmpty ? HeardResult(alternatives: _partial) : const HeardResult(error: 'no_match'));
        }
      });
    }
  }

  void _finish(HeardResult r) {
    final c = _pending;
    if (c != null && !c.isCompleted) c.complete(r);
  }
}
