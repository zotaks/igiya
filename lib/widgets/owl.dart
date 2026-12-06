import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Giya the owl, the app's guide (drawn in code, no image file needed).
class Owl extends StatelessWidget {
  const Owl({super.key, this.size = 84});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.yellow,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: AppColors.yellowDark, offset: Offset(0, size * 0.07))],
      ),
      alignment: Alignment.center,
      child: SizedBox.square(
        dimension: size * 0.74,
        child: Semantics(label: 'Giya the owl', child: CustomPaint(painter: OwlPainter())),
      ),
    );
  }
}

/// Giya's body, eyes and beak on a 72 × 72 grid (no circle behind), for drawing her anywhere (the e-jeep loader).
class OwlPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 72; // drawn on a 72 × 72 grid
    Paint p(Color c) => Paint()..color = c;
    final body = Path()
      ..moveTo(16 * s, 10 * s)
      ..lineTo(26 * s, 20 * s)
      ..lineTo(46 * s, 20 * s)
      ..lineTo(56 * s, 10 * s)
      ..lineTo(58 * s, 40 * s)
      ..cubicTo(58 * s, 58 * s, 48 * s, 66 * s, 36 * s, 66 * s)
      ..cubicTo(24 * s, 66 * s, 14 * s, 58 * s, 14 * s, 40 * s)
      ..close();
    canvas.drawPath(body, p(const Color(0xFFA0673A)));
    canvas.drawOval(Rect.fromCenter(center: Offset(36 * s, 50 * s), width: 26 * s, height: 24 * s), p(const Color(0xFFF3D9B1)));
    canvas.drawCircle(Offset(27 * s, 32 * s), 9 * s, p(Colors.white));
    canvas.drawCircle(Offset(45 * s, 32 * s), 9 * s, p(Colors.white));
    canvas.drawCircle(Offset(28 * s, 33 * s), 4.5 * s, p(AppColors.onBright)); // pupils: dark in both looks
    canvas.drawCircle(Offset(44 * s, 33 * s), 4.5 * s, p(AppColors.onBright));
    final beak = Path()
      ..moveTo(33 * s, 40 * s)
      ..lineTo(39 * s, 40 * s)
      ..lineTo(36 * s, 45 * s)
      ..close();
    canvas.drawPath(beak, p(const Color(0xFFFF8A3D)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
