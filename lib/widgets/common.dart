import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../services/services.dart';
import 'owl.dart';
import 'responsive.dart';

const _softShadow = [BoxShadow(color: Color(0x1A59401A), blurRadius: 24, offset: Offset(0, 8))];

/// Page wrapper: cream background with two soft color blobs, centered content,
/// scrolls on small screens. In portrait it is one comfortable column; in landscape
/// (or on a wide screen) it spreads over the whole width ([pageMaxWidth]), and the
/// screens arrange their parts side by side with AdaptiveGrid / SplitView.
class IgiyaPage extends StatelessWidget {
  const IgiyaPage({super.key, required this.children, this.bottom, this.maxWidth, this.fit = false});

  final List<Widget> children;
  final Widget? bottom;

  /// Override the content width (default: [pageMaxWidth]).
  final double? maxWidth;

  /// Kept for compatibility with existing screens. All pages now scroll rather
  /// than shrinking their text, controls, and hit targets to fit a single frame.
  final bool fit;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 520;
    final short = context.isShort;
    final horizontal = narrow ? 16.0 : (size.width < 900 ? 24.0 : 40.0);
    final vertical = short ? 16.0 : (narrow ? 20.0 : 36.0);
    return Scaffold(
      // Keep the content above the keyboard while preserving scroll access.
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          if (AppLook.decorations)
            Positioned(
              top: 0, left: 0, right: 0, height: 220,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.dark ? const Color(0xFF26305C) : const Color(0xFFB9E8FF),
                        AppColors.background,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (AppLook.decorations)
            Positioned(
              top: -150, right: -130,
              child: IgnorePointer(
                child: Container(
                  width: 320, height: 320,
                  decoration: BoxDecoration(
                    color: AppColors.yellow.withAlpha(41),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          if (AppLook.decorations)
            Positioned(
              bottom: -90, left: -120,
              child: IgnorePointer(
                child: Container(
                  width: 260, height: 260,
                  decoration: BoxDecoration(
                    color: AppColors.aqua.withAlpha(26),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth ?? pageMaxWidth(context)),
                child: ListView(
                  primary: false,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(horizontal, vertical, horizontal, vertical + 24),
                  children: [
                    for (var i = 0; i < children.length; i++) ...[
                      if (i > 0) SizedBox(height: narrow || short ? 16 : 24),
                      children[i],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<String?>(
            valueListenable: Services.audio.voiceNotice,
            builder: (_, notice, __) => notice == null
                ? const SizedBox.shrink()
                : SafeArea(
                    top: false,
                    child: Material(
                      color: AppColors.orangeLight,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(notice, textAlign: TextAlign.center, style: AppText.body(16)),
                      ),
                    ),
                  ),
          ),
          if (bottom != null)
            SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 12),
              child: bottom!,
            ),
        ],
      ),
    );
  }
}

/// Back button + title + optional pill on the right.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.trailing, this.onBack});

  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Row(
      children: [
        RoundIconButton(
          icon: Icons.arrow_back_ios_new_rounded,
          tooltip: 'Back',
          size: narrow ? 52 : 60,
          onPressed: onBack ?? () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 16),
        Expanded(child: Text(title, style: AppText.display(narrow ? 30 : 42), overflow: TextOverflow.ellipsis)),
        if (trailing != null) ...[const SizedBox(width: 8), Flexible(child: Align(alignment: Alignment.centerRight, child: trailing!))],
      ],
    );
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onPressed, this.tooltip, this.size = 60, Color? color}) : _color = color;

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color? _color;
  Color get color => _color ?? AppColors.ink;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: AppColors.card, shape: BoxShape.circle, boxShadow: _softShadow),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed == null
                ? null
                : () {
                    AppLook.tap();
                    onPressed!();
                  },
            child: Icon(icon, color: color, size: size * 0.42),
          ),
        ),
      ),
    );
  }
}

