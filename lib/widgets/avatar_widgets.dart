import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';

/// Draws a learner's avatar ("build a kid") in a circle.
class AvatarView extends StatelessWidget {
  const AvatarView({super.key, required this.avatar, this.size = 96, this.semanticLabel});

  final Avatar avatar;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: semanticLabel ?? 'Avatar',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _AvatarPainter(avatar)),
      ),
    );
  }
}

Color _c(AvatarPart part, Avatar a, int fallback) => Color(a.choiceOf(part).color ?? fallback);

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.a);

  final Avatar a;

  static const _ink = Color(0xFF2D2A4A);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final c = Offset(size.width / 2, size.height / 2);
    final r = s / 2;
    final bg = _c(AvatarPart.bg, a, 0xFFFDF1CC);
    final skin = _c(AvatarPart.skin, a, 0xFFE0AC7E);
    final hair = _c(AvatarPart.hairColor, a, 0xFF2B2522);
    final shirt = _c(AvatarPart.shirt, a, 0xFF138A7E);
    final skinShade = Color.lerp(skin, Colors.black, 0.12)!;
    Offset p(double x, double y) => Offset(c.dx - r + x * s, c.dy - r + y * s);
    final fill = Paint()..isAntiAlias = true;

    // ---- background (round), everything else is clipped to it
    canvas.save();
    final circle = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    canvas.clipPath(circle);
    canvas.drawCircle(c, r, fill..color = bg);
    if (a.bg == 'night') {
      for (final (x, y) in const [(0.18, 0.2), (0.82, 0.18), (0.12, 0.62), (0.88, 0.58), (0.3, 0.1), (0.7, 0.08)]) {
        _star(canvas, p(x, y), s * 0.025, fill..color = const Color(0xFFFFE8A3));
      }
    }

    final head = p(0.5, 0.45);
    final hr = s * 0.24;

    // ---- hair behind the head
    fill.color = hair;
    switch (a.hair) {
      case 'long':
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(head.dx - hr * 1.12, head.dy - hr * 0.6, head.dx + hr * 1.12, head.dy + hr * 1.35),
            Radius.circular(hr * 0.5)), fill);
      case 'pigtails':
        canvas.drawCircle(Offset(head.dx - hr * 1.15, head.dy + hr * 0.25), hr * 0.38, fill);
        canvas.drawCircle(Offset(head.dx + hr * 1.15, head.dy + hr * 0.25), hr * 0.38, fill);
      case 'bun':
        canvas.drawCircle(Offset(head.dx, head.dy - hr * 1.12), hr * 0.38, fill);
    }

    // ---- shirt and neck
    canvas.drawRect(Rect.fromCenter(center: p(0.5, 0.71), width: s * 0.14, height: s * 0.12), fill..color = skinShade);
    final body = RRect.fromRectAndRadius(Rect.fromLTRB(c.dx - s * 0.36, p(0, 0.76).dy, c.dx + s * 0.36, c.dy + r * 1.3), Radius.circular(s * 0.18));
    canvas.drawRRect(body, fill..color = shirt);
    canvas.drawArc(Rect.fromCenter(center: p(0.5, 0.765), width: s * 0.2, height: s * 0.1), 0, math.pi, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.02
          ..color = Color.lerp(shirt, Colors.black, 0.2)!);
    if (a.shirt == 'star') _star(canvas, p(0.5, 0.88), s * 0.06, fill..color = const Color(0xFFFFC93C));

    // ---- ears and head
    fill.color = skin;
    canvas.drawCircle(Offset(head.dx - hr * 0.98, head.dy + hr * 0.1), hr * 0.2, fill);
    canvas.drawCircle(Offset(head.dx + hr * 0.98, head.dy + hr * 0.1), hr * 0.2, fill);
    canvas.drawOval(Rect.fromCenter(center: head, width: hr * 2, height: hr * 2.08), fill);

    // ---- hair on top of the head
    fill.color = hair;
    final top = Rect.fromCenter(center: Offset(head.dx, head.dy - hr * 0.08), width: hr * 2.12, height: hr * 2.1);
    switch (a.hair) {
      case 'none':
        break;
      case 'curly':
        for (var i = 0; i <= 8; i++) {
          final t = math.pi + i * math.pi / 8;
          canvas.drawCircle(Offset(head.dx + math.cos(t) * hr * 0.98, head.dy - hr * 0.05 + math.sin(t) * hr * 0.98), hr * 0.3, fill);
        }
      case 'spiky':
        final path = Path()..moveTo(head.dx - hr * 1.02, head.dy - hr * 0.1);
        for (var i = 0; i < 6; i++) {
          final x0 = head.dx - hr + i * hr / 3;
          path
            ..lineTo(x0 + hr / 6, head.dy - hr * (1.45 - (i == 0 || i == 5 ? 0.25 : 0)))
            ..lineTo(x0 + hr / 3, head.dy - hr * 0.78);
        }
        path
          ..lineTo(head.dx + hr * 1.02, head.dy - hr * 0.1)
          ..close();
        canvas.drawPath(path, fill);
        canvas.drawArc(top, math.pi, math.pi, true, fill);
      default: // short, side, long, bun, pigtails
        canvas.drawArc(top, math.pi * 0.98, math.pi * 1.04, true, fill);
        if (a.hair == 'side') {
          final fringe = Path()
            ..moveTo(head.dx - hr * 0.9, head.dy - hr * 0.35)
            ..quadraticBezierTo(head.dx, head.dy - hr * 0.2, head.dx + hr * 0.75, head.dy - hr * 0.75)
            ..lineTo(head.dx - hr * 0.6, head.dy - hr * 0.9)
            ..close();
          canvas.drawPath(fringe, fill);
        } else {
          canvas.drawRect(Rect.fromLTRB(head.dx - hr * 0.95, head.dy - hr * 0.62, head.dx + hr * 0.95, head.dy - hr * 0.42), fill);
        }
        if (a.hair == 'long') {
          canvas.drawRect(Rect.fromLTRB(head.dx - hr * 1.06, head.dy - hr * 0.2, head.dx - hr * 0.86, head.dy + hr * 0.9), fill);
          canvas.drawRect(Rect.fromLTRB(head.dx + hr * 0.86, head.dy - hr * 0.2, head.dx + hr * 1.06, head.dy + hr * 0.9), fill);
        }
    }

    // ---- cheeks
    fill.color = const Color(0x55FF6F91);
    canvas.drawCircle(Offset(head.dx - hr * 0.55, head.dy + hr * 0.32), hr * 0.15, fill);
    canvas.drawCircle(Offset(head.dx + hr * 0.55, head.dy + hr * 0.32), hr * 0.15, fill);

    // ---- eyes
    final le = Offset(head.dx - hr * 0.38, head.dy + hr * 0.02);
    final re = Offset(head.dx + hr * 0.38, head.dy + hr * 0.02);
    final er = hr * 0.13;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.018
      ..color = _ink;
    void dot(Offset o, {bool sparkle = false}) {
      canvas.drawCircle(o, er, Paint()..color = _ink);
      canvas.drawCircle(o + Offset(-er * 0.35, -er * 0.35), er * (sparkle ? 0.45 : 0.32), Paint()..color = Colors.white);
    }

    void arc(Offset o) => canvas.drawArc(Rect.fromCenter(center: o + Offset(0, er * 0.4), width: er * 2.4, height: er * 2), math.pi, math.pi, false, line);
    switch (a.eyes) {
      case 'happy':
        arc(le);
        arc(re);
      case 'wink':
        dot(le);
        arc(re);
      case 'sparkle':
        dot(le, sparkle: true);
        dot(re, sparkle: true);
        _star(canvas, re + Offset(er * 1.6, -er * 1.6), er * 0.6, Paint()..color = const Color(0xFFFFC93C));
      default:
        dot(le);
        dot(re);
    }

    // ---- mouth
    final m = Offset(head.dx, head.dy + hr * 0.48);
    switch (a.mouth) {
      case 'grin':
        final path = Path()
          ..moveTo(m.dx - hr * 0.32, m.dy - hr * 0.05)
          ..quadraticBezierTo(m.dx, m.dy + hr * 0.42, m.dx + hr * 0.32, m.dy - hr * 0.05)
          ..close();
        canvas.drawPath(path, Paint()..color = const Color(0xFF8A2443));
        canvas.drawRect(Rect.fromLTRB(m.dx - hr * 0.22, m.dy - hr * 0.04, m.dx + hr * 0.22, m.dy + hr * 0.05), Paint()..color = Colors.white);
      case 'wow':
        canvas.drawOval(Rect.fromCenter(center: m + Offset(0, hr * 0.06), width: hr * 0.22, height: hr * 0.28), Paint()..color = const Color(0xFF8A2443));
      case 'tongue':
        canvas.drawArc(Rect.fromCenter(center: m - Offset(0, hr * 0.08), width: hr * 0.6, height: hr * 0.36), 0.15, math.pi - 0.3, false, line);
        canvas.drawOval(Rect.fromCenter(center: m + Offset(hr * 0.08, hr * 0.16), width: hr * 0.2, height: hr * 0.22), Paint()..color = const Color(0xFFFF6F91));
      default:
        canvas.drawArc(Rect.fromCenter(center: m - Offset(0, hr * 0.08), width: hr * 0.6, height: hr * 0.36), 0.15, math.pi - 0.3, false, line);
    }

    // ---- extras
    switch (a.item) {
      case 'glasses':
      case 'sunglasses':
        final dark = a.item == 'sunglasses';
        final frame = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.016
          ..color = _ink;
        for (final o in [le, re]) {
          final rect = Rect.fromCenter(center: o, width: er * 3.6, height: er * 3);
          if (dark) canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(er)), Paint()..color = const Color(0xE6202020));
          canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(er)), frame);
        }
        canvas.drawLine(le + Offset(er * 1.8, 0), re - Offset(er * 1.8, 0), frame);
      case 'medal':
        final o = p(0.5, 0.9);
        canvas.drawPath(
            Path()
              ..moveTo(o.dx - s * 0.06, p(0, 0.77).dy)
              ..lineTo(o.dx, o.dy)
              ..lineTo(o.dx + s * 0.06, p(0, 0.77).dy)
              ..close(),
            Paint()..color = const Color(0xFFD94570));
        canvas.drawCircle(o, s * 0.055, Paint()..color = const Color(0xFFFFC93C));
        _star(canvas, o, s * 0.03, Paint()..color = const Color(0xFFE0A800));
    }

    // ---- hats
    final hatTop = head.dy - hr * 1.0;
    switch (a.hat) {
      case 'cap':
        final capColor = Color.lerp(shirt, Colors.black, 0.1)!;
        canvas.drawArc(Rect.fromCenter(center: Offset(head.dx, hatTop + hr * 0.45), width: hr * 2.1, height: hr * 1.5), math.pi, math.pi, true,
            Paint()..color = capColor);
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTRB(head.dx - hr * 0.2, hatTop + hr * 0.36, head.dx + hr * 1.5, hatTop + hr * 0.56), Radius.circular(hr * 0.1)),
            Paint()..color = Color.lerp(capColor, Colors.black, 0.2)!);
      case 'headband':
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTRB(head.dx - hr * 1.0, head.dy - hr * 0.62, head.dx + hr * 1.0, head.dy - hr * 0.42), Radius.circular(hr * 0.1)),
            Paint()..color = const Color(0xFFD94570));
        canvas.drawCircle(Offset(head.dx + hr * 0.75, head.dy - hr * 0.6), hr * 0.16, Paint()..color = const Color(0xFFD94570));
      case 'flower':
        final o = Offset(head.dx + hr * 0.72, head.dy - hr * 0.7);
        for (var i = 0; i < 5; i++) {
          final t = i * 2 * math.pi / 5;
          canvas.drawCircle(o + Offset(math.cos(t), math.sin(t)) * hr * 0.17, hr * 0.13, Paint()..color = const Color(0xFFFF6F91));
        }
        canvas.drawCircle(o, hr * 0.1, Paint()..color = const Color(0xFFFFC93C));
      case 'grad':
        final board = Path()
          ..moveTo(head.dx, hatTop - hr * 0.25)
          ..lineTo(head.dx + hr * 1.2, hatTop + hr * 0.1)
          ..lineTo(head.dx, hatTop + hr * 0.42)
          ..lineTo(head.dx - hr * 1.2, hatTop + hr * 0.1)
          ..close();
        canvas.drawRect(Rect.fromLTRB(head.dx - hr * 0.6, hatTop + hr * 0.15, head.dx + hr * 0.6, hatTop + hr * 0.55), Paint()..color = _ink);
        canvas.drawPath(board, Paint()..color = const Color(0xFF3A3660));
        canvas.drawLine(Offset(head.dx, hatTop + hr * 0.08), Offset(head.dx + hr * 0.9, hatTop + hr * 0.5),
            Paint()
              ..strokeWidth = s * 0.012
              ..color = const Color(0xFFFFC93C));
        canvas.drawCircle(Offset(head.dx + hr * 0.9, hatTop + hr * 0.55), hr * 0.08, Paint()..color = const Color(0xFFFFC93C));
      case 'crown':
        final y0 = hatTop + hr * 0.3;
        final crown = Path()
          ..moveTo(head.dx - hr * 0.7, y0)
          ..lineTo(head.dx - hr * 0.8, y0 - hr * 0.55)
          ..lineTo(head.dx - hr * 0.35, y0 - hr * 0.25)
          ..lineTo(head.dx, y0 - hr * 0.7)
          ..lineTo(head.dx + hr * 0.35, y0 - hr * 0.25)
          ..lineTo(head.dx + hr * 0.8, y0 - hr * 0.55)
          ..lineTo(head.dx + hr * 0.7, y0)
          ..close();
        canvas.drawPath(crown, Paint()..color = const Color(0xFFFFC93C));
        canvas.drawPath(
            crown,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * 0.01
              ..color = const Color(0xFFE0A800));
        canvas.drawCircle(Offset(head.dx, y0 - hr * 0.2), hr * 0.09, Paint()..color = const Color(0xFFD94570));
    }
    canvas.restore();

    // ---- frame (outside the clip)
    if (a.frame != 'none') {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.06;
      final rect = Rect.fromCircle(center: c, radius: r - s * 0.03);
      ring.shader = a.frame == 'rainbow'
          ? const SweepGradient(colors: [
              Color(0xFFFF6F91),
              Color(0xFFFFC93C),
              Color(0xFF4CC46A),
              Color(0xFF22B8A7),
              Color(0xFF7B61FF),
              Color(0xFFFF6F91),
            ]).createShader(rect)
          : const LinearGradient(colors: [Color(0xFFFFE8A3), Color(0xFFE0A800), Color(0xFFFFC93C)]).createShader(rect);
      canvas.drawCircle(c, r - s * 0.03, ring);
    }
  }

  static void _star(Canvas canvas, Offset o, double radius, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final t = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? radius : radius * 0.45;
      final pt = o + Offset(math.cos(t), math.sin(t)) * rr;
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_AvatarPainter old) => old.a != a;
}

