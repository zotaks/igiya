import 'dart:async';

import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';

/// 🔥 streak · ⚡ XP · 🪙 coins · ❤️ hearts, live from [GameService] (Home and the Word Map).
class GameStatsRow extends StatelessWidget {
  const GameStatsRow({super.key, this.onStreak, this.onHearts, this.compact = false});

  final VoidCallback? onStreak;
  final VoidCallback? onHearts;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final g = Services.game;
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) => Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StreakFlame(days: g.streak, lit: g.playedToday, onTap: onStreak, compact: compact),
          StatChip(emoji: '⚡', text: '${g.xp} XP', tooltip: 'XP: 10 for every right answer, more for stars', compact: compact),
          StatChip(emoji: '🪙', text: '${g.coins}', tooltip: 'Coins: spend them on avatar colors', compact: compact),
          StatChip(
            emoji: '❤️',
            text: '${g.hearts}',
            tooltip: 'Hearts for the Word Map: one comes back every 10 minutes',
            compact: compact,
            onTap: onHearts,
          ),
        ],
      ),
    );
  }
}

class StatChip extends StatelessWidget {
  const StatChip({super.key, required this.emoji, required this.text, this.tooltip, this.onTap, this.compact = false, Color? color}) : _color = color;

  final String emoji;
  final String text;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool compact;
  final Color? _color;
  Color get color => _color ?? AppColors.cream;

  @override
  Widget build(BuildContext context) {
    final chip = Material(
      color: color,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 4 : 6),
          child: Text('$emoji $text', style: AppText.body(compact ? 14 : 16, weight: FontWeight.w800)),
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip!, child: chip);
  }
}

/// The streak flame: orange and gently pulsing when today counts, grey when today has no answer yet.
class StreakFlame extends StatefulWidget {
  const StreakFlame({super.key, required this.days, required this.lit, this.onTap, this.compact = false});

  final int days;
  final bool lit;
  final VoidCallback? onTap;
  final bool compact;

  @override
  State<StreakFlame> createState() => _StreakFlameState();
}

class _StreakFlameState extends State<StreakFlame> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant StreakFlame oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.lit && widget.days > 0 && AppLook.animations) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lit = widget.lit && widget.days > 0;
    return Tooltip(
      message: lit ? '${widget.days}-day streak! Come back tomorrow.' : 'Answer one question today to keep your streak',
      child: Material(
        color: lit ? AppColors.orangeLight : AppColors.soft,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: widget.onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 10 : 12, vertical: widget.compact ? 4 : 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: Tween(begin: 1.0, end: 1.18).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
                  child: Opacity(opacity: lit ? 1 : 0.45, child: Text('🔥', style: TextStyle(fontSize: widget.compact ? 15 : 18))),
                ),
                const SizedBox(width: 4),
                Text('${widget.days}',
                    style: AppText.body(widget.compact ? 14 : 16, color: lit ? AppColors.orangeDark : AppColors.muted, weight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Streak milestones, the same as the server's badges (game_lib.php STREAK_MILESTONES).
const streakMilestones = [(3, 'On fire'), (7, 'Week of fire'), (14, 'Two-week blaze'), (30, 'Monthly flame'), (100, 'Legend flame')];

/// "🔥 5-day streak": the flame, the next badge and how streaks work.
Future<void> showStreakSheet(BuildContext context) {
  final g = Services.game;
  final next = streakMilestones.where((m) => m.$1 > g.streak).firstOrNull;
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('🔥', style: TextStyle(fontSize: 72, color: g.playedToday ? null : Colors.grey)),
            Text('${g.streak}-day streak', style: AppText.display(34)),
            const SizedBox(height: 6),
            Text(
              g.playedToday ? 'You played today. Come back tomorrow to keep the fire going!' : 'Answer one question today to keep your streak!',
              textAlign: TextAlign.center,
              style: AppText.body(19, color: AppColors.muted, weight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (final (days, title) in streakMilestones)
                  _MilestoneBadge(days: days, title: title, earned: g.bestStreak >= days),
              ],
            ),
            if (next != null) ...[
              const SizedBox(height: 14),
              Text('${next.$1 - g.streak} more ${next.$1 - g.streak == 1 ? 'day' : 'days'} to the “${next.$2}” badge',
                  style: AppText.body(18, color: AppColors.orangeDark, weight: FontWeight.w800)),
            ],
            Text('Longest streak: ${g.bestStreak} ${g.bestStreak == 1 ? 'day' : 'days'}',
                style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
          ],
        ),
      ),
    ),
  );
}