/// Small rounded label, e.g. "2 of 5" or "Online".
/// Top-bar counters use the white style: `Pill.counter('2 of 5', color: ...)`.
class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    Color? background,
    Color? color,
    this.dot = false,
    this.icon,
    this.iconColor,
    this.shadow = false,
    this.fontSize = 17,
  })  : _background = background,
        _color = color;

  /// White pill with a soft shadow, used on the right of the top bar.
  const Pill.counter(this.text, {super.key, Color? color, this.icon, this.iconColor})
      : _background = Colors.white,
        _color = color,
        dot = false,
        shadow = true,
        fontSize = 18;

  final String text;
  final Color? _background;
  final Color? _color;
  Color get background => AppColors.surface(_background ?? AppColors.tealLight);
  Color get color => _color ?? AppColors.tealDark;
  final bool dot;
  final IconData? icon;
  final Color? iconColor;
  final bool shadow;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: shadow ? 10 : 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        boxShadow: shadow ? _softShadow : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
          ],
          if (icon != null) ...[
            Icon(icon, size: fontSize + 4, color: iconColor ?? color),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(text, style: AppText.body(fontSize, color: color, weight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

/// White speech bubble with a little tail pointing at Giya.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.child, this.tailOnTop = false, this.padding = const EdgeInsets.symmetric(horizontal: 22, vertical: 16)});

  final Widget child;
  final bool tailOnTop;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: padding,
          decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(24), boxShadow: _softShadow),
          child: child,
        ),
        if (tailOnTop)
          Positioned(
            top: -13,
            left: 0,
            right: 0,
            height: 14,
            child: Center(child: CustomPaint(size: const Size(28, 14), painter: _TailPainter(up: true))),
          )
        else
          Positioned(
            left: -13,
            top: 0,
            bottom: 0,
            width: 14,
            child: Center(child: CustomPaint(size: const Size(14, 26), painter: _TailPainter(up: false))),
          ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  _TailPainter({required this.up});

  final bool up;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (up) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..close();
    } else {
      path
        ..moveTo(size.width, 0)
        ..lineTo(0, size.height / 2)
        ..lineTo(size.width, size.height)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = AppColors.card);
  }

  @override
  bool shouldRepaint(covariant _TailPainter oldDelegate) => true; // cheap; follows the light / dark look
}

/// Giya + speech bubble.
class GiyaGuide extends StatelessWidget {
  const GiyaGuide({super.key, required this.message, this.boldLead});

  final String message;
  final String? boldLead;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Row(
      children: [
        Owl(size: narrow ? 64 : 92),
        SizedBox(width: narrow ? 18 : 26),
        Expanded(
          child: SpeechBubble(
            child: Text.rich(
              TextSpan(children: [
                if (boldLead != null)
                  TextSpan(text: '$boldLead ', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.tealDark)),
                TextSpan(text: message),
              ]),
              style: AppText.body(narrow ? 18 : 22),
            ),
          ),
        ),
      ],
    );
  }
}

/// White card with the soft bottom edge used across the app.
class IgiyaCard extends StatelessWidget {
  const IgiyaCard({super.key, required this.child, this.padding = const EdgeInsets.all(28), Color? color, Color? edge})
      : _color = color,
        _edge = edge;

  final Widget child;
  final EdgeInsets padding;
  final Color? _color;
  final Color? _edge;
  Color get color => AppColors.surface(_color ?? Colors.white);
  Color get edge => AppColors.edgeOf(color, _edge ?? AppColors.line);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 8))],
      ),
      child: child,
    );
  }
}

/// Big chunky button with a colored bottom edge (pressed = moves down).
class BigButton extends StatefulWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.iconRight = false,
    this.color = AppColors.yellow,
    this.edge = AppColors.yellowDark,
    this.textColor,
    this.height = 84,
    this.fontSize,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Put the icon after the label (e.g. an arrow on "Next word").
  final bool iconRight;
  final Color color;
  final Color edge;

  /// Text and icon color; by default dark on bright buttons and light on the others.
  final Color? textColor;
  final double height;
  final double? fontSize;

  @override
  State<BigButton> createState() => _BigButtonState();
}

