import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/pronunciation_matcher.dart';
import '../services/recorder_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/celebration.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'activities_screen.dart';
import '../widgets/owl_guide.dart';

/// How a one-word Say It! closed: Back (to the word card) or Next (go on). [practised]: nothing could check the
/// voice (no class computer, no speech recognition), so the learner only practised (listen and repeat); the word
/// is saved as "practised offline", never as "said right", and Say It checks it properly when connected again.
class SayItResult {
  const SayItResult({required this.next, this.practised = false});

  final bool next;
  final bool practised;
}

/// Say It!: the child reads the word aloud and Giya checks it.
///
/// Two ways to check, best first:
///   * AI (Meta MMS): the app records the child, the AI service on the XAMPP
///     computer checks Pangasinan and returns Correct or Try Again.
///     The child can play back their own voice next to Giya's.
///   * Device speech recognition (Filipino), when the AI service is off.
/// Only the recognizer decides (no teacher "Said it right" button, 23 Nov 2026): a wrong or unclear try
/// only offers Try again; a correct one shows Back and Next and never moves on by itself.
///
/// When nothing can check the voice (offline, no recognizer): practice mode, "listen and repeat". The learner
/// records, hears their voice next to Giya's, and may go on; saved as "practised offline" (learn_words, not
/// correct: no Words learned, no XP, not in accuracy). Opened for one word ([singleWord]), the screen closes with
/// a [SayItResult] (null when the learner leaves without finishing).
class SayItScreen extends StatefulWidget {
  const SayItScreen({super.key, this.singleWord});

  /// When opened from a word card, practice only this word.
  final Word? singleWord;

  @override
  State<SayItScreen> createState() => _SayItScreenState();
}

enum _Mode { checking, ai, device, practice }

enum _Phase { ready, recording, scoring, listening, right, wrong, practised }

class _SayItScreenState extends State<SayItScreen> {
  static const rounds = 5;
  late List<Word> _targets;
  int _round = 0;
  int _score = 0;
  List<Word>? _teacherTargets;

  /// Times in a row the tablet/browser recognizer heard nothing for this word (only changes the hint).
  int _misses = 0;

