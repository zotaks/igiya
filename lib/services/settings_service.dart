import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_look.dart';
import '../theme/app_theme.dart' show AppColors;

/// Text size choices on the Settings page.
enum AppTextSize {
  small('Small', 0.9),
  normal('Normal', 1.0),
  big('Big', 1.1);

  const AppTextSize(this.label, this.scale);

  final String label;
  final double scale;
}

/// Light or dark screens (Settings → Screen → Look).
enum AppThemeChoice {
  light('Light', '☀️'),
  dark('Dark', '🌙'),
  system('Device setting', '📱');

  const AppThemeChoice(this.label, this.emoji);

  final String label;
  final String emoji;
}

/// Player settings saved on this tablet: sound volumes and screen options.
/// Listen to it (it's a ChangeNotifier) to rebuild when something changes.
class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs) {
    _apply();
  }

  static Future<AppSettings> load() async => AppSettings(await SharedPreferences.getInstance());

  static const _kVoice = 'igiya_voice_volume';
  static const _kClick = 'igiya_click_volume';
  static const _kGame = 'igiya_game_volume';
  static const _kMusic = 'igiya_music_volume';
  static const _kSlow = 'igiya_slow_voice';
  static const _kText = 'igiya_text_size';
  static const _kAnim = 'igiya_animations';
  static const _kDeco = 'igiya_decorations';
  static const _kTheme = 'igiya_theme';
  static const _kPerf = 'igiya_performance_checked';
  static const _kDevSpeed = 'igiya_device_voice_speed';
  static const _kDevPitch = 'igiya_device_voice_pitch';
  static const _kDevLang = 'igiya_device_voice_language';

  final SharedPreferences _prefs;

  /// Changes only when text size or animations change, so the whole app
  /// rebuilds for those (and not on every volume slider move).
  final ValueNotifier<int> appearance = ValueNotifier(0);

  // ---- Sounds (0.0 = off, 1.0 = loudest)
  double get voiceVolume => _prefs.getDouble(_kVoice) ?? 1.0;
  double get clickVolume => _prefs.getDouble(_kClick) ?? 0.5;
  double get gameVolume => _prefs.getDouble(_kGame) ?? 0.7;

  /// Background music. Soft by default (35 %, and the music itself is mixed quietly), so it never covers
  /// Giya's voice; it goes quieter while Giya speaks and stops while the microphone listens.
  double get musicVolume => _prefs.getDouble(_kMusic) ?? 0.35;
  bool get slowVoice => _prefs.getBool(_kSlow) ?? false;

  Future<void> setVoiceVolume(double v) => _setDouble(_kVoice, v);
  Future<void> setClickVolume(double v) => _setDouble(_kClick, v);
  Future<void> setGameVolume(double v) => _setDouble(_kGame, v);
  Future<void> setMusicVolume(double v) => _setDouble(_kMusic, v);
  Future<void> setSlowVoice(bool v) => _setBool(_kSlow, v);

  // ---- Device voice (used when there is no recording and Giya's voice is off).
  // Set by the teacher in Teacher Dashboard → Voice check; "Reset to normal" keeps them.

  /// 1.0 = normal speed, 0.5 slower … 1.5 faster.
  double get deviceVoiceSpeed => (_prefs.getDouble(_kDevSpeed) ?? 1.0).clamp(0.5, 1.5).toDouble();

  /// 1.0 = the voice's own pitch, 0.8 lower … 1.3 higher.
  double get deviceVoicePitch => (_prefs.getDouble(_kDevPitch) ?? 1.05).clamp(0.8, 1.3).toDouble();

  /// e.g. 'fil-PH'; null = pick automatically (Filipino, then Tagalog, then Indonesian).
  String? get deviceVoiceLanguage => _prefs.getString(_kDevLang);

  Future<void> setDeviceVoiceSpeed(double v) async {
    await _prefs.setDouble(_kDevSpeed, v.clamp(0.5, 1.5).toDouble());
    _changed();
  }

  Future<void> setDeviceVoicePitch(double v) async {
    await _prefs.setDouble(_kDevPitch, v.clamp(0.8, 1.3).toDouble());
    _changed();
  }

  Future<void> setDeviceVoiceLanguage(String? lang) async {
    if (lang == null || lang.isEmpty) {
      await _prefs.remove(_kDevLang);
    } else {
      await _prefs.setString(_kDevLang, lang);
    }
    _changed();
  }

  // ---- Screen
  AppTextSize get textSize {
    final int i = _prefs.getInt(_kText) ?? AppTextSize.normal.index;
    if (i < 0 || i >= AppTextSize.values.length) return AppTextSize.normal;
    return AppTextSize.values[i];
  }

  /// Button presses, page slides and the Say It! mic pulse.
  bool get animations => _prefs.getBool(_kAnim) ?? true;

  /// Background bubbles and confetti.
  bool get decorations => _prefs.getBool(_kDeco) ?? true;

  /// Light (the starting look), dark, or the same as the device's own setting (phone or tablet).
  AppThemeChoice get theme {
    final i = _prefs.getInt(_kTheme) ?? AppThemeChoice.light.index;
    if (i < 0 || i >= AppThemeChoice.values.length) return AppThemeChoice.light;
    return AppThemeChoice.values[i];
  }

  /// The device's own light/dark setting (kept up to date by the app; used by "Device setting").
  bool _deviceDark = false;

  set deviceDark(bool v) {
    if (v == _deviceDark) return;
    _deviceDark = v;
    if (theme == AppThemeChoice.system) {
      _apply(); // the new colors first: the app rebuilds every page when [appearance] changes
      appearance.value++;
      _changed();
    }
  }

  /// The dark look is on now.
  bool get isDark => switch (theme) {
        AppThemeChoice.light => false,
        AppThemeChoice.dark => true,
        AppThemeChoice.system => _deviceDark,
      };

  Future<void> setTheme(AppThemeChoice v) async {
    await _prefs.setInt(_kTheme, v.index);
    _apply(); // the new colors first: the app rebuilds every page when [appearance] changes
    appearance.value++;
    _changed();
  }

  Future<void> setTextSize(AppTextSize v) async {
    await _prefs.setInt(_kText, v.index);
    appearance.value++;
    _changed();
  }

  Future<void> setAnimations(bool v) async {
    await _prefs.setBool(_kAnim, v);
    appearance.value++;
    _changed();
  }

  Future<void> setDecorations(bool v) => _setBool(_kDeco, v);

  /// The tablet's speed was checked once (PerformanceWatch).
  bool get performanceChecked => _prefs.getBool(_kPerf) ?? false;

  /// After the speed check: on a slow tablet, animations and decorations are turned off
  /// ("basic tablet mode"); they can be turned back on in Settings.
  Future<void> finishPerformanceCheck({required bool basicTablet}) async {
    await _prefs.setBool(_kPerf, true);
    if (!basicTablet) return;
    await _prefs.setBool(_kDeco, false);
    await setAnimations(false);
  }

  /// Back to the starting values.
  Future<void> reset() async {
    for (final k in [_kVoice, _kClick, _kGame, _kMusic, _kSlow, _kText, _kAnim, _kDeco, _kTheme]) {
      await _prefs.remove(k);
    }
    _apply();
    appearance.value++;
    _changed();
  }

  Future<void> _setDouble(String key, double v) async {
    final double safe = v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
    await _prefs.setDouble(key, safe);
    _changed();
  }

  Future<void> _setBool(String key, bool v) async {
    await _prefs.setBool(key, v);
    _changed();
  }

  void _changed() {
    _apply();
    notifyListeners();
  }

  /// Widgets read these without needing the settings object.
  void _apply() {
    AppLook.animations = animations;
    AppLook.decorations = decorations;
    AppColors.dark = isDark;
  }
}