/// "Hi, Ana!" with the learner's avatar and achievements, at the top of Home.
/// Tap the avatar (or "Change my avatar") to open the avatar builder.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.name,
    required this.avatar,
    required this.onEditAvatar,
    this.report,
    this.trailing = const [],
    this.stats,
  });

  /// Shown under the name instead of the achievement chips (Home: streak, XP, coins, hearts).
  final Widget? stats;

  final String name;
  final Avatar avatar;
  final VoidCallback onEditAvatar;

  /// Stars, badges, streak and words (hidden while offline / loading).
  final ProgressReport? report;

  /// Buttons on the right (My Progress, Settings …).
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 520;
    final r = report;
    final streak = r?.quests?.streak ?? 0;
    final chips = r == null
        ? const <Widget>[]
        : <Widget>[
            _AchievementChip(emoji: '⭐', text: '${r.stars} stars'),
            _AchievementChip(emoji: '🏅', text: '${r.badgesEarned} of ${r.badges.length} badges'),
            _AchievementChip(emoji: '📖', text: '${r.wordsLearned} words'),
            if (streak > 0) _AchievementChip(emoji: '🔥', text: '$streak-day streak'),
          ];
    final latest = r?.badges.where((b) => b.earned).lastOrNull;
    return Semantics(
      container: true,
      label: 'Hi, $name!${r == null ? '' : ' ${r.stars} stars, ${r.badgesEarned} badges, ${r.wordsLearned} words learned.'}',
      child: Container(
        padding: EdgeInsets.all(narrow ? 14 : 20),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [BoxShadow(color: AppColors.line, offset: const Offset(0, 7))],
        ),
        child: Row(
          children: [
            Tooltip(
              message: 'Change my avatar',
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  AppLook.tap();
                  onEditAvatar();
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AvatarView(avatar: avatar, size: narrow ? 72 : 96, semanticLabel: '$name’s avatar. Tap to change it.'),
                    const Positioned(
                      right: -2,
                      bottom: -2,
                      child: CircleAvatar(radius: 15, backgroundColor: AppColors.teal, child: Icon(Icons.edit_rounded, size: 16, color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: narrow ? 12 : 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Hi, $name!', style: AppText.display(narrow ? 24 : 32), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (latest != null)
                    Text('Latest badge: ${latest.emoji} ${latest.title}',
                        style: AppText.body(narrow ? 14 : 16, color: AppColors.muted, weight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (stats != null) ...[
                    const SizedBox(height: 8),
                    stats!,
                  ] else if (chips.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, children: chips),
                  ],
                ],
              ),
            ),
            ...trailing,
          ],
        ),
      ),
    );
  }
}

class _AchievementChip extends StatelessWidget {
  const _AchievementChip({required this.emoji, required this.text});

  final String emoji;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(999)),
      child: Text('$emoji $text', style: AppText.body(14, color: AppColors.ink, weight: FontWeight.w800)),
    );
  }
}
