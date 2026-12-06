import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'owl.dart';
import 'owl_guide.dart' show WingedOwl;

/// The loading animation: Giya drives the e-jeep along the road (trees and clouds passing, wheels turning),
/// or dances sideways with music notes. Each loading picks one. Drawn in code (no image files), and
/// a still picture when animations are off (basic tablets).
class OwlLoader extends StatefulWidget {
  const OwlLoader({super.key, this.message = 'Loading…', this.size = 300, this.ride});

  final String message;

  /// Width of the picture.
  final double size;

  /// true: the e-jeep, false: dancing; null: a surprise each time.
  final bool? ride;

  @override
  State<OwlLoader> createState() => _OwlLoaderState();
}

class _OwlLoaderState extends State<OwlLoader> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  late final bool _ride = widget.ride ?? math.Random().nextBool();
  static const _lines = ['Giya is on her way…', 'Getting the words ready…', 'Almost there…'];
  late final String _line = widget.message == 'Loading…' ? _lines[math.Random().nextInt(_lines.length)] : widget.message;

  @override
  void initState() {
    super.initState();
    if (AppLook.animations) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.size;
    return Semantics(
      label: _line,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: w,
            height: w * 170 / 320,
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => _ride ? _jeep(w) : _dance(w),
            ),
          ),
          const SizedBox(height: 14),
          Text(_line, style: AppText.body(20, color: AppColors.muted, weight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _jeep(double w) => CustomPaint(painter: EJeepPainter(_c.value), size: Size(w, w * 170 / 320));

  /// Giya dances: sideways steps, a little spin and hop, flapping wings, music notes floating up.
  Widget _dance(double w) {
    final t = _c.value * 2 * math.pi;
    final step = math.sin(t * 2); // two steps left-right per loop
    final hop = (math.sin(t * 4).abs()) * 12;
    final owl = w * 0.28;
    final h = w * 170 / 320;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // stage light and floor
        Positioned(
          left: w * 0.2,
          right: w * 0.2,
          bottom: 4,
          child: Container(height: 14, decoration: BoxDecoration(color: AppColors.yellow.withAlpha(90), borderRadius: BorderRadius.circular(99))),
        ),
        for (var i = 0; i < 3; i++) _note(w, h, (_c.value + i / 3) % 1, i),
        Positioned(
          left: w / 2 - owl * 0.8 + step * w * 0.16,
          bottom: 10 + hop,
          child: Transform.rotate(
            angle: step * 0.22,
            child: WingedOwl(size: owl, flap: math.sin(t * 8) * 0.5),
          ),
        ),
      ],
    );
  }

  Widget _note(double w, double h, double p, int i) {
    final x = w * (0.18 + 0.32 * i) + math.sin(p * math.pi * 2 + i) * 10;
    return Positioned(
      left: x,
      top: h * (0.75 - 0.7 * p),
      child: Opacity(
        opacity: (1 - p).clamp(0.0, 1.0),
        child: Text(i.isEven ? '♪' : '♫', style: TextStyle(fontSize: 26, color: AppColors.logo[i + 1], fontWeight: FontWeight.w900)),
      ),
    );
  }
}

/// The iGiya e-jeep with Giya driving, on a 320 × 170 grid. [t] (0…1) moves the road, the trees, the clouds
/// and the wheels, and bounces the jeep a little.
class EJeepPainter extends CustomPainter {
  EJeepPainter(this.t);

  final double t;

