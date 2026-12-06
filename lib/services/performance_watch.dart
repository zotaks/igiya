import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'settings_service.dart';

/// Basic tablets (for example the ABC Tech X10 Plus: UNISOC SC9863A, 8 × Cortex-A55 at 1.6 GHz,
/// PowerVR GE8320 graphics) can be too slow for the app's animations and background bubbles.
///
/// The first time the app runs on a tablet, it watches 150 frames of normal use. If more than a
/// quarter of them took longer than one screen refresh (16.7 ms at 60 Hz) to build or to draw,
/// it turns on "basic tablet mode": no animations and no decorations (Settings → Screen; a
/// teacher can turn them back on there). It checks only once per tablet.
class PerformanceWatch {
  PerformanceWatch._();

  static const _frames = 150;
  static const _budget = Duration(microseconds: 16700);

  static void start(AppSettings settings) {
    if (kIsWeb || settings.performanceChecked) return;
    final seen = <FrameTiming>[];
    final startAt = DateTime.now().add(const Duration(seconds: 5)); // skip start-up frames
    late final TimingsCallback watch;
    watch = (timings) {
      if (DateTime.now().isBefore(startAt)) return;
      seen.addAll(timings);
      if (seen.length < _frames) return;
      SchedulerBinding.instance.removeTimingsCallback(watch);
      // Building (UI thread) and drawing (raster thread) run side by side: the slower one counts.
      final slow = seen.where((t) => (t.buildDuration > t.rasterDuration ? t.buildDuration : t.rasterDuration) > _budget).length;
      final share = slow / seen.length;
      debugPrint('iGiya: ${(share * 100).round()}% slow frames on this tablet');
      settings.finishPerformanceCheck(basicTablet: share > 0.25);
    };
    SchedulerBinding.instance.addTimingsCallback(watch);
  }
}
