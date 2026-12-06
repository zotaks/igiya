import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/mic_check.dart';
import '../../services/pronunciation_matcher.dart';
import '../../services/recorder_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

/// Voice check: calibrate the microphone, the word speaker and the voice recognition.
/// Steps (see docs/CALIBRATION.md):
///   1. Microphone check  – room noise, voice level, too close / too far.
///   2. Word speaker      – Giya's Pangasinan voice speed (class), device voice (this tablet).
///   3. Listening tests   – say words right and wrong on purpose, tell iGiya which was which.
///   4. Pass scores       – iGiya suggests the pass score that agrees best with the teacher.
///   + Native speaker recordings – the most accurate voice: a Pangasinan speaker records the words.
class AdminVoiceScreen extends StatefulWidget {
  const AdminVoiceScreen({super.key});

  @override
  State<AdminVoiceScreen> createState() => _AdminVoiceScreenState();
}

enum _Rec { idle, recording, checking }

class _AdminVoiceScreenState extends State<AdminVoiceScreen> {
  VoiceCheckData? _data;
  Object? _error;
  AiStatus? _ai;
  VoiceWord? _word;

  // Class settings being edited (saved with the Save buttons).
  int _aiPass = 70;
  int _deviceMatch = 70;
  double _voiceSpeed = 1.0;
  double _slowSpeed = 0.75;
  double _voiceNoise = 0.55;
  double _voiceRhythm = 0.65;
  double _syllableRate = 3.0;
  bool _saving = false;

  // Native speaker recordings
  _Rec _recState = _Rec.idle;
  ({Uint8List wav, int ms})? _take;
  bool _savingRec = false;

  // 1. Microphone check
  _Rec _micState = _Rec.idle;
  MicCheck? _mic;
  Uint8List? _micWav;

  // 3. Listening test
  String _engine = 'ai';
  String _speaker = 'child';
  _Rec _testState = _Rec.idle;
  String? _heard;
  int? _score;
  CalibrationResult? _aiResult;
  String? _testMessage;
  bool _savingTest = false;

  // Device voice (this tablet)
  List<String> _languages = const [];

  @override
  void initState() {
    super.initState();
    _load();
    _checkAi();
    Services.audio.availableDeviceLanguages().then((l) {
      if (mounted) setState(() => _languages = l);
    });
  }

