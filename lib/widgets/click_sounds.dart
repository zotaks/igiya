import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_theme.dart';

/// A soft click for EVERY button in the app, also the plain Material ones (dialog buttons, "Change", switches …).
///
/// iGiya's own buttons (BigButton, MenuCard, choices …) already play the click themselves; for any other tap,
/// this looks at what is under the finger: something with a "click" mouse cursor is a button (InkWell and every
/// Material button set it when they are enabled), so the click sound plays — once, never twice.
class ClickSounds extends StatefulWidget {
  const ClickSounds({super.key, required this.child});

  final Widget child;

  @override
  State<ClickSounds> createState() => _ClickSoundsState();
}

class _ClickSoundsState extends State<ClickSounds> {
  int? _pointer;
  Offset _down = Offset.zero;

  void _onDown(PointerDownEvent e) {
    _pointer = e.pointer;
    _down = e.position;
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer || (e.position - _down).distance > 18) return; // a drag or a scroll, not a tap
    _pointer = null;
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hit, e.position, e.viewId);
    final onButton = hit.path.any((entry) {
      final target = entry.target;
      return target is RenderMouseRegion && target.cursor == SystemMouseCursors.click;
    });
    if (!onButton) return;
    // The button's own handler runs right after this; play the click only if it didn't.
    Future.delayed(const Duration(milliseconds: 40), () {
      if (!AppLook.tappedWithin(const Duration(milliseconds: 250))) AppLook.tap();
    });
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onDown,
        onPointerUp: _onUp,
        child: widget.child,
      );
}
