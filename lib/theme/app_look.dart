import 'package:flutter/foundation.dart';

/// Look & feel switches from Settings (kept here so any widget can read them).
class AppLook {
  AppLook._();

  /// Button presses, page slides and pulses.
  static bool animations = true;

  /// Background bubbles and confetti.
  static bool decorations = true;

  /// Plays the click sound (set by Services.init; does nothing in tests).
  static VoidCallback? tapSound;

  static DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);

  static void tap() {
    _lastTap = DateTime.now();
    tapSound?.call();
  }

  /// A click sound was just played (so the app-wide click for other buttons doesn't play a second one).
  static bool tappedWithin(Duration d) => DateTime.now().difference(_lastTap) < d;

  /// [ms] milliseconds, or no time at all when animations are off.
  static Duration duration(int ms) => animations ? Duration(milliseconds: ms) : Duration.zero;
}