class _MilestoneBadge extends StatelessWidget {
  const _MilestoneBadge({required this.days, required this.title, required this.earned});

  final int days;
  final String title;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '$title: $days days in a row',
      child: Container(
        width: 74,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: earned ? AppColors.orangeLight : AppColors.soft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: earned ? AppColors.orange : AppColors.line, width: 3),
        ),
        child: Column(
          children: [
            Opacity(opacity: earned ? 1 : 0.35, child: const Text('🔥', style: TextStyle(fontSize: 26))),
            Text('$days', style: AppText.display(20, color: earned ? AppColors.orangeDark : AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

/// The first answer of the day: a flame pops in at the top, "🔥 5-day streak!" (like TikTok's streaks).
class StreakToast {
  StreakToast._();

  static void show(OverlayState overlay, int days) {
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => _StreakToastView(days: days, onDone: () => entry.remove()));
    overlay.insert(entry);
  }
}

class _StreakToastView extends StatefulWidget {
  const _StreakToastView({required this.days, required this.onDone});

  final int days;
  final VoidCallback onDone;

  @override
  State<_StreakToastView> createState() => _StreakToastViewState();
}

class _StreakToastViewState extends State<_StreakToastView> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final milestone = streakMilestones.where((m) => m.$1 == widget.days).firstOrNull;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 16,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            final v = _c.value;
            final inT = Curves.elasticOut.transform((v / 0.3).clamp(0, 1));
            final out = v > 0.85 ? (1 - (v - 0.85) / 0.15) : 1.0;
            return Opacity(
              opacity: out.clamp(0, 1),
              child: Transform.scale(scale: AppLook.animations ? 0.4 + 0.6 * inT : 1, child: child),
            );
          },
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFF9F1C), Color(0xFFFF5E62)]),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [BoxShadow(color: Color(0x55A84C10), blurRadius: 20, offset: Offset(0, 8))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🔥', style: TextStyle(fontSize: 40)),
                    const SizedBox(width: 10),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${widget.days}-day streak!', style: AppText.display(28, color: Colors.white)),
                        Text(milestone != null ? 'New badge: ${milestone.$2}' : 'See you tomorrow!',
                            style: AppText.body(16, color: Colors.white, weight: FontWeight.w800)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Five hearts in a row (the Word Map's lives).
class HeartsRow extends StatelessWidget {
  const HeartsRow({super.key, required this.hearts, this.size = 26});

  final int hearts;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$hearts of ${GameService.maxHearts} hearts',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < GameService.maxHearts; i++)
              AnimatedScale(
                duration: AppLook.duration(250),
                scale: i < hearts ? 1 : 0.8,
                child: Icon(i < hearts ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: i < hearts ? AppColors.red : AppColors.lockedEdge, size: size),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Next heart in 7:12" while hearts are not full (refreshes every second).
class NextHeartText extends StatefulWidget {
  const NextHeartText({super.key, this.style});

  final TextStyle? style;

  @override
  State<NextHeartText> createState() => _NextHeartTextState();
}

class _NextHeartTextState extends State<NextHeartText> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = Services.game.nextHeartIn;
    if (left == null) return Text('Hearts are full!', style: widget.style);
    final m = left.inMinutes;
    final s = (left.inSeconds % 60).toString().padLeft(2, '0');
    return Text('Next heart in $m:$s', style: widget.style);
  }
}
