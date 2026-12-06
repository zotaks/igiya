import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows a whole page on one screen, without scrolling, on any tablet, laptop or browser window.
///
/// The page is laid out as usual; if it is taller than [height], it is drawn smaller (the largest
/// size, between [minScale] and 100 %, at which all of it fits). Because it is laid out a little
/// wider at a smaller size, wide layouts (word | microphone side by side) are used when they fit.
/// If the page is shorter than [height], it gets the full height, so a Column with
/// MainAxisAlignment.spaceEvenly spreads its parts evenly over the screen.
/// Only when even [minScale] is too small (a phone, or a very small window) does the page scroll.
///
/// Taps, text fields and screen readers work normally: the scaling is a paint transform that
/// hit testing and semantics know about.
class FitToScreen extends SingleChildRenderObjectWidget {
  const FitToScreen({super.key, required this.height, this.minScale = 0.6, required Widget super.child});

  /// The height the page should fill (the visible area).
  final double height;

  /// The smallest the page may be drawn (0.6 = 60 %): smaller would be hard for children to read.
  final double minScale;

  @override
  RenderFitToScreen createRenderObject(BuildContext context) => RenderFitToScreen(height: height, minScale: minScale);

  @override
  void updateRenderObject(BuildContext context, RenderFitToScreen renderObject) {
    renderObject
      ..height = height
      ..minScale = minScale;
  }
}

class RenderFitToScreen extends RenderBox with RenderObjectWithChildMixin<RenderBox> {
  RenderFitToScreen({required double height, required double minScale})
      : _height = height,
        _minScale = minScale;

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  double _minScale;
  set minScale(double value) {
    if (value == _minScale) return;
    _minScale = value;
    markNeedsLayout();
  }

  /// The size the page is drawn at (1.0 = normal).
  double get scale => _scale;
  double _scale = 1.0;
  double? _lastWidth;
  double? _lastTarget;

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1.0);

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! BoxParentData) child.parentData = BoxParentData();
  }

  /// Lays the page out at [s] and returns how tall it is on screen.
  double _heightAt(RenderBox c, double s, double width) {
    c.layout(BoxConstraints.tightFor(width: width / s), parentUsesSize: true);
    _laidAt = s;
    return c.size.height * s;
  }

  double _laidAt = 0; // the scale of the last layout (to skip laying out the same thing twice)

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(constraints.hasBoundedWidth ? constraints.maxWidth : 0, math.max(0.0, _height)));

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final target = math.max(1.0, _height);
    final c = child;
    if (c == null || !width.isFinite) {
      size = constraints.constrain(Size(width.isFinite ? width : 0, target));
      return;
    }
    const slack = 0.5;
    // Same screen as last time (something inside changed): keep the size if the page still fits
    // and doesn't leave much room, so the page doesn't jump while a child animates.
    final sameBox = width == _lastWidth && target == _lastTarget;
    _lastWidth = width;
    _lastTarget = target;
    var s = sameBox ? _scale : 1.0;
    final h = _heightAt(c, s, width);
    final keep = h <= target + slack && (s >= 1.0 || h >= target * 0.9);
    if (!keep) {
      // Few layouts (each one costs time on a basic tablet): guess from the height, check, then
      // narrow down only if the guess was wrong (wider layouts can change the height).
      final full = _heightAt(c, 1.0, width);
      if (full <= target + slack) {
        s = 1.0;
      } else {
        var lo = _minScale, hi = 1.0;
        var guess = (target / full).clamp(lo, hi);
        for (var i = 0; i < 5; i++) {
          if (_heightAt(c, guess, width) <= target + slack) {
            lo = guess;
            if (i == 0 || hi - lo < 0.03) break; // the guess fits (or close enough): done
          } else {
            hi = guess;
          }
          guess = (lo + hi) / 2;
        }
        s = lo; // lo always fits, or is the smallest allowed size (the page then scrolls)
      }
    }
    _scale = s;
    final drawn = _laidAt == s ? c.size.height * s : _heightAt(c, s, width);
    if (drawn < target) {
      // Give the page the whole screen height, so its parts spread out evenly.
      c.layout(BoxConstraints.tightFor(width: width / s, height: target / s), parentUsesSize: true);
    }
    size = constraints.constrain(Size(width, math.max(target, c.size.height * s)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    if (_scale == 1.0) {
      layer = null;
      context.paintChild(c, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(c, offset),
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => c.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }
}

/// Small screens (phones, small windows): the whole app is laid out on a bigger "virtual" screen,
/// at least [minWidth] × [minHeight], and drawn smaller to fill the real one, like a tablet
/// screen shown on a phone. Without it a phone got the big tablet sizes on a narrow screen:
/// everything looked zoomed in, rows were squeezed (text one letter per line) and pages scrolled.
/// Tablets and computer screens bigger than that are not changed.
class ScreenZoom extends StatelessWidget {
  const ScreenZoom({super.key, required this.child, this.minWidth = 520, this.minHeight = 560});

  final Widget child;

  /// The narrowest layout the app is designed for (narrower phones are drawn smaller).
  final double minWidth;

  /// The shortest layout (phones held sideways are drawn smaller).
  final double minHeight;

  /// How much smaller the app is drawn on a screen of [size] (1.0 = not at all).
  static double zoomFor(Size size, {double minWidth = 520, double minHeight = 560}) {
    if (size.isEmpty) return 1.0;
    return math.min(1.0, math.min(size.width / minWidth, size.height / minHeight));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final z = zoomFor(mq.size, minWidth: minWidth, minHeight: minHeight);
    if (z >= 0.999) return child;
    final virtual = Size(mq.size.width / z, mq.size.height / z);
    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: virtual,
        child: MediaQuery(
          data: mq.copyWith(
            size: virtual,
            padding: mq.padding / z,
            viewPadding: mq.viewPadding / z,
            viewInsets: mq.viewInsets / z,
            systemGestureInsets: mq.systemGestureInsets / z,
            devicePixelRatio: mq.devicePixelRatio * z,
          ),
          child: child,
        ),
      ),
    );
  }
}