  static const ink = Color(0xFF2D2A4A);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 320, size.height / 170);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 320, 170));
    Paint fill(Color c) => Paint()..color = c;
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // ---- clouds (slow) and trees (fast) going by
    final cloud = fill(Colors.white.withAlpha(235));
    for (final (x0, y, k) in const [(60.0, 22.0, 1.0), (230.0, 16.0, 0.8), (400.0, 26.0, 0.9)]) {
      final x = (x0 - t * 120) % 420 - 50;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 36 * k, height: 14 * k), cloud);
      canvas.drawOval(Rect.fromCenter(center: Offset(x + 12 * k, y - 4 * k), width: 24 * k, height: 16 * k), cloud);
    }
    for (final (x0, r, c) in const [(20.0, 12.0, Color(0xFF4CC46A)), (140.0, 10.0, Color(0xFF2E8B47)), (260.0, 13.0, Color(0xFF4CC46A))]) {
      final x = (x0 - t * 360) % 360 - 20;
      canvas.drawRect(Rect.fromLTWH(x - 2, 118, 4, 30), fill(const Color(0xFFA0673A)));
      canvas.drawCircle(Offset(x, 118 - r * 0.6), r, fill(c));
    }

    // ---- road with moving dashes
    canvas.drawRect(const Rect.fromLTWH(0, 148, 320, 22), fill(const Color(0xFFB9B3C9)));
    final dash = line(Colors.white, 3);
    final off = (t * 200) % 50;
    for (var x = -off; x < 330; x += 50) {
      canvas.drawLine(Offset(x, 160), Offset(x + 20, 160), dash);
    }

    // ---- speed lines behind the jeep
    final speed = line(const Color(0xFF8F8AA6), 2.5);
    final s = (t * 8) % 1;
    for (final (y, len) in const [(70.0, 20.0), (86.0, 28.0), (102.0, 20.0)]) {
      final x = 30 - len - s * 14;
      canvas.drawLine(Offset(x, y), Offset(x + len, y), speed);
    }

    // ---- the jeep (bounces a little on the road)
    final bounce = math.sin(t * math.pi * 2 * 6).abs() * -2.0;
    canvas.save();
    canvas.translate(0, bounce);

    // roof sign
    final sign = RRect.fromRectAndRadius(const Rect.fromLTWH(78, 26, 150, 15), const Radius.circular(5));
    canvas.drawRRect(sign, fill(AppColors.teal));
    canvas.drawRRect(sign, line(ink, 2));
    final tp = TextPainter(
      text: const TextSpan(text: 'iGiya', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'Fredoka')),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(153 - tp.width / 2, 33.5 - tp.height / 2));

    // body
    final body = Path()
      ..moveTo(40, 132)
      ..lineTo(40, 52)
      ..quadraticBezierTo(40, 40, 52, 40)
      ..lineTo(258, 40)
      ..quadraticBezierTo(272, 40, 276, 52)
      ..lineTo(290, 98)
      ..quadraticBezierTo(293, 106, 293, 114)
      ..lineTo(293, 126)
      ..quadraticBezierTo(293, 132, 287, 132)
      ..close();
    canvas.drawPath(body, fill(Colors.white));
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(const Rect.fromLTWH(40, 100, 256, 11), fill(AppColors.yellow));
    canvas.drawRect(const Rect.fromLTWH(40, 111, 256, 4), fill(AppColors.teal));
    canvas.restore();
    canvas.drawPath(body, line(ink, 2.5));

    // side windows
    final glass = fill(const Color(0xFFCDEBFF));
    final frame = line(ink, 2);
    for (final (x, w) in const [(54.0, 40.0), (102.0, 40.0), (150.0, 40.0), (198.0, 36.0)]) {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, 52, w, 34), const Radius.circular(6));
      canvas.drawRRect(r, glass);
      canvas.drawRRect(r, frame);
    }
    // windshield, with Giya driving (her head bobs with the road)
    final shield = Path()
      ..moveTo(244, 52)
      ..lineTo(268, 52)
      ..quadraticBezierTo(272, 52, 273.5, 56)
      ..lineTo(283, 86)
      ..lineTo(244, 86)
      ..close();
    canvas.drawPath(shield, glass);
    canvas.save();
    canvas.clipPath(shield);
    final head = math.sin(t * math.pi * 2 * 3) * 1.5;
    canvas.translate(246, 56 + head);
    OwlPainter().paint(canvas, const Size(32, 32));
    canvas.restore();
    canvas.drawPath(shield, frame);

    // lights and bumper
    canvas.drawCircle(const Offset(287, 106), 3.5, fill(AppColors.yellow));
    canvas.drawCircle(const Offset(287, 106), 3.5, line(ink, 1.5));
    canvas.drawRect(const Rect.fromLTWH(40, 88, 5, 9), fill(AppColors.red));
    final bumper = RRect.fromRectAndRadius(const Rect.fromLTWH(282, 122, 15, 7), const Radius.circular(3));
    canvas.drawRRect(bumper, fill(const Color(0xFF8F8AA6)));
    canvas.drawRRect(bumper, line(ink, 1.5));

    // electric spark on the roof (it's an e-jeep!)
    final blink = (t * 4) % 1 < 0.5;
    if (blink) {
      final bolt = Path()
        ..moveTo(58, 20)
        ..lineTo(52, 31)
        ..lineTo(57, 31)
        ..lineTo(53, 40)
        ..lineTo(63, 27)
        ..lineTo(58, 27)
        ..close();
      canvas.drawPath(bolt, fill(AppColors.yellow));
      canvas.drawPath(bolt, line(ink, 1.2));
    }

    // wheel arches
    canvas.drawPath(Path()..addArc(Rect.fromCircle(center: const Offset(90, 132), radius: 24), math.pi, math.pi)..close(), fill(ink));
    canvas.drawPath(Path()..addArc(Rect.fromCircle(center: const Offset(244, 132), radius: 24), math.pi, math.pi)..close(), fill(ink));
    canvas.restore(); // the wheels don't bounce

    // wheels (turning)
    for (final cx in const [90.0, 244.0]) {
      final c = Offset(cx, 133);
      canvas.drawCircle(c, 17, fill(ink));
      canvas.drawCircle(c, 8, fill(const Color(0xFFD9D3E6)));
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(t * math.pi * 2 * 6);
      final spoke = line(ink, 2);
      canvas.drawLine(const Offset(-8, 0), const Offset(8, 0), spoke);
      canvas.drawLine(const Offset(0, -8), const Offset(0, 8), spoke);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant EJeepPainter old) => old.t != t;
}