  /// Rounds said right (the score); going Back to a word and saying it again never counts twice.
  final Set<int> _passedRounds = <int>{};
  bool _holdingMic = false;
  bool _startingMic = false;
  _Phase _phase = _Phase.ready;
  _Mode _mode = _Mode.checking;
  String? _message;
  PronunciationResult? _result;
  Uint8List? _myVoice;

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    Services.audio.holdMusic(); // the microphone listens here: no background music
    _start();
    _fetchTeacherTargets();
    _chooseMode();
  }

  @override
  void dispose() {
    Services.recorder.cancel();
    Services.speech.stop();
    Services.audio.stop();
    Services.audio.releaseMusic();
    super.dispose();
  }

  Future<void> _chooseMode() async {
    final ai = await Services.ai.check();
    if (!mounted) return;
    if (ai.canScore) {
      setState(() => _mode = _Mode.ai);
      return;
    }
    final ok = await Services.speech.init();
    if (mounted) setState(() => _mode = ok ? _Mode.device : _Mode.practice);
  }

  Future<void> _fetchTeacherTargets() async {
    if (widget.singleWord != null) return;
    final selected = await assignedActivityPool('say_it', Services.words.pool(100));
    if (!mounted || selected == null || _round != 0 || _phase != _Phase.ready) return;
    setState(() { _teacherTargets = selected; _start(); });
  }

  void _start() {
    _misses = 0;
    _targets = widget.singleWord != null ? [widget.singleWord!] : Services.words.sample(rounds, from: _teacherTargets);
    _round = 0;
    _score = 0;
    _passedRounds.clear();
    _reset();
  }

  void _reset() {
    _phase = _Phase.ready;
    _message = null;
    _result = null;
    _myVoice = null;
  }

  // ---------------------------------------------------------------- AI (Meta MMS)

  Future<void> _beginHold() async {
    if (_phase != _Phase.ready || _startingMic || _mode == _Mode.checking) return;
    _holdingMic = true;
    _startingMic = true;
    await Services.audio.stop();
    if (!mounted || !_holdingMic) { _startingMic = false; return; }
    if (_mode == _Mode.device) {
      _startingMic = false;
      await _listenOnDevice();
      return;
    }
    try {
      final ok = await Services.recorder.start(
        limit: const Duration(seconds: 8),
        onAutoStop: () {
          _holdingMic = false;
          if (mounted && _phase == _Phase.recording) _stopAndScore();
        },
      );
      if (!mounted) { await Services.recorder.cancel(); return; }
      if (!_holdingMic) {
        await Services.recorder.cancel();
        setState(() => _message = 'Hold the mic again when you are ready.');
        return;
      }
      setState(() {
        _phase = ok ? _Phase.recording : _Phase.ready;
        _message = ok ? null : 'Please allow the microphone, then hold again.';
      });
    } finally { _startingMic = false; }
  }

  Future<void> _endHold() async {
    _holdingMic = false;
    if (_phase == _Phase.recording) await _stopAndScore();
    if (_phase == _Phase.listening) await Services.speech.stop();
  }

  Future<void> _cancelHold() async {
    _holdingMic = false;
    await Services.recorder.cancel();
    await Services.speech.cancel();
    if (mounted) setState(() { _phase = _Phase.ready; _message = 'Recording cancelled. Hold to try again.'; });
  }

  Future<void> _stopAndScore() async {
    setState(() => _phase = _Phase.scoring);
    final wav = await Services.recorder.stop();
    if (!mounted) return;
    if (wav == null) {
      setState(() {
        _phase = _Phase.ready;
        _message = 'I didn’t hear you. Hold the mic, say the word, then release.';
      });
      return;
    }
    if (_mode == _Mode.practice) {
      _finishPractice(wav);
      return;
    }
    final t = _targets[_round];
    try {
      final r = await Services.api.scorePronunciation(t.id, wav);
      if (!mounted) return;
      _myVoice = wav;
      _finish(r.passed, r.heard.isEmpty ? '(nothing heard)' : r.heard, result: r);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'ai_offline') {
        // The AI service stopped: use the device's recognition instead.
        Services.ai.markOffline();
        final ok = await Services.speech.init();
        if (!mounted) return;
        setState(() {
          _mode = ok ? _Mode.device : _Mode.practice;
          _phase = _Phase.ready;
          _message = ok ? 'Giya’s AI ears are resting. Hold the mic to try the normal way.' : null;
        });
      } else {
        setState(() {
          _phase = _Phase.ready;
          _message = e.status == 422 ? 'I didn’t hear the word. Hold the mic and say it a bit louder.' : e.message;
        });
      }
    } on OfflineException {
      // The class computer can't be reached: try the device's recognizer, else practice mode.
      if (!mounted) return;
      Services.ai.markOffline();
      final ok = await Services.speech.init();
      if (!mounted) return;
      setState(() {
        _mode = ok ? _Mode.device : _Mode.practice;
        _phase = _Phase.ready;
        _message = ok
            ? 'Can’t reach the class computer. Hold the mic to try the tablet’s listening.'
            : 'Can’t reach the class computer, so Giya can’t check voices now. Practise: hold the mic and say the word.';
      });
    }
  }

  // ---------------------------------------------------------------- device recognition

  Future<void> _listenOnDevice() async {
    final t = _targets[_round];
    await Services.audio.stop();
    setState(() {
      _phase = _Phase.listening;
      _message = null;
    });
    final r = await Services.speech.listenOnce(onStarted: () {
      if (!_holdingMic) Services.speech.stop();
    });
    if (!mounted) return;
    if (r.error == 'cancelled') return;
    if (_needsConnection(r.error)) {
      // The tablet's / browser's recognizer needs the internet: practise instead.
      setState(() {
        _mode = _Mode.practice;
        _phase = _Phase.ready;
        _message = 'No connection, so Giya can’t check voices now. Practise: hold the mic and say the word.';
      });
      return;
    }
    if (!r.heardSomething) {
      final permission = r.error == 'error_permission' || r.error == 'not-allowed';
      setState(() {
        _phase = _Phase.ready;
        if (!permission) _misses++;
        _message = permission
            ? 'Please allow the microphone, then try again.'
            : _misses >= 2
                ? 'I still can’t catch it. Listen to Giya, then hold the mic and say it once more, a little louder.'
                : 'I didn’t hear you. Hold the mic, then say the word clearly.';
      });
      return;
    }
    _misses = 0;
    // How close is close enough: Teacher Dashboard → Voice check (default 70 %).
    // Same whole-percent score as the Voice check tests, so both always agree.
    final ok = PronunciationMatcher.matchesPercent(r.alternatives, t.pangasinan, Services.locks.rules.deviceMatch);
    _finish(ok, r.alternatives.first);
  }

  /// Recognizer errors that mean "no internet / recognizer not available offline".
  static bool _needsConnection(String? error) {
    final e = (error ?? '').toLowerCase();
    return e == 'unavailable' ||
        e.contains('network') ||
        e.contains('server') ||
        e.contains('language_unavailable') ||
        e.contains('language_not_supported') ||
        e.contains('service-not-allowed');
  }

  // ---------------------------------------------------------------- practice (nothing can check the voice)

  void _finishPractice(Uint8List wav) {
    final take = tidyRecording(wav);
    if (take == null) {
      setState(() {
        _phase = _Phase.ready;
        _message = 'I didn’t hear you. Hold the mic, say the word, then release.';
      });
      return;
    }
    final t = _targets[_round];
    // Not "said right": learn_words + not correct = practised (no Words learned, no XP, not in accuracy).
    Services.api.saveResult(wordId: t.id, activity: Activity.learnWords, isCorrect: false, answerGiven: '(practised offline)');
    setState(() {
      _myVoice = take.wav;
      _result = null;
      _message = null;
      _phase = _Phase.practised;
    });
    Services.audio.playBytes(take.wav, volume: 1.0); // hear yourself, then compare with Giya's voice
  }

  // ---------------------------------------------------------------- result

  void _finish(bool ok, String answer, {PronunciationResult? result}) {
    final t = _targets[_round];
    Services.api.saveResult(wordId: t.id, activity: Activity.sayIt, isCorrect: ok, answerGiven: answer);
    ok ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      if (ok) _passedRounds.add(_round);
      _score = _passedRounds.length;
      _phase = ok ? _Phase.right : _Phase.wrong;
      _result = result;
      _message = answer.startsWith('(') ? null : 'I heard: “$answer”';
    });
    // No timer: after a correct answer the learner taps Back or Next.
  }

  void _tryAgain() => setState(_reset);

  /// Correct → Next: the next word (or, for one word, close and tell the word card to go on).
  bool get _canMoveOn => _phase == _Phase.right || _phase == _Phase.practised;

  void _next() {
    if (!_canMoveOn) return;
    _misses = 0;
    if (widget.singleWord != null) {
      Navigator.of(context).pop(SayItResult(next: true, practised: _phase == _Phase.practised));
      return;
    }
    setState(() {
      _round++;
      _reset();
    });
  }

  /// Correct → Back: the previous word (or, for one word, back to the word card).
  void _back() {
    if (!_canMoveOn) return;
    _misses = 0;
    if (widget.singleWord != null) {
      Navigator.of(context).pop(SayItResult(next: false, practised: _phase == _Phase.practised));
      return;
    }
    if (_round == 0) return;
    setState(() {
      _round--;
      _reset();
    });
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    if (_round >= _targets.length) {
      return RoundsDoneView(title: 'Say It!', score: _score, total: _targets.length, onPlayAgain: () => setState(_start));
    }
    final t = _targets[_round];
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 520;
    final land = context.isLandscape;
    final short = context.isShort;
    final gap = narrow || short ? 16.0 : 24.0;
    final done = _phase == _Phase.right || _phase == _Phase.wrong;

    // The word: picture (tap it to hear the word), spelling, syllables, how to say it, meaning.
    final wordCard = IgiyaCard(
      padding: EdgeInsets.symmetric(horizontal: 28, vertical: narrow || short ? 20 : 32),
      child: Column(
        children: [
          WordPicture(word: t, size: (screen.height * (land ? 0.24 : 0.16)).clamp(90.0, narrow ? 150.0 : 210.0), speakOnTap: true),
          const SizedBox(height: 10),
          FittedBox(child: Text(t.pangasinan, style: AppText.display(short ? 56 : (narrow ? 68 : (land ? 80 : 96))))),
          const SizedBox(height: 10),
          SyllableChips(syllables: t.syllables, wordBreaks: t.wordBreaks, fontSize: narrow || short ? 26 : 30),
          const SizedBox(height: 8),
          Semantics(
            label: 'Say it: ${t.pronunciationHint}',
            excludeSemantics: true,
            child: Text('Say it: ${t.pronunciationHint}',
                textAlign: TextAlign.center, style: AppText.body(narrow || short ? 17 : 20, color: AppColors.tealDark, weight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          Text(t.english, textAlign: TextAlign.center, style: AppText.body(narrow || short ? 22 : 26, color: AppColors.muted, weight: FontWeight.w800)),
        ],
      ),
    );

    final tools = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      runSpacing: 10,
      children: [
        _pillButton(Icons.volume_up_rounded, 'Hear it first', AppColors.orangeLight, AppColors.orangeDark, () => Services.audio.speak(t)),
        switch (_mode) {
          _Mode.ai => Pill('Giya AI', background: AppColors.purpleLight, color: AppColors.purpleDark, dot: true, fontSize: 15),
          // Giya AI is off: the tablet's (or Chrome's) own recognizer listens, in Filipino.
          _Mode.device => Pill(kIsWeb ? 'Browser listening' : 'Tablet listening',
              background: AppColors.greenLight, color: AppColors.greenDark, dot: true, fontSize: 15),
          _Mode.practice => Pill('Practice (offline)', background: AppColors.orangeLight, color: AppColors.orangeDark, dot: true, fontSize: 15),
          _Mode.checking => Pill('Checking…', background: AppColors.soft, color: AppColors.muted, fontSize: 15),
        },
      ],
    );

    final actions = <Widget>[
      if (_mode == _Mode.practice)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.orangeLight, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.orange, width: 3)),
          child: Text(
            'Practice mode: Giya can’t check voices right now (no class computer or internet). Listen to Giya, '
            'hold the mic and say the word, then compare your voice with hers. Giya checks it next time you are '
            'on the class Wi-Fi.',
            style: AppText.body(18, color: AppColors.orangeDark),
          ),
        ),
      if (done && _result != null) _ScoreCard(result: _result!, myVoice: _myVoice, word: t),
      if (_phase == _Phase.right) ...[
        // Correct: the learner decides when to move on (Back or Next); nothing moves by itself.
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(narrow ? 14 : 20),
              decoration: BoxDecoration(color: AppColors.greenLight, borderRadius: BorderRadius.circular(28)),
              child: Semantics(
                liveRegion: true,
                child: Text('Correct! Tap Next when you are ready.',
                    textAlign: TextAlign.center, style: AppText.body(narrow ? 20 : 24, color: AppColors.greenDark, weight: FontWeight.w900)),
              ),
            ),
            Positioned.fill(child: IgnorePointer(child: CelebrationBurst(key: ValueKey('said$_round')))),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: BigButton(
                label: 'Back',
                icon: Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                edge: AppColors.line,
                textColor: AppColors.muted,
                height: short ? 72 : 84,
                onPressed: widget.singleWord != null || _round > 0 ? _back : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: BigButton(
                label: widget.singleWord == null && _round + 1 >= _targets.length ? 'See score' : 'Next',
                icon: Icons.arrow_forward_rounded,
                iconRight: true,
                color: AppColors.green,
                edge: AppColors.greenDark,
                textColor: Colors.white,
                height: short ? 72 : 84,
                onPressed: _next,
              ),
            ),
          ],
        ),
      ] else if (_phase == _Phase.wrong) ...[
        // Wrong or unclear: only Try again (no skipping, no teacher override).
        Text('Try Again',
            textAlign: TextAlign.center, style: AppText.body(narrow ? 20 : 24, color: AppColors.feedbackOrangeInk, weight: FontWeight.w800)),
        BigButton(
          label: 'Try again',
          icon: Icons.replay_rounded,
          color: AppColors.pink,
          edge: AppColors.pinkDark,
          textColor: Colors.white,
          onPressed: () {
            _tryAgain();
            Services.audio.speak(t); // hear it once more, then the mic is ready
          },
        ),
      ] else if (_phase == _Phase.practised) ...[
        // Practice mode: compare voices; Next unlocks (not counted as "said right").
        IgiyaCard(
          padding: EdgeInsets.all(narrow ? 18 : 24),
          child: Column(children: [
            Text('Practised ✓', style: AppText.display(narrow ? 32 : 40, color: AppColors.tealDark), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('Listen to your voice and Giya’s. Do they sound the same? Giya checks this word next time you are on the class Wi-Fi.',
                textAlign: TextAlign.center, style: AppText.body(18, weight: FontWeight.w700)),
            const SizedBox(height: 14),
            Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 10, children: [
              if (_myVoice != null)
                _pillButton(Icons.person_rounded, 'My voice', AppColors.pinkLight, AppColors.pinkDark, () => Services.audio.playBytes(_myVoice!, volume: 1.0)),
              _pillButton(Icons.volume_up_rounded, 'Giya’s voice', AppColors.tealLight, AppColors.tealDark, () => Services.audio.speak(t)),
              _pillButton(Icons.replay_rounded, 'Record again', AppColors.orangeLight, AppColors.orangeDark, () => setState(_reset)),
            ]),
          ]),
        ),
        Row(
          children: [
            Expanded(
              child: BigButton(
                label: 'Back',
                icon: Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                edge: AppColors.line,
                textColor: AppColors.muted,
                height: short ? 72 : 84,
                onPressed: widget.singleWord != null || _round > 0 ? _back : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: BigButton(
                label: widget.singleWord == null && _round + 1 >= _targets.length ? 'See score' : 'Next',
                icon: Icons.arrow_forward_rounded,
                iconRight: true,
                color: AppColors.green,
                edge: AppColors.greenDark,
                textColor: Colors.white,
                height: short ? 72 : 84,
                onPressed: _next,
              ),
            ),
          ],
        ),
      ] else
        _MicButton(
          phase: _phase,
          enabled: _mode != _Mode.checking,
          ai: _mode == _Mode.ai,
          message: _message,
          onStart: _beginHold,
          onEnd: _endHold,
          onCancel: _cancelHold,
          size: short ? 200 : 290,
        ),
      if (done && _message != null && _result == null)
        Text(_message!, style: AppText.body(18, color: AppColors.muted), textAlign: TextAlign.center),
    ];

    return IgiyaPage(
      fit: true,
      children: [
        TopBar(
          title: 'Say It!',
          trailing: Pill.counter(widget.singleWord != null ? 'Practice' : '${_round + 1} of ${_targets.length}', color: AppColors.pinkDark),
        ),
        // Sideways: the word on the left, the microphone and results on the right. Upright: stacked.
        SplitView(
          minWidth: land ? 600 : 860,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: GapColumn(gap: gap, children: [wordCard, tools]),
          end: GapColumn(gap: gap, children: actions),
        ),
      ],
    );
  }

  Widget _pillButton(IconData icon, String label, Color bg, Color fg, VoidCallback onPressed) => TextButton.icon(
        onPressed: () {
          AppLook.tap();
          onPressed();
        },
        icon: Icon(icon, color: fg, size: 26),
        label: Text(label, style: AppText.display(22, color: fg)),
        style: TextButton.styleFrom(
          backgroundColor: bg,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        ),
      );
}

