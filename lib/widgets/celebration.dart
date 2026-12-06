import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A short burst of stars and sparkles for a right answer (about 1 second, then gone).
/// Put it over a widget with a Stack; it never takes taps. Nothing is shown when Settings →
/// Decorations is off (also in basic tablet mode), and it doesn't move when animations are off.
class CelebrationBurst extends StatefulWidget {
  const CelebrationBurst({super.key, this.count = 12});

  final int count;

  @override
  State<CelebrationBurst> createState() => _CelebrationBurstState();
}

class _CelebrationBurstState extends State<CelebrationBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  static const _shapes = ['⭐', '✨', '🌟', '🎉'];

  @override
  void initState() {
    super.initState();
    if (AppLook.decorations && AppLook.animations) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppLook.decorations || !AppLook.animations) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_c.value);
          final fade = (1 - _c.value).clamp(0.0, 1.0);
          if (fade <= 0) return const SizedBox.shrink();
          return LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth.isFinite ? box.maxWidth : 300.0;
              final h = box.maxHeight.isFinite ? box.maxHeight : 120.0;
              final reach = math.min(w, h * 2) * 0.55;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < widget.count; i++)
                    Positioned(
                      left: w / 2 + math.cos(2 * math.pi * i / widget.count) * reach * t - 16,
                      top: h / 2 + math.sin(2 * math.pi * i / widget.count) * reach * 0.6 * t - 16,
                      child: Opacity(
                        opacity: fade,
                        child: Text(_shapes[i % _shapes.length], style: TextStyle(fontSize: 22 + 10 * (1 - t))),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