  @override
  void dispose() {
    Services.recorder.cancel();
    Services.speech.stop();
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await Services.api.adminVoiceSettings();
      if (!mounted) return;
      final old = _data?.settings;
      setState(() {
        _data = d;
        _error = null;
        // Values the teacher moved but didn't save yet are kept (e.g. after saving a test).
        if (old == null || _aiPass == old.aiPassScore) _aiPass = d.settings.aiPassScore;
        if (old == null || _deviceMatch == old.deviceMatch) _deviceMatch = d.settings.deviceMatch;
        if (old == null || _voiceSpeed == old.voiceSpeed) _voiceSpeed = d.settings.voiceSpeed;
        if (old == null || _slowSpeed == old.slowSpeed) _slowSpeed = d.settings.slowSpeed;
        if (old == null || _voiceNoise == old.voiceNoise) _voiceNoise = d.settings.voiceNoise;
        if (old == null || _voiceRhythm == old.voiceRhythm) _voiceRhythm = d.settings.voiceRhythm;
        if (old == null || _syllableRate == old.syllableRate) _syllableRate = d.settings.syllableRate;
        // The word list may have changed: the dropdown needs a word that is still in it.
        final id = _word?.id;
        final still = d.words.where((w) => w.id == id);
        _word = still.isNotEmpty ? still.first : (d.words.isEmpty ? null : d.words.first);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  Future<void> _checkAi() async {
    final s = await Services.ai.check(force: true);
    if (mounted) setState(() => _ai = s);
  }

  Word? get _asWord {
    final w = _word;
    return w == null
        ? null
        : Word(
            id: w.id,
            topicId: 0,
            pangasinan: w.pangasinan,
            syllables: w.syllables.isEmpty ? [w.pangasinan] : w.syllables,
            english: w.english,
            stress: w.stress,
            sayAs: w.sayAs,
            audioFile: w.audioFile,
          );
  }

  /// True while any card uses the microphone.
  bool get _micBusy => _micState != _Rec.idle || _testState != _Rec.idle || _recState != _Rec.idle;

  // ---------------------------------------------------------------- 1. microphone

  Future<void> _micStart() async {
    if (_micBusy) return; // another card is using the microphone
    await Services.audio.stop();
    final ok = await Services.recorder.start(limit: const Duration(seconds: 5), onAutoStop: _micStop);
    if (!mounted) return;
    if (!ok) {
      showAdminMessage(context, 'The microphone is not allowed. Allow it for this app or browser, then try again.');
      return;
    }
    setState(() {
      _micState = _Rec.recording;
      _mic = null;
    });
  }

  Future<void> _micStop() async {
    if (_micState != _Rec.recording) return;
    setState(() => _micState = _Rec.checking);
    final wav = await Services.recorder.stop();
    if (!mounted) return;
    setState(() {
      _micState = _Rec.idle;
      _micWav = wav;
      _mic = wav == null ? null : MicCheck.analyze(wav);
    });
    if (_mic == null) showAdminMessage(context, 'Nothing was recorded. Record for at least 3 seconds.');
  }

  // ---------------------------------------------------------------- 2. speaker

  Future<void> _playGiya({bool slow = false}) async {
    final w = _asWord;
    if (w == null) return;
    final ok = await Services.audio.speakWithGiya(w, slow: slow);
    if (!ok && mounted) {
      showAdminMessage(context, 'Giya’s voice is not available. Start the AI service on the XAMPP computer (start_ai_service.bat).');
    }
  }

  Future<void> _playDevice({bool slow = false}) async {
    final w = _asWord;
    if (w == null) return;
    await Services.audio.stop();
    await Services.audio.speakWithDevice(w.spokenText, slow: slow, volume: 1.0); // as learners hear it
  }

  Future<void> _saveSpeed() async {
    final d = _data;
    if (d == null) return;
    final ok = await confirmAction(
      context,
      title: 'Save Giya’s voice?',
      message: 'Giya’s saved voices are made again with the new speed, expression and rhythm (the first Listen of each word takes a moment). '
          'If you built voices into the app with pregenerate_audio.py, run it again too.',
      confirmLabel: 'Save',
      danger: false,
      emoji: '🔊',
    );
    if (!ok) return;
    await _save(
        voiceSpeed: _voiceSpeed, slowSpeed: _slowSpeed, voiceNoise: _voiceNoise, voiceRhythm: _voiceRhythm, syllableRate: _syllableRate);
    Services.audio.clearVoiceCache();
  }

  /// "Say it like" + stressed syllable for the chosen word (when Giya's voice says it wrong).
  Future<void> _fixPronunciation() async {
    final w = _word;
    if (w == null) return;
    final result = await showDialog<(String, int?)>(context: context, builder: (_) => _PronunciationDialog(word: w));
    if (result == null || !mounted) return;
    try {
      await Services.api.savePronunciation(w.id, sayAs: result.$1, stress: result.$2);
      Services.audio.clearVoiceCache();
      if (!mounted) return;
      showAdminMessage(context, 'Saved. Tap Giya voice to hear it.');
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  Future<void> _remakeWord() async {
    final w = _word;
    if (w == null) return;
    try {
      await Services.api.remakeVoice(wordId: w.id);
      Services.audio.clearVoiceCache();
      if (!mounted) return;
      showAdminMessage(context, 'The voice for ${w.pangasinan} will be made again. Tap “Giya voice” to hear it.');
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  // ---------------------------------------------------------------- 3. listening test

  Future<void> _testStart() async {
    final w = _word;
    if (w == null || _micBusy) return;
    await Services.audio.stop();
    if (!mounted) return;
    setState(() {
      _heard = null;
      _score = null;
      _aiResult = null;
      _testMessage = null;
    });
    if (_engine == 'device') {
      setState(() => _testState = _Rec.recording);
      final r = await Services.speech.listenOnce();
      if (!mounted) return;
      setState(() {
        _testState = _Rec.idle;
        if (!r.heardSomething) {
          _testMessage = r.error == 'unavailable'
              ? 'This tablet or browser has no speech recognizer. Use Giya AI instead.'
              : 'Nothing was heard. Try again, a little louder.';
          return;
        }
        _heard = r.alternatives.join(' / ');
        _score = PronunciationMatcher.percent(r.alternatives, w.pangasinan); // same score as Say It!
      });
      return;
    }
    final ok = await Services.recorder.start(onAutoStop: _testStop);
    if (!mounted) return;
    if (!ok) {
      showAdminMessage(context, 'The microphone is not allowed. Allow it for this app or browser, then try again.');
      return;
    }
    setState(() => _testState = _Rec.recording);
  }

  Future<void> _testStop() async {
    if (_testState != _Rec.recording || _engine != 'ai') return;
    final w = _word;
    setState(() => _testState = _Rec.checking);
    final wav = await Services.recorder.stop();
    if (!mounted) return;
    if (w == null || wav == null) {
      setState(() {
        _testState = _Rec.idle;
        _testMessage = 'The recording was too short. Tap “Say the word”, say the whole word, then tap “Stop and check”.';
      });
      return;
    }
    try {
      final r = await Services.api.calibrate(w.id, wav);
      if (!mounted) return;
      setState(() {
        _aiResult = r;
        _heard = r.heard.isEmpty ? '(nothing)' : r.heard;
        _score = r.score;
      });
    } on ApiException catch (e) {
      if (e is AdminSessionEnded) {
        if (mounted) await showAdminError(context, e);
        return;
      }
      if (mounted) {
        setState(() => _testMessage = e.code == 'ai_offline'
            ? 'Giya AI is off. Start start_ai_service.bat on the XAMPP computer, or test the tablet recognizer.'
            : e.message);
      }
    } catch (e) {
      if (mounted) setState(() => _testMessage = '$e');
    } finally {
      if (mounted) setState(() => _testState = _Rec.idle);
    }
  }

  /// A result belongs to the engine that made it: switching engines clears it.
  void _setEngine(String engine) {
    if (engine == _engine) return;
    setState(() {
      _engine = engine;
      _heard = null;
      _score = null;
      _aiResult = null;
      _testMessage = null;
    });
  }

  Future<void> _saveTest(bool saidRight) async {
    final w = _word;
    final score = _score;
    if (w == null || score == null || _savingTest) return;
    setState(() => _savingTest = true);
    try {
      await Services.api.saveVoiceTest(
        engine: _engine,
        wordId: w.id,
        heard: _heard ?? '',
        score: score,
        saidRight: saidRight,
        speaker: _speaker,
      );
      if (!mounted) return;
      setState(() {
        _heard = null;
        _score = null;
        _aiResult = null;
        _testMessage = 'Saved. Say the next word (or the same word said wrong on purpose).';
      });
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _savingTest = false);
    }
  }

  // ---------------------------------------------------------------- native speaker recordings

  Future<void> _recStart() async {
    if (_word == null || _micBusy) return;
    await Services.audio.stop();
    final ok = await Services.recorder.start(
      rate: RecorderService.recordingRate,
      limit: const Duration(seconds: 5),
      onAutoStop: _recStop,
    );
    if (!mounted) return;
    if (!ok) {
      showAdminMessage(context, 'The microphone is not allowed. Allow it for this app or browser, then try again.');
      return;
    }
    setState(() {
      _recState = _Rec.recording;
      _take = null;
    });
  }

  Future<void> _recStop() async {
    if (_recState != _Rec.recording) return;
    setState(() => _recState = _Rec.checking);
    final wav = await Services.recorder.stop();
    if (!mounted) return;
    final take = wav == null ? null : tidyRecording(wav);
    setState(() {
      _recState = _Rec.idle;
      _take = take;
    });
    if (take == null) {
      showAdminMessage(context, 'No word was heard. Tap Record, wait a moment, say the word, then tap Stop.');
    } else {
      await Services.audio.playBytes(take.wav, volume: 1.0); // hear it at once
    }
  }

  Future<void> _recSave() async {
    final w = _word;
    final take = _take;
    if (w == null || take == null || _savingRec) return;
    setState(() => _savingRec = true);
    try {
      await Services.api.saveRecording(w.id, take.wav, take.ms);
      Services.audio.clearVoiceCache();
      if (!mounted) return;
      setState(() => _take = null);
      showAdminMessage(context, 'Saved the new recording for ${w.pangasinan}.');
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _savingRec = false);
    }
  }

  Future<void> _recDelete() async {
    final w = _word;
    if (w == null || !w.hasRecording) return;
    final ok = await confirmAction(
      context,
      title: 'Delete the recording of ${w.pangasinan}?',
      message: 'Learners will hear Giya’s AI voice for this word again.',
      confirmLabel: 'Delete',
      emoji: '🗑️',
    );
    if (!ok) return;
    try {
      await Services.api.deleteRecording(w.id);
      Services.audio.clearVoiceCache();
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  Future<void> _playSaved() async {
    final file = _word?.audioFile;
    if (file == null || file.isEmpty) return;
    final played = await Services.audio.playServerAudio(file);
    if (mounted && !played) {
      showAdminMessage(context, 'Could not play the saved recording. Check the WAV file on your iGiya server.');
    }
  }

  /// The next word (after this one) that has no recording yet.
  void _nextToRecord(VoiceCheckData d) {
    if (_micBusy) return;
    final words = d.words;
    final start = words.indexWhere((w) => w.id == _word?.id);
    for (var k = 1; k <= words.length; k++) {
      final w = words[(start + k) % words.length];
      if (!w.hasRecording) {
        setState(() {
          _word = w;
          _take = null;
          _heard = null;
          _score = null;
          _aiResult = null;
          _testMessage = null;
        });
        return;
      }
    }
    showAdminMessage(context, 'Every word has a recording!');
  }

  /// Giya's AI voice paced like the recorded speaker.
  void _useSpeakerPace(RecordingSummary r) {
    final pace = r.syllablesPerSecond;
    if (pace == null) return;
    final rounded = (pace * 20).round() / 20.0; // to 0.05
    setState(() => _syllableRate = rounded.clamp(1.5, 5.0).toDouble());
    showAdminMessage(context, 'Pace set to ${_syllableRate.toStringAsFixed(2)} syllables a second. Press “Save voice speed” to use it.');
  }

  Future<void> _setTeacherVoice(bool on) async {
    final ok = await confirmAction(
      context,
      title: on ? 'Make Giya sound like the recorded speaker?' : 'Use Giya’s own voice again?',
      message: on
          ? 'Words without a recording will be said by Giya’s AI voice changed to sound like the person who recorded. '
              'It needs about a minute of recordings, and the first time the AI service downloads about 1.3 GB '
              '(see docs/AI_MMS_SETUP.md). Until it is ready, Giya’s own voice is used.'
          : 'Words without a recording will be said by Giya’s own AI voice.',
      confirmLabel: on ? 'Turn on' : 'Turn off',
      danger: false,
      emoji: '👩‍🏫',
    );
    if (!ok) return;
    await _save(teacherVoice: on);
    Services.audio.clearVoiceCache();
  }

  Future<void> _setWomanVoice(bool on) async {
    await _save(womanVoice: on);
    Services.audio.clearVoiceCache();
  }

  // ---------------------------------------------------------------- 4. pass scores

  Future<void> _save({
    int? aiPass,
    int? deviceMatch,
    double? voiceSpeed,
    double? slowSpeed,
    double? voiceNoise,
    double? voiceRhythm,
    double? syllableRate,
    bool? teacherVoice,
    bool? womanVoice,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await Services.api.saveVoiceSettings(
        aiPassScore: aiPass,
        deviceMatch: deviceMatch,
        voiceSpeed: voiceSpeed,
        slowSpeed: slowSpeed,
        voiceNoise: voiceNoise,
        voiceRhythm: voiceRhythm,
        syllableRate: syllableRate,
        teacherVoice: teacherVoice,
        womanVoice: womanVoice,
      );
      if (!mounted) return;
      showAdminMessage(context, 'Saved. Tablets use the new values the next time they connect.');
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearTests(String engine) async {
    final ok = await confirmAction(
      context,
      title: 'Delete the ${engine == 'ai' ? 'Giya AI' : 'tablet recognizer'} tests?',
      message: 'Start over when you change the microphone, the room or the AI model.',
      confirmLabel: 'Delete',
      emoji: '🧹',
    );
    if (!ok) return;
    try {
      await Services.api.clearVoiceTests(engine);
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      if (_error != null) return AdminErrorPage(title: 'Voice check', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Voice check');
    }
    final ai = _ai;
    return IgiyaPage(
      children: [
        TopBar(
          title: 'Voice check',
          trailing: Pill.counter(
            ai == null ? 'Giya AI…' : (ai.canScore ? (ai.testMode ? 'AI test mode' : 'Giya AI ready') : 'Giya AI off'),
            icon: Icons.smart_toy_rounded,
            iconColor: ai != null && ai.canScore ? AppColors.green : AppColors.muted,
          ),
        ),
        const GiyaGuide(
          boldLead: 'Four steps!',
          message: 'Check the microphone, then the speaker, then do listening tests, then set the pass scores. '
              'Use the tablet and the room the learners will use.',
        ),
        _wordPicker(d),
        // Portrait: one column. Sideways or on a computer: steps 1–2 on the left, 3–4 on the right.
        AdminColumns(
          start: [_micCard(), _speakerCard(d), _recordCard(d)],
          end: [_testCard(d), _scoresCard(d), if (d.recent.isNotEmpty) _recentCard(d)],
        ),
      ],
    );
  }

  /// The word for every step. A searchable list (there are 1,000+ words), not a dropdown.
  Widget _wordPicker(VoiceCheckData d) {
    final w = _word;
    // Not while a listening test runs: the result must belong to the word that was said.
    final enabled = _testState == _Rec.idle && d.words.isNotEmpty;
    return Semantics(
      button: true,
      label: 'Word: ${w?.pangasinan ?? 'none'}. Tap to choose another word.',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: enabled ? () => _chooseWord(d) : null,
        child: IgiyaCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              const Text('📝', style: TextStyle(fontSize: 28)),
              const SizedBox(width: 12),
              Text('Word:', style: AppText.body(18, weight: FontWeight.w800)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  w == null ? 'No words' : '${w.pangasinan}  ·  ${w.english}',
                  style: AppText.body(18, weight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.search_rounded, color: enabled ? AppColors.tealDark : AppColors.hint, size: 28),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseWord(VoiceCheckData d) async {
    final picked = await showDialog<VoiceWord>(
      context: context,
      builder: (_) => _WordPickerDialog(words: d.words, selectedId: _word?.id),
    );
    if (picked == null || !mounted || _testState != _Rec.idle) return;
    setState(() {
      _word = picked;
      _heard = null;
      _score = null;
      _aiResult = null;
      _testMessage = null;
    });
  }

  Widget _micCard() {
    final m = _mic;
    final (bg, fg) = switch (m?.verdict) {
      'good' => (AppColors.greenLight, AppColors.greenDark),
      null => (AppColors.soft, AppColors.muted),
      _ => (AppColors.orangeLight, AppColors.feedbackOrangeInk),
    };
    return AdminCard(
      emoji: '🎙️',
      color: AppColors.pinkLight,
      title: '1. Microphone check',
      children: [
        Text('Tap Start. Stay quiet for 2 seconds, then say ${_word?.pangasinan ?? 'a word'} in a normal voice, '
            'holding the tablet like a learner would (about 20–30 cm away). It stops after 5 seconds.',
            style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SmallButton(
              label: _micState == _Rec.recording ? 'Stop' : 'Start',
              icon: _micState == _Rec.recording ? Icons.stop_rounded : Icons.mic_rounded,
              color: AppColors.pinkDark,
              onPressed: switch (_micState) {
                _Rec.recording => _micStop,
                _Rec.idle => _testState == _Rec.idle ? _micStart : null,
                _Rec.checking => null,
              },
            ),
            if (_micWav != null && _micState == _Rec.idle)
              SmallButton(label: 'Play it back', icon: Icons.play_arrow_rounded, onPressed: () => Services.audio.playBytes(_micWav!, volume: 1.0)),
          ],
        ),
        if (_micState == _Rec.recording) ...[
          const SizedBox(height: 10),
          Text('Recording… stay quiet, then say the word.', style: AppText.body(16, color: AppColors.pinkDark, weight: FontWeight.w800)),
        ],
        if (m != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _measure('Room noise', '${m.noiseDb.round()} dB', 'under −50 is quiet'),
              _measure('Voice', '${m.speechDb.round()} dB', '−30 to −10 is good'),
              _measure('Voice above noise', '${m.gapDb.round()} dB', '20 dB or more is good'),
              _measure('Too loud (clipped)', '${m.clippedPercent.toStringAsFixed(1)} %', 'should be 0'),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
            child: Text(m.advice, style: AppText.body(16, color: fg, weight: FontWeight.w800)),
          ),
        ],
      ],
    );
  }

  Widget _measure(String label, String value, String hint) => Container(
        width: 150,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppText.body(13, color: AppColors.muted, weight: FontWeight.w700)),
            Text(value, style: AppText.display(22)),
            Text(hint, style: AppText.body(12, color: AppColors.muted, weight: FontWeight.w600)),
          ],
        ),
      );

  Widget _speakerCard(VoiceCheckData d) {
    final s = Services.settings;
    final speedChanged = (_voiceSpeed - d.settings.voiceSpeed).abs() > 0.001 ||
        (_slowSpeed - d.settings.slowSpeed).abs() > 0.001 ||
        (_voiceNoise - d.settings.voiceNoise).abs() > 0.001 ||
        (_voiceRhythm - d.settings.voiceRhythm).abs() > 0.001 ||
        (_syllableRate - d.settings.syllableRate).abs() > 0.001;
    return AdminCard(
      emoji: '🔊',
      color: AppColors.blueLight,
      title: '2. Word speaker',
      children: [
        Text('Listen to ${_word?.pangasinan ?? 'the word'} and ask a Pangasinan speaker if it sounds right and is easy to follow.',
            style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SmallButton(label: 'Giya voice', icon: Icons.volume_up_rounded, color: AppColors.blueInk, onPressed: () => _playGiya()),
            SmallButton(label: 'Giya slow', icon: Icons.slow_motion_video_rounded, color: AppColors.blueInk, onPressed: () => _playGiya(slow: true)),
            SmallButton(label: 'Tablet voice', icon: Icons.record_voice_over_rounded, onPressed: () => _playDevice()),
            SmallButton(label: 'Remake this word', icon: Icons.refresh_rounded, color: AppColors.orangeDark, onPressed: _remakeWord),
            SmallButton(label: 'Fix how it’s said', icon: Icons.record_voice_over_rounded, color: AppColors.purpleDark, onPressed: _fixPronunciation),
          ],
        ),
        if (_word != null) ...[
          const SizedBox(height: 8),
          Text(
            'Syllables: ${_word!.hint}${_word!.sayAs != null ? '   ·   Giya says it like “${_word!.sayAs}”' : ''}',
            style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 14),
        Text('Giya’s Pangasinan voice (all tablets)', style: AppText.body(17, weight: FontWeight.w800)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: d.settings.womanVoice,
          onChanged: _saving ? null : _setWomanVoice,
          title: Text('Woman’s voice', style: AppText.body(16, weight: FontWeight.w800)),
          subtitle: Text(
              'The Meta MMS Pangasinan voice is a man’s. On: Giya AI raises its pitch and formants (Praat “Change gender”); '
              'the sounds, syllables and stress stay the same.',
              style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
        ),
        _slider('Pace (syllables a second)', _syllableRate, 1.5, 5.0, 35, (v) => setState(() => _syllableRate = v),
            '${_syllableRate.toStringAsFixed(2)}/s'),
        Text('Adults reading aloud: 5–8 syllables a second (Pellegrino et al., 2011). For young learners hearing new words, '
            'about half: 2.5–3.5. Best: record a native speaker below and use her pace.',
            style: AppText.body(13, color: AppColors.muted, weight: FontWeight.w600)),
        _slider('Normal speed', _voiceSpeed, 0.6, 1.4, 16, (v) => setState(() => _voiceSpeed = v), '${_voiceSpeed.toStringAsFixed(2)}×'),
        _slider('Slow voice speed', _slowSpeed, 0.5, 0.9, 8, (v) => setState(() => _slowSpeed = v), '${_slowSpeed.toStringAsFixed(2)}×'),
        _slider('Expression (lower = steadier, clearer)', _voiceNoise, 0.3, 0.9, 12, (v) => setState(() => _voiceNoise = v),
            _voiceNoise.toStringAsFixed(2)),
        _slider('Rhythm (lower = even syllables)', _voiceRhythm, 0.3, 1.0, 14, (v) => setState(() => _voiceRhythm = v),
            _voiceRhythm.toStringAsFixed(2)),
        Align(
          alignment: Alignment.centerLeft,
          child: SmallButton(
            label: speedChanged ? 'Save voice speed' : 'Voice speed saved',
            icon: speedChanged ? Icons.save_rounded : Icons.check_rounded,
            color: AppColors.blueInk,
            onPressed: speedChanged && !_saving ? _saveSpeed : null,
          ),
        ),
        Divider(height: 28, color: AppColors.line, thickness: 2),
        Text('Tablet voice (only this tablet; used when Giya’s voice is off)', style: AppText.body(17, weight: FontWeight.w800)),
        _slider('Speed', s.deviceVoiceSpeed, 0.5, 1.5, 20, (v) => s.setDeviceVoiceSpeed(v).then((_) => _refresh()),
            '${s.deviceVoiceSpeed.toStringAsFixed(2)}×'),
        _slider('Pitch', s.deviceVoicePitch, 0.8, 1.3, 10, (v) => s.setDeviceVoicePitch(v).then((_) => _refresh()),
            s.deviceVoicePitch.toStringAsFixed(2)),
        const SizedBox(height: 6),
        Text('Language (Pangasinan has none; Filipino is closest):', style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Automatic'),
              selected: s.deviceVoiceLanguage == null,
              onSelected: (_) => _setLanguage(null),
            ),
            for (final l in _languages)
              ChoiceChip(label: Text(l), selected: s.deviceVoiceLanguage == l, onSelected: (_) => _setLanguage(l)),
          ],
        ),
        if (_languages.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('No voice languages found on this tablet: install Filipino text-to-speech in the tablet settings.',
                style: AppText.body(14, color: AppColors.redDark, weight: FontWeight.w600)),
          ),
      ],
    );
  }

  Future<void> _setLanguage(String? lang) async {
    await Services.settings.setDeviceVoiceLanguage(lang);
    Services.audio.resetDeviceVoice();
    if (!mounted) return;
    _refresh();
    await _playDevice();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Widget _slider(String label, double value, double min, double max, int divisions, ValueChanged<double> onChanged, String shown) {
    return Row(
      children: [
        SizedBox(width: 120, child: Text(label, style: AppText.body(15, weight: FontWeight.w700))),
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            label: shown,
            activeColor: AppColors.blueInk,
            onChanged: _saving ? null : onChanged,
          ),
        ),
        SizedBox(width: 56, child: Text(shown, textAlign: TextAlign.right, style: AppText.body(15, weight: FontWeight.w800))),
      ],
    );
  }

  Widget _recordCard(VoiceCheckData d) {
    final w = _word;
    final r = d.recordings;
    final take = _take;
    final busyElsewhere = _micState != _Rec.idle || _testState != _Rec.idle;
    return AdminCard(
      emoji: '👩‍🏫',
      color: AppColors.tealLight,
      title: 'Native speaker recordings (most accurate)',
      children: [
        Text('The surest way for learners to hear the right pronunciation: a native Pangasinan speaker (for example a woman '
            'teacher) records each word. Recordings play before Giya’s AI voice on every tablet.',
            style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text('Quiet room, tablet 20–30 cm away. Tap Record, wait a moment, say the word once, clearly, as you would to a '
            'young learner, then tap Stop. Check doubtful words with Forvo (forvo.com/languages/pag) or Benton’s dictionary.',
            style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
        const SizedBox(height: 10),
        Text(
          '5,099 words available'
          '${r.syllablesPerSecond != null ? ' · speaker’s pace ${r.syllablesPerSecond!.toStringAsFixed(2)} syllables a second' : ''}',
          style: AppText.body(15, weight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (w != null)
          Text(
            w.hasRecording
                ? '${w.pangasinan}: recorded${w.recordingMs != null ? ' (${(w.recordingMs! / 1000).toStringAsFixed(1)} s)' : ''}'
                : '${w.pangasinan}: not recorded yet',
            style: AppText.body(16, color: w.hasRecording ? AppColors.greenDark : AppColors.muted, weight: FontWeight.w800),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SmallButton(
              label: _recState == _Rec.recording ? 'Stop' : 'Record',
              icon: _recState == _Rec.recording ? Icons.stop_rounded : Icons.fiber_manual_record_rounded,
              color: AppColors.redDark,
              onPressed: switch (_recState) {
                _Rec.recording => _recStop,
                _Rec.idle => (w == null || busyElsewhere || _savingRec) ? null : _recStart,
                _Rec.checking => null,
              },
            ),
            if (take != null) ...[
              SmallButton(label: 'Play take', icon: Icons.play_arrow_rounded, onPressed: () => Services.audio.playBytes(take.wav, volume: 1.0)),
              SmallButton(label: 'Save', icon: Icons.save_rounded, color: AppColors.greenDark, onPressed: _savingRec ? null : _recSave),
            ],
            if (w != null && w.hasRecording) ...[
              SmallButton(label: 'Play saved', icon: Icons.volume_up_rounded, onPressed: _playSaved),
              SmallButton(label: 'Delete', icon: Icons.delete_outline_rounded, color: AppColors.orangeDark, onPressed: _recDelete),
            ],
            SmallButton(label: 'Next word to record', icon: Icons.skip_next_rounded, onPressed: _micBusy ? null : () => _nextToRecord(d)),
          ],
        ),
        if (_recState == _Rec.recording) ...[
          const SizedBox(height: 8),
          Text('Recording… say ${w?.pangasinan ?? 'the word'} now.', style: AppText.body(16, color: AppColors.redDark, weight: FontWeight.w800)),
        ],
        if (take != null) ...[
          const SizedBox(height: 8),
          Text('Speech ${(take.ms / 1000).toStringAsFixed(2)} s. Listen, then Save, or Record again.',
              style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
        ],
        Divider(height: 28, color: AppColors.line, thickness: 2),
        if (r.syllablesPerSecond != null)
          Align(
            alignment: Alignment.centerLeft,
            child: SmallButton(label: 'Use her pace for Giya’s voice', icon: Icons.speed_rounded, onPressed: () => _useSpeakerPace(r)),
          ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: d.settings.teacherVoice,
          onChanged: _saving ? null : _setTeacherVoice,
          title: Text('Giya’s AI voice sounds like the recorded speaker', style: AppText.body(16, weight: FontWeight.w800)),
          subtitle: Text('For words without a recording. Needs about a minute of recordings (${r.seconds.round()} s now).',
              style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _testCard(VoiceCheckData d) {
    final score = _score;
    final pass = _engine == 'ai' ? d.settings.aiPassScore : d.settings.deviceMatch;
    final busy = _testState != _Rec.idle;
    return AdminCard(
      emoji: '🧪',
      color: AppColors.greenLight,
      title: '3. Listening tests',
      children: [
        Text('Say ${_word?.pangasinan ?? 'the word'} (or have a learner say it), then tell iGiya if it was REALLY said right. '
            'Also say some words wrong on purpose (for example “bata” for “bato”). Aim for at least 20 tests with children.',
            style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Test:', style: AppText.body(15, weight: FontWeight.w800)),
            ChoiceChip(label: const Text('Giya AI'), selected: _engine == 'ai', onSelected: busy ? null : (_) => _setEngine('ai')),
            ChoiceChip(label: const Text('Tablet recognizer'), selected: _engine == 'device', onSelected: busy ? null : (_) => _setEngine('device')),
            const SizedBox(width: 8),
            Text('Speaker:', style: AppText.body(15, weight: FontWeight.w800)),
            ChoiceChip(label: const Text('Child'), selected: _speaker == 'child', onSelected: (_) => setState(() => _speaker = 'child')),
            ChoiceChip(label: const Text('Adult'), selected: _speaker == 'adult', onSelected: (_) => setState(() => _speaker = 'adult')),
          ],
        ),
        const SizedBox(height: 12),
        BigButton(
          label: switch (_testState) {
            _Rec.recording => _engine == 'ai' ? 'Stop and check' : 'Listening…',
            _Rec.checking => 'Giya is listening…',
            _Rec.idle => 'Say the word',
          },
          icon: _testState == _Rec.recording ? Icons.stop_rounded : Icons.mic_rounded,
          onPressed: switch (_testState) {
            _Rec.idle => _testStart,
            _Rec.recording => _engine == 'ai' ? _testStop : null,
            _Rec.checking => null,
          },
          color: AppColors.green,
          edge: AppColors.greenDark,
          textColor: Colors.white,
          height: 64,
          fontSize: 22,
        ),
        if (_testMessage != null) ...[
          const SizedBox(height: 10),
          Text(_testMessage!, style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
        ],
        if (score != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Heard: ${_heard ?? ''}', style: AppText.body(18, weight: FontWeight.w800)),
                Text(
                  'Score $score% → ${score >= pass ? 'counted as RIGHT' : 'counted as WRONG'} (pass score $pass%)',
                  style: AppText.body(17, color: score >= pass ? AppColors.greenDark : AppColors.redDark, weight: FontWeight.w800),
                ),
                if (_aiResult?.levelDb != null)
                  Text(
                    'Voice level ${_aiResult!.levelDb!.round()} dB · ${_aiResult!.seconds?.toStringAsFixed(1) ?? '?'} s'
                    '${_aiResult!.confidence != null ? ' · model sure ${(_aiResult!.confidence! * 100).round()}%' : ''}',
                    style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('Was the word really said right?', style: AppText.body(17, weight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: BigButton(
                  label: 'Said right',
                  icon: Icons.check_rounded,
                  onPressed: _savingTest ? null : () => _saveTest(true),
                  color: AppColors.green,
                  edge: AppColors.greenDark,
                  textColor: Colors.white,
                  height: 58,
                  fontSize: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: BigButton(
                  label: 'Said wrong',
                  icon: Icons.close_rounded,
                  onPressed: _savingTest ? null : () => _saveTest(false),
                  color: AppColors.orange,
                  edge: AppColors.orangeDark,
                  textColor: Colors.white,
                  height: 58,
                  fontSize: 20,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _scoresCard(VoiceCheckData d) {
    final changed = _aiPass != d.settings.aiPassScore || _deviceMatch != d.settings.deviceMatch;
    return AdminCard(
      emoji: '🎯',
      color: AppColors.cream,
      title: '4. Pass scores',
      children: [
        _engineStats('Giya AI (Meta MMS)', d.ai, d.settings.aiPassScore, (v) => setState(() => _aiPass = v), 'ai'),
        Row(
          children: [
            SizedBox(width: 120, child: Text('Pass score', style: AppText.body(15, weight: FontWeight.w700))),
            Expanded(
              child: Slider(
                value: _aiPass.toDouble(),
                min: 40,
                max: 95,
                divisions: 11,
                label: '$_aiPass%',
                activeColor: AppColors.yellowDark,
                onChanged: _saving ? null : (v) => setState(() => _aiPass = v.round()),
              ),
            ),
            SizedBox(width: 56, child: Text('$_aiPass%', textAlign: TextAlign.right, style: AppText.body(15, weight: FontWeight.w800))),
          ],
        ),
        Divider(height: 28, color: AppColors.line, thickness: 2),
        _engineStats('Tablet recognizer', d.device, d.settings.deviceMatch, (v) => setState(() => _deviceMatch = v), 'device'),
        Row(
          children: [
            SizedBox(width: 120, child: Text('Match needed', style: AppText.body(15, weight: FontWeight.w700))),
            Expanded(
              child: Slider(
                value: _deviceMatch.toDouble(),
                min: 50,
                max: 95,
                divisions: 9,
                label: '$_deviceMatch%',
                activeColor: AppColors.yellowDark,
                onChanged: _saving ? null : (v) => setState(() => _deviceMatch = v.round()),
              ),
            ),
            SizedBox(width: 56, child: Text('$_deviceMatch%', textAlign: TextAlign.right, style: AppText.body(15, weight: FontWeight.w800))),
          ],
        ),
        const SizedBox(height: 8),
        BigButton(
          label: _saving ? 'Saving…' : (changed ? 'Save pass scores' : 'Pass scores saved'),
          icon: changed ? Icons.save_rounded : Icons.check_rounded,
          onPressed: changed && !_saving ? () => _save(aiPass: _aiPass, deviceMatch: _deviceMatch) : null,
          height: 62,
          fontSize: 22,
        ),
        if (d.settings.updatedBy != null) ...[
          const SizedBox(height: 6),
          Text('Last changed by ${d.settings.updatedBy}${d.settings.updatedAt != null ? ', ${shortDateTime(d.settings.updatedAt)}' : ''}.',
              textAlign: TextAlign.center, style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
        ],
      ],
    );
  }

  Widget _engineStats(String title, VoiceStats st, int current, ValueChanged<int> use, String engine) {
    final sug = st.suggested;
    final need = <String>[
      if (st.tests < 10) '${10 - st.tests} more tests',
      if (st.saidRight < 3) '${3 - st.saidRight} more said right',
      if (st.saidWrong < 3) '${3 - st.saidWrong} more said wrong',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: AppText.body(18, weight: FontWeight.w800))),
            if (st.tests > 0) SmallButton(label: 'Clear', icon: Icons.delete_outline_rounded, color: AppColors.redDark, onPressed: () => _clearTests(engine)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          st.tests == 0
              ? 'No tests yet.'
              : '${st.tests} tests (${st.saidRight} said right, ${st.saidWrong} said wrong). '
                  'At $current%: agrees with you ${st.current.accuracy ?? 0}% of the time; '
                  '${st.current.falseAccepts} wrong words counted as right, ${st.current.falseRejects} right words counted as wrong.',
          style: AppText.body(15, color: AppColors.ink, weight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        if (sug != null)
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill('Best: ${sug.passScore}% (agrees ${sug.accuracy ?? 0}%)', background: AppColors.greenLight, color: AppColors.greenDark, fontSize: 15),
              if (sug.passScore != current)
                SmallButton(label: 'Use ${sug.passScore}%', icon: Icons.auto_fix_high_rounded, onPressed: () => use(sug.passScore)),
            ],
          )
        else if (need.isNotEmpty)
          Text('For a suggested pass score: ${need.join(', ')}.', style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
      ],
    );
  }

  Widget _recentCard(VoiceCheckData d) {
    return AdminCard(
      emoji: '📋',
      color: AppColors.soft,
      title: 'Latest tests',
      children: [
        for (final t in d.recent.take(10))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(width: 30, child: Text(t.engine == 'ai' ? '🤖' : '📱', style: const TextStyle(fontSize: 18))),
                Expanded(
                  child: Text('${t.word} → “${t.heard}”', style: AppText.body(15, weight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                ),
                Text('${t.score}% · ${t.saidRight ? 'said right' : 'said wrong'}${t.speaker != null ? ' · ${t.speaker}' : ''}',
                    style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w700)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Search the word list (Pangasinan or English) and pick one word. The list is built lazily.
class _WordPickerDialog extends StatefulWidget {
  const _WordPickerDialog({required this.words, this.selectedId});

  final List<VoiceWord> words;
  final int? selectedId;

  @override
  State<_WordPickerDialog> createState() => _WordPickerDialogState();
}

class _WordPickerDialogState extends State<_WordPickerDialog> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final words = q.isEmpty
        ? widget.words
        : widget.words.where((w) => w.pangasinan.toLowerCase().contains(q) || w.english.toLowerCase().contains(q)).toList();
    final height = (MediaQuery.sizeOf(context).height * 0.45).clamp(160.0, 420.0).toDouble();
    return AdminDialog(
      emoji: '📝',
      color: AppColors.cream,
      title: 'Choose a word',
      actions: [cancelButton(context)],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminField(
            controller: null,
            label: 'Search Pangasinan or English',
            prefixIcon: Icons.search_rounded,
            capitalize: false,
            autofocus: true,
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 10),
          Text('${words.length} ${words.length == 1 ? 'word' : 'words'}',
              style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          SizedBox(
            height: height,
            child: words.isEmpty
                ? Center(child: Text('No words found.', style: AppText.body(17, color: AppColors.muted)))
                : ListView.builder(
                    itemCount: words.length,
                    itemBuilder: (context, i) {
                      final w = words[i];
                      final selected = w.id == widget.selectedId;
                      return Material(
                        color: selected ? AppColors.tealLight : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.pop(context, w),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: w.pangasinan, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.tealDark)),
                                TextSpan(text: '  ·  ${w.english}'),
                              ]),
                              style: AppText.body(17, weight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}


/// "Fix how it's said": the spelling Giya's voice should read and the stressed syllable.
class _PronunciationDialog extends StatefulWidget {
  const _PronunciationDialog({required this.word});

  final VoiceWord word;

  @override
  State<_PronunciationDialog> createState() => _PronunciationDialogState();
}

class _PronunciationDialogState extends State<_PronunciationDialog> {
  late final _sayAs = TextEditingController(text: widget.word.sayAs ?? '');
  late int? _stress = widget.word.stress;

  @override
  void dispose() {
    _sayAs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    return AdminDialog(
      emoji: '🗣️',
      color: AppColors.purpleLight,
      title: 'How is “${w.pangasinan}” said?',
      actions: [
        cancelButton(context),
        BigButton(
          label: 'Save',
          onPressed: () => Navigator.pop(context, (_sayAs.text.trim(), _stress)),
          height: 58,
          fontSize: 20,
          color: AppColors.purple,
          edge: AppColors.purpleDark,
          textColor: Colors.white,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminField(
            controller: _sayAs,
            label: 'Say it like (only if Giya says it wrong)',
            helper: 'Spell it the way it sounds, e.g. “ba-lay”. Leave empty to read the word itself.',
            capitalize: false,
          ),
          const SizedBox(height: 14),
          Text('Stressed syllable', style: AppText.body(16, weight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(label: const Text('Not sure'), selected: _stress == null, onSelected: (_) => setState(() => _stress = null)),
              for (var i = 0; i < w.syllables.length; i++)
                ChoiceChip(
                  label: Text(w.syllables[i].toUpperCase()),
                  selected: _stress == i + 1,
                  onSelected: (_) => setState(() => _stress = i + 1),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text('Saving makes Giya’s voice for this word again.', style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