/// The big pink microphone.
class _MicButton extends StatelessWidget {
  const _MicButton({required this.phase, required this.enabled, required this.ai, required this.message, required this.onStart, required this.onEnd, required this.onCancel, this.size = 290});

  /// The outer ring when listening; smaller on short screens.
  final double size;
  final _Phase phase;
  final bool enabled;
  final bool ai;
  final String? message;
  final VoidCallback onStart;
  final VoidCallback onEnd;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final busy = phase == _Phase.recording || phase == _Phase.listening;
    final scoring = phase == _Phase.scoring;
    final label = switch (phase) {
      _Phase.recording => 'Release when you finish speaking',
      _Phase.listening => 'Listening… release to check',
      _Phase.scoring => 'Giya is listening to you…',
      _ => message ?? 'Hold to speak • release to check',
    };
    final k = size / 290;
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Hold to speak. Release to check.',
          excludeSemantics: true,
          child: GestureDetector(
            onLongPressStart: !enabled || scoring || busy ? null : (_) => onStart(),
            onLongPressEnd: (_) => onEnd(),
            onLongPressCancel: onCancel,
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    duration: AppLook.duration(400),
                    width: (busy ? 290 : 250) * k,
                    height: (busy ? 290 : 250) * k,
                    decoration: BoxDecoration(color: AppColors.pinkLight.withAlpha(153), shape: BoxShape.circle),
                  ),
                  AnimatedContainer(
                    duration: AppLook.duration(400),
                    width: (busy ? 240 : 210) * k,
                    height: (busy ? 240 : 210) * k,
                    decoration: BoxDecoration(color: AppColors.pinkHalo, shape: BoxShape.circle),
                  ),
                  Container(
                    width: 168 * k,
                    height: 168 * k,
                    decoration: BoxDecoration(
                      color: enabled ? AppColors.pink : AppColors.line,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: AppColors.pinkDark, offset: const Offset(0, 9))],
                    ),
                    child: scoring
                        ? Padding(padding: EdgeInsets.all(52 * k), child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 6))
                        : Icon(
                            phase == _Phase.recording ? Icons.stop_rounded : (busy ? Icons.graphic_eq_rounded : Icons.mic_rounded),
                            color: Colors.white,
                            size: 88 * k,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(label, style: AppText.display(narrow ? 22 : 28), textAlign: TextAlign.center),
      ],
    );
  }
}

