import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'api_service.dart';
import 'session_service.dart';
import 'settings_service.dart';

/// All sounds in the app.
///
/// * Words ("Listen" buttons), best first:
///   1. a native-speaker recording (`assets/audio/<file>` or the server's `audio/<file>`);
///   2. the Meta MMS Pangasinan voice built into the app (`assets/audio/mms/<word>.wav`);
///   3. the Meta MMS Pangasinan voice from the AI service (api/ai.php);
///   4. the device's own text-to-speech voice (Filipino), when nothing else works.
/// * Click sound when a button is tapped.
/// * Game sounds for right / try again.
/// * Soft background music ([MusicTrack]): silent while Giya speaks, stopped while the microphone listens
///   and while the app is in the background.
///
/// Each kind of sound has its own volume in Settings.
class AudioService with WidgetsBindingObserver {
  AudioService(this._session, this._settings, this._api) {
    // Clicks, game sounds and music play together (Android: they don't take the audio focus from each other).
    for (final p in [_clickPlayer, _gamePlayer, _musicPlayer, _owlPlayer]) {
      p.setAudioContext(_mixContext).catchError((Object _) {});
    }
    _musicPlayer.setReleaseMode(ReleaseMode.loop).catchError((Object _) {});
    // The music goes silent while Giya's voice (or a recording) plays.
    _player.onPlayerStateChanged.listen((state) => _duckFor('player', state == PlayerState.playing));
    WidgetsBinding.instance.addObserver(this);
  }