class _BigButtonState extends State<BigButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final bg = enabled ? AppColors.surface(widget.color) : (AppColors.dark ? AppColors.lockedFill : const Color(0xFFEFE7D6));
    final fg = enabled
        ? (widget.textColor == null || (AppColors.dark && widget.textColor == AppColors.ink && widget.color != Colors.white)
            ? AppColors.textOn(widget.color)
            : widget.textColor!)
        : (AppColors.dark ? AppColors.hint : const Color(0xFF8C8574));
    final edge = AppColors.edgeOf(widget.color, widget.edge);
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final size = widget.fontSize ?? (narrow ? 24 : 30);
    final icon = widget.icon == null ? null : Icon(widget.icon, color: fg, size: size + 4);
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: widget.onPressed == null
            ? null
            : () {
                AppLook.tap();
                widget.onPressed!();
              },
        child: AnimatedContainer(
          duration: AppLook.duration(80),
          height: widget.height,
          transform: Matrix4.translationValues(0, _down ? 6 : 0, 0),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(28),
            boxShadow: enabled && !_down ? [BoxShadow(color: edge, offset: const Offset(0, 7))] : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null && !widget.iconRight) ...[icon, const SizedBox(width: 10)],
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.label, style: AppText.display(size, color: fg)))),
              if (icon != null && widget.iconRight) ...[const SizedBox(width: 10), icon],
            ],
          ),
        ),
      ),
    );
  }
}

/// Large colored menu card (Home, Activities, Quiz levels).
class MenuCard extends StatelessWidget {
  const MenuCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.edge,
    required this.onTap,
    this.textColor = Colors.white,
    this.arrowColor,
    this.chip,
    this.chipColor,
    this.badge,
    this.badgeColor,
    this.badgeTextColor = Colors.white,
    this.locked = false,
  });

  final String title;
  final String subtitle;
  final Widget icon;

  /// Greyed out with a lock instead of the arrow (locked levels). Still tappable,
  /// so the screen can explain how to open it.
  final bool locked;
  final Color color;
  final Color edge;
  final Color textColor;
  final Color? arrowColor;

  /// Small white label under the subtitle, e.g. "5 questions · 2 choices".
  final String? chip;
  final Color? chipColor;

  /// Tag in the top-right corner, e.g. "Best: 5 / 5" or "New!".
  final String? badge;
  final Color? badgeColor;
  final Color badgeTextColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        // Sizes follow the card's own width, so cards in 2–3 columns (landscape) get the compact look.
        builder: (context, box) => _card(context, box.maxWidth < 520 || MediaQuery.sizeOf(context).width < 520),
      );

  Widget _card(BuildContext context, bool narrow) {
    final iconSize = narrow ? 72.0 : 108.0;
    final arrowSize = narrow ? 44.0 : 60.0;
    final radius = BorderRadius.circular(34);
    final color = locked ? AppColors.lockedFill : this.color;
    final edge = locked ? AppColors.lockedEdge : AppColors.edgeOf(color, this.edge);
    final textColor = locked ? AppColors.muted : this.textColor;
    return Semantics(
      button: true,
      label: '$title. ${locked ? 'Locked. ' : ''}$subtitle${badge != null ? '. $badge' : ''}',
      excludeSemantics: true,
      // The bottom edge is painted OUTSIDE the Material, so the Material can't clip it.
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 9))]),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              AppLook.tap();
              onTap();
            },
            borderRadius: radius,
            child: Ink(
              padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 26, vertical: narrow ? 18 : 26),
              decoration: BoxDecoration(color: color, borderRadius: radius),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Row(
                    children: [
                      Container(
                        width: iconSize,
                        height: iconSize,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: Opacity(
                          opacity: locked ? 0.4 : 1,
                          child: FittedBox(child: Padding(padding: const EdgeInsets.all(14), child: icon)),
                        ),
                      ),
                      SizedBox(width: narrow ? 14 : 26),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: AppText.display(narrow ? 28 : 42, color: textColor)),
                            const SizedBox(height: 2),
                            Text(subtitle, style: AppText.body(narrow ? 16 : 21, color: textColor.withAlpha(235))),
                            if (chip != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                                child: Text(chip!, style: AppText.body(15, color: AppColors.dark ? AppColors.onBright : (chipColor ?? edge), weight: FontWeight.w800)),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: arrowSize,
                        height: arrowSize,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: locked
                            ? Icon(Icons.lock_rounded, color: AppColors.muted, size: arrowSize * 0.5)
                            : Icon(Icons.chevron_right_rounded, color: arrowColor ?? color, size: arrowSize * 0.66),
                      ),
                    ],
                  ),
                  if (badge != null)
                    Positioned(
                      top: narrow ? -10 : -12,
                      right: arrowSize + 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: badgeColor ?? edge, borderRadius: BorderRadius.circular(999)),
                        child: Text(badge!, style: AppText.body(14, color: badgeTextColor, weight: FontWeight.w800)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin rounded progress bar (topic cards, My Progress, quiz progress).
class ProgressTrack extends StatelessWidget {
  const ProgressTrack({super.key, required this.value, required this.color, this.height = 10, Color? background, this.semanticsLabel})
      : _background = background;

  final double value;
  final Color color;
  final double height;
  final Color? _background;
  Color get background => _background ?? AppColors.soft;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0).toDouble(),
          minHeight: height,
          backgroundColor: background,
          color: color,
        ),
      ),
    );
  }
}