/// Giya AI's answer for the child: stars and a kind message, never a percentage (a number like
/// 40% discourages young learners, and MMS knows Pangasinan only partly). What Giya heard and
/// play-back buttons. Teachers still see the scores in the Teacher Dashboard.
class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.result, required this.myVoice, required this.word});

  final PronunciationResult result;
  final Uint8List? myVoice;
  final Word word;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final color = result.passed ? AppColors.green : AppColors.orange;
    return IgiyaCard(
      padding: EdgeInsets.all(narrow ? 18 : 26),
      child: Column(
        children: [
          Semantics(
            label: result.passed ? 'Correct' : 'Try Again',
            excludeSemantics: true,
            child: Column(
              children: [
                Text(result.cheerEmoji, style: TextStyle(fontSize: narrow ? 48 : 60)),
                const SizedBox(height: 2),
                Text(result.passed ? 'Correct' : 'Try Again', style: AppText.display(narrow ? 34 : 44, color: color), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                const SizedBox.shrink(),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            result.heardWord.isNotEmpty
                ? 'That sounded like “${result.heardWord}”. Listen to Giya and try again!'
                : result.heard.isEmpty
                    ? 'Giya didn’t hear a word. Try a little louder.'
                    : 'Giya heard: “${result.heard}”',
            style: AppText.body(19, weight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          if (result.tip != null && !result.passed) ...[
            const SizedBox(height: 6),
            Text(result.tip!, style: AppText.body(17, color: AppColors.muted, weight: FontWeight.w700), textAlign: TextAlign.center),
          ],
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              if (myVoice != null)
                OutlinedButton.icon(
                  onPressed: () => Services.audio.playBytes(myVoice!),
                  icon: const Icon(Icons.person_rounded),
                  label: Text('My voice', style: AppText.body(17, weight: FontWeight.w800)),
                  style: _style(AppColors.pinkDark),
                ),
              OutlinedButton.icon(
                onPressed: () => Services.audio.speak(word),
                icon: const Icon(Icons.volume_up_rounded),
                label: Text('Giya’s voice', style: AppText.body(17, weight: FontWeight.w800)),
                style: _style(AppColors.tealDark),
              ),
              if (word.syllables.length > 1)
                OutlinedButton.icon(
                  onPressed: () => Services.audio.speakSyllables(word),
                  icon: const Icon(Icons.more_horiz_rounded),
                  label: Text(word.syllables.join(' · '), style: AppText.body(17, weight: FontWeight.w800)),
                  style: _style(AppColors.tealDark),
                ),
            ],
          ),
        ],
      ),
    );
  }

  ButtonStyle _style(Color c) => OutlinedButton.styleFrom(
        foregroundColor: c,
        backgroundColor: AppColors.card,
        side: BorderSide(color: AppColors.line, width: 2),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      );
}