  static final _mixContext = AudioContext(android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none));

  final SessionService _session;
  final ApiService _api;

  /// Meta MMS voices already fetched from the server (word + speed → WAV).
  /// Giya's voices fetched from the server, the 60 most recently played (about 3 MB).
  final _mmsCache = _RecentBytes(60);

  /// When the AI voice wasn't available, don't ask the server again until this time
  /// (so "Listen" never waits on a server that is off).
  DateTime? _mmsOffUntil;
  final AppSettings _settings;
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _clickPlayer = AudioPlayer();
  final AudioPlayer _gamePlayer = AudioPlayer();
  final AudioPlayer _musicPlayer = AudioPlayer();
  final AudioPlayer _owlPlayer = AudioPlayer();
  DateTime _lastHoot = DateTime.fromMillisecondsSinceEpoch(0);
  bool _ttsReady = false;

  /// Languages tried for the device voice, best first. No Pangasinan voice exists;
  /// Filipino reads Pangasinan spelling closest.
  static const deviceLanguages = ['fil-PH', 'tl-PH', 'id-ID', 'es-ES', 'en-US'];

  /// The device-voice language in use (after the first word was read), e.g. 'fil-PH'.
  String? deviceLanguage;

  Future<void> _setupTts() async {
    if (_ttsReady) return;
    _ttsReady = true;
    try {
      _tts.setStartHandler(() => _duckFor('tts', true));
      _tts.setCompletionHandler(() => _duckFor('tts', false));
      _tts.setCancelHandler(() => _duckFor('tts', false));
      _tts.setErrorHandler((_) => _duckFor('tts', false));
    } catch (_) {}
    try {
      final chosen = _settings.deviceVoiceLanguage;
      for (final lang in [if (chosen != null) chosen, ...deviceLanguages]) {
        final ok = await _tts.isLanguageAvailable(lang);
        if (ok == true || ok == 1) {
          await _tts.setLanguage(lang);
          deviceLanguage = lang;
          break;
        }
      }
    } catch (e) {
      debugPrint('iGiya: text-to-speech setup failed: $e');
    }
  }

  /// Device-voice languages this tablet or browser has (Voice check).
  Future<List<String>> availableDeviceLanguages() async {
    final found = <String>[];
    for (final lang in deviceLanguages) {
      try {
        final ok = await _tts.isLanguageAvailable(lang);
        if (ok == true || ok == 1) found.add(lang);
      } catch (_) {}
    }
    return found;
  }

  /// Call after the teacher changes the device-voice language (Voice check).
  void resetDeviceVoice() {
    _ttsReady = false;
    deviceLanguage = null;
  }

  /// Forgets the Giya voices fetched from the server (they are fetched again).
  void clearVoiceCache() {
    _mmsCache.clear();
    _mmsOffUntil = null;
  }

  /// Reads a word aloud (Voice sound volume, Slow voice).
  final ValueNotifier<String?> voiceNotice = ValueNotifier(null);
  Map<String, dynamic>? _voiceOverrides;

  /// Loads the native speaker's recordings built into the app (assets/data/voice_overrides.json). Called at start.
  Future<void> loadRecordings() async {
    try {
      _voiceOverrides ??= jsonDecode(await rootBundle.loadString('assets/data/voice_overrides.json')) as Map<String, dynamic>;
    } catch (_) { _voiceOverrides = {}; }
  }

  /// A native speaker recorded this word (built into the app, or on the server): it can always be heard,
  /// even without Giya's AI voice. Listening games use these words first.
  bool hasRecording(Word w) => w.audioFile?.isNotEmpty ?? (_voiceOverrides?.containsKey(w.pangasinan) ?? false);

  Future<void> speak(Word w) => _withoutMusic(() => _speak(w));

  Future<T> _withoutMusic<T>(Future<T> Function() play) async {
    try {
      await holdMusic();
      return await play();
    } finally {
      await releaseMusic();
    }
  }

  Future<void> _speak(Word w) async {
    voiceNotice.value = null;
    await loadRecordings();
    final override = _voiceOverrides![w.pangasinan] as String?;
    await stop();
    final volume = _settings.voiceVolume;
    if (volume <= 0) return;
    final slow = _settings.slowVoice;
    final file = w.audioFile ?? override;
    if (file != null && file.isNotEmpty) {
      try {
        await rootBundle.load('assets/audio/$file');
        await _player.setPlaybackRate(slow ? 0.8 : 1.0);
        await _player.play(AssetSource('audio/$file'), volume: volume);
        return;
      } catch (_) {
        if (await playServerAudio(file, volume: volume, slow: slow)) return;
        if (override != null && override != file) {
          try {
            await _player.setPlaybackRate(slow ? 0.8 : 1.0);
            await _player.play(AssetSource('audio/$override'), volume: volume);
            voiceNotice.value = 'Playing the bundled recording. The latest recording is unavailable.';
            return;
          } catch (_) {}
        }
      }
    }
    if (await _playMms(w, slow, volume)) {
      voiceNotice.value = 'AI example voice — ask your teacher if a word sounds different.';
      return;
    }
    voiceNotice.value = 'Audio unavailable for this word. Ask a Pangasinan speaker to model it.';
  }

  /// Says the word syllable by syllable, the stressed one stronger ("a … SO"): Giya's
  /// Pangasinan voice when it is available, else the device voice with a pause between syllables.
  Future<void> speakSyllables(Word w) => _withoutMusic(() => _speakSyllables(w));

  Future<void> _speakSyllables(Word w) async {
    await stop();
    final volume = _settings.voiceVolume;
    if (volume <= 0) return;
    if (w.syllables.length <= 1) return speak(w);
    final name = '${voiceSlug(w)}_syl.wav';
    try {
      await rootBundle.load('assets/audio/mms/$name'); // built into the app (pregenerate_audio.py)
      await _normalSpeed();
      await _player.play(AssetSource('audio/mms/$name'), volume: volume);
      return;
    } catch (_) {}
    final off = _mmsOffUntil;
    if (w.id > 0 && (off == null || DateTime.now().isAfter(off))) {
      final key = '$name@${_api.voiceVersion}';
      var bytes = _mmsCache[key];
      bytes ??= await _api.voice(w.id, syllables: true);
      if (bytes != null) {
        _mmsCache[key] = bytes;
        if (await playBytes(bytes, volume: volume)) return;
      }
    }
    // Whole-word audio is safer than inventing syllables using another language.
    await speak(w);
  }

  /// Plays a file from the server's igiya/audio folder, e.g. "syllables/ma.wav" (Teacher Dashboard).
  Future<bool> playServerAudio(String path, {double volume = 1.0, bool slow = false}) async {
    await stop();
    try {
      final segments = path.split('/').map(Uri.encodeComponent).join('/');
      final fresh = DateTime.now().millisecondsSinceEpoch;
      final url = Uri.parse('${_session.serverRoot}/audio/$segments?t=$fresh');
      final response = await http.get(url).timeout(const Duration(seconds: 12));
      final wav = response.bodyBytes;
      if (response.statusCode != 200 || wav.length <= 44 ||
          String.fromCharCodes(wav.take(4)) != 'RIFF' ||
          String.fromCharCodes(wav.skip(8).take(4)) != 'WAVE') {
        return false;
      }
      return await _withoutMusic(() => _playBytes(wav, volume: volume, slow: slow));
    } catch (e) {
      debugPrint('iGiya: could not play $path: $e');
      return false;
    }
  }

  /// Reads [text] with the device's own voice (speed, pitch and language from Voice check).
  Future<void> speakWithDevice(String text, {bool? slow, double? volume}) async {
    await _setupTts();
    final isSlow = slow ?? _settings.slowVoice;
    // flutter_tts: about 0.5 is normal on the web and 0.4-0.5 on Android (1.0 is very fast there).
    final base = kIsWeb ? (isSlow ? 0.55 : 0.8) : (isSlow ? 0.28 : 0.4);
    try {
      await _tts.stop();
      await _tts.setVolume(volume ?? _settings.voiceVolume);
      await _tts.setPitch(_settings.deviceVoicePitch);
      await _tts.setSpeechRate((base * _settings.deviceVoiceSpeed).clamp(0.1, 1.0).toDouble());
      await _tts.speak(text);
    } catch (e) {
      debugPrint('iGiya: text-to-speech failed: $e');
    }
  }

  /// Plays Giya's Pangasinan voice straight from the server, skipping the copies built
  /// into the app and kept in memory (Voice check). Returns false if it isn't available.
  Future<bool> speakWithGiya(Word w, {bool slow = false}) async {
    await stop();
    final bytes = await _api.voice(w.id, slow: slow);
    if (bytes == null) return false;
    _mmsCache['${voiceSlug(w)}${slow ? '_slow' : ''}.wav@${_api.voiceVersion}'] = bytes;
    return playBytes(bytes, volume: _settings.voiceVolume > 0 ? _settings.voiceVolume : 1.0);
  }

  /// File name of a word's Giya voice: its "say it like" spelling when it has one, else the
  /// word (same rule as voice_slug() in words_lib.php and pregenerate_audio.py).
  static String voiceSlug(Word w) => mmsSlug(w.sayAs != null && w.sayAs!.trim().isNotEmpty ? w.sayAs! : w.pangasinan);

  /// File name of a word's Meta MMS voice, e.g. "andëkët" → "andeket" (same rule as ai.php).
  static String mmsSlug(String text) {
    const map = {
      'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
      'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ñ': 'n',
    };
    final lower = text.trim().toLowerCase();
    final b = StringBuffer();
    for (final ch in lower.split('')) {
      b.write(map[ch] ?? ch);
    }
    return b.toString().replaceAll(RegExp(r'\s+'), '_').replaceAll(RegExp(r'[^a-z_]'), '');
  }

  /// Plays the Meta MMS Pangasinan voice. Returns false if it isn't available.
  Future<bool> _playMms(Word w, bool slow, double volume) async {
    final name = '${voiceSlug(w)}${slow ? '_slow' : ''}.wav';
    // Built into the app (made with backend/ai_service/pregenerate_audio.py)?
    try {
      await rootBundle.load('assets/audio/mms/$name');
      await _normalSpeed();
      await _player.play(AssetSource('audio/mms/$name'), volume: volume);
      return true;
    } catch (_) {}
    // From the AI service on the XAMPP computer.
    if (w.id <= 0) return false;
    final key = '$name@${_api.voiceVersion}'; // a remade voice has a new version
    var bytes = _mmsCache[key];
    if (bytes == null) {
      final off = _mmsOffUntil;
      if (off != null && DateTime.now().isBefore(off)) return false;
      bytes = await _api.voice(w.id, slow: slow);
      if (bytes == null) {
        _mmsOffUntil = DateTime.now().add(const Duration(minutes: 2)); // try again later
        return false;
      }
      _mmsCache[key] = bytes;
    }
    return playBytes(bytes, volume: volume);
  }

  /// Plays WAV bytes (Meta MMS voice, or the child's own recording in Say It!).
  Future<bool> playBytes(Uint8List wav, {double? volume}) =>
      _withoutMusic(() => _playBytes(wav, volume: volume));

  Future<bool> _playBytes(Uint8List wav, {double? volume, bool slow = false}) async {
    try {
      await _player.stop();
      await _player.setPlaybackRate(slow ? 0.8 : 1.0);
      final source = kIsWeb ? UrlSource(Uri.dataFromBytes(wav, mimeType: 'audio/wav').toString()) : BytesSource(wav);
      await _player.play(source, volume: volume ?? _settings.voiceVolume);
      return true;
    } catch (e) {
      debugPrint('iGiya: could not play audio: $e');
      return false;
    }
  }

  /// The slow MMS voice is its own recording, so it always plays at normal speed.
  Future<void> _normalSpeed() async {
    try {
      await _player.setPlaybackRate(1.0);
    } catch (_) {}
  }

  // ---------------------------------------------------------------- real animal sounds

  /// Pangasinan word → recording in assets/audio/animals/ (animals.json). Real recordings of
  /// the animals (ESC-50 / Freesound, see CREDITS.json), never an AI voice.
  Map<String, String>? _animalSounds;

  Future<Map<String, String>> _loadAnimalSounds() async {
    if (_animalSounds != null) return _animalSounds!;
    try {
      final data = jsonDecode(await rootBundle.loadString('assets/audio/animals/animals.json')) as Map;
      _animalSounds = Map<String, String>.from(data['sounds'] as Map);
    } catch (e) {
      debugPrint('iGiya: animal sounds not found: $e');
      _animalSounds = const {};
    }
    return _animalSounds!;
  }

  /// The real sound of the animal [w] names (e.g. "aso" → a dog barking), or null.
  Future<String?> animalSoundFor(Word w) async => (await _loadAnimalSounds())[w.pangasinan.trim().toLowerCase()];

  /// Plays the real animal sound (Game sound volume, so teachers can turn it down). False if none.
  Future<bool> playAnimalSound(Word w) async {
    final file = await animalSoundFor(w);
    if (file == null) return false;
    await stop();
    try {
      await _normalSpeed();
      await _player.play(AssetSource('audio/animals/$file'), volume: _settings.gameVolume > 0 ? _settings.gameVolume : _settings.voiceVolume);
      return true;
    } catch (e) {
      debugPrint('iGiya: could not play animal sound $file: $e');
      return false;
    }
  }

  /// Soft "pop" when a button is tapped (Click sound volume).
  Future<void> click() {
    if (_musicWanted != null && !_musicPlaying) _startMusic(); // browsers start sound only after a tap
    return _effect(_clickPlayer, 'audio/ui_click.wav', _settings.clickVolume);
  }

  // ---------------------------------------------------------------- background music

  MusicTrack? _musicWanted; // the track the screen asked for (null: no music, e.g. Teacher Dashboard)
  MusicTrack? _musicLoaded;
  bool _musicPlaying = false;
  final Set<String> _duckers = {}; // what is muting the music right now ('player', 'tts')
  int _holds = 0; // screens that need silence (the microphone in Say It!)
  bool _inBackground = false;

  /// The music is mixed quietly; at 100 % in Settings it still plays at half volume, under everything else.
  double get _musicLevel => _settings.musicVolume * 0.5 * (_duckers.isEmpty ? 1.0 : 0.0);

  /// Plays [track] in a loop (nothing changes if it is already playing).
  Future<void> playMusic(MusicTrack track) async {
    _musicWanted = track;
    await _startMusic();
  }

  /// No music (Teacher Dashboard).
  Future<void> stopMusic() async {
    _musicWanted = null;
    _musicLoaded = null;
    _musicPlaying = false;
    try {
      await _musicPlayer.stop();
    } catch (_) {}
  }

  /// Silence for the microphone (Say It!); call [releaseMusic] when done. Nested calls are counted.
  Future<void> holdMusic() async {
    _holds++;
    await _pauseMusic();
  }

  Future<void> releaseMusic() async {
    if (_holds > 0) _holds--;
    await _startMusic();
  }

  /// Settings → Music changed.
  Future<void> musicVolumeChanged() async {
    if (_settings.musicVolume <= 0) return _pauseMusic();
    if (_musicPlaying) {
      try {
        await _musicPlayer.setVolume(_musicLevel);
      } catch (_) {}
    } else {
      await _startMusic();
    }
  }

  Future<void> _startMusic() async {
    final track = _musicWanted;
    if (track == null || _holds > 0 || _inBackground || _settings.musicVolume <= 0) return;
    try {
      if (_musicLoaded == track) {
        await _musicPlayer.setVolume(_musicLevel);
        if (!_musicPlaying) await _musicPlayer.resume();
      } else {
        await _musicPlayer.stop();
        await _musicPlayer.play(AssetSource(track.asset), volume: _musicLevel);
        _musicLoaded = track;
      }
      _musicPlaying = true;
    } catch (e) {
      _musicPlaying = false; // e.g. a browser that waits for the first tap
      debugPrint('iGiya: music not started yet: $e');
    }
  }

  Future<void> _pauseMusic() async {
    if (!_musicPlaying) return;
    _musicPlaying = false;
    try {
      await _musicPlayer.pause();
    } catch (_) {}
  }

  void _duckFor(String who, bool on) {
    final changed = on ? _duckers.add(who) : _duckers.remove(who);
    if (!changed || !_musicPlaying) return;
    // Back up a moment after the voice ends, so the end of the word stays clear.
    Future.delayed(Duration(milliseconds: on ? 0 : 350), () {
      if (_musicPlaying) _musicPlayer.setVolume(_musicLevel).catchError((Object _) {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached;
    if (away == _inBackground) return;
    _inBackground = away;
    away ? _pauseMusic() : _startMusic();
  }

  /// Giya's soft "hoo-hoo" when she shows a message (Click sound volume; at most once a second).
  Future<void> owl() {
    final now = DateTime.now();
    if (now.difference(_lastHoot) < const Duration(milliseconds: 1200)) return Future.value();
    _lastHoot = now;
    return _effect(_owlPlayer, 'audio/owl_hoot.wav', _settings.clickVolume * 0.9);
  }

  /// Happy chime for a right answer (Game sound volume).
  Future<void> right() => _effect(_gamePlayer, 'audio/ui_right.wav', _settings.gameVolume);

  /// Soft "boop" for try again (Game sound volume).
  Future<void> wrong() => _effect(_gamePlayer, 'audio/ui_wrong.wav', _settings.gameVolume);

  Future<void> _effect(AudioPlayer player, String asset, double volume) async {
    if (volume <= 0) return;
    try {
      await player.stop();
      await player.play(AssetSource(asset), volume: volume);
    } catch (e) {
      debugPrint('iGiya: sound effect failed: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
      await _player.stop();
    } catch (_) {}
  }
}

/// iGiya's background music: original tracks made in code (tool/make_music.py), soft and loopable.
enum MusicTrack {
  /// "Giya's Garden": calm and bouncy (Welcome, Home, menus).
  home('audio/music_home.wav'),

  /// "Word Map Hop": a little brighter (Word Map levels).
  play('audio/music_play.wav');

  const MusicTrack(this.asset);
  final String asset;
}

/// A small memory cache that forgets the least recently used entry when full.
class _RecentBytes {
  _RecentBytes(this.capacity);

  final int capacity;
  final _map = <String, Uint8List>{}; // insertion order = least recent first

  Uint8List? operator [](String key) {
    final v = _map.remove(key);
    if (v != null) _map[key] = v; // now the most recent
    return v;
  }

  void operator []=(String key, Uint8List value) {
    _map.remove(key);
    _map[key] = value;
    while (_map.length > capacity) {
      _map.remove(_map.keys.first);
    }
  }

  void clear() => _map.clear();
}