/// Round colored circle with an icon, emoji or short text inside.
class IconCircle extends StatelessWidget {
  const IconCircle({super.key, required this.size, required this.background, this.icon, this.iconColor = Colors.white, this.emoji});

  final double size;
  final Color background;
  final IconData? icon;
  final Color iconColor;
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: emoji != null
          ? Text(emoji!, style: TextStyle(fontSize: size * 0.5, height: 1.1))
          : Icon(icon, color: iconColor, size: size * 0.6),
    );
  }
}

/// Row of stars, e.g. 4 of 5.
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.filled, required this.total, this.size = 44});

  final int filled;
  final int total;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$filled of $total stars',
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          for (var i = 0; i < total; i++)
            Icon(Icons.star_rounded, size: size, color: i < filled ? AppColors.yellow : AppColors.line),
        ],
      ),
    );
  }
}

/// Green "Maong!" / orange "Try again" bar under a question.
class FeedbackBar extends StatelessWidget {
  const FeedbackBar({super.key, required this.good, required this.message, required this.buttonLabel, required this.onPressed});

  final bool good;
  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.all(narrow ? 14 : 22),
        decoration: BoxDecoration(
          color: good ? AppColors.greenLight : AppColors.orangeLight,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          children: [
            IconCircle(
              size: narrow ? 44 : 56,
              background: good ? AppColors.green : AppColors.orange,
              icon: good ? Icons.check_rounded : Icons.replay_rounded,
            ),
            SizedBox(width: narrow ? 12 : 16),
            Expanded(
              child: Text(message,
                  style: AppText.body(narrow ? 18 : 22, color: good ? AppColors.greenDark : AppColors.feedbackOrangeInk, weight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: narrow ? 120 : 170,
              child: BigButton(
                label: buttonLabel,
                onPressed: onPressed,
                height: 62,
                fontSize: narrow ? 20 : 26,
                color: good ? AppColors.green : AppColors.orange,
                edge: good ? AppColors.greenDark : AppColors.orangeDark,
                textColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iGiya logo text.
class IgiyaLogo extends StatelessWidget {
  const IgiyaLogo({super.key, this.size, this.showTagline = true});

  final double? size;
  final bool showTagline;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    const letters = 'iGiya';
    return Column(
      children: [
        Semantics(
          label: 'iGiya',
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(children: [
              for (var i = 0; i < letters.length; i++)
                TextSpan(text: letters[i], style: TextStyle(color: AppColors.logo[i])),
            ]),
            style: AppText.display(size ?? (narrow ? 84 : 120)),
          ),
        ),
        if (showTagline)
          Text('Learn to read Pangasinan!', style: AppText.display(narrow ? 22 : 28, color: AppColors.muted, weight: FontWeight.w600)),
      ],
    );
  }
}
