import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';

/// Rewards: earned badges in color, the rest greyed out with how far to go.
class BadgeGrid extends StatelessWidget {
  const BadgeGrid({super.key, required this.badges, this.compact = false});

  final List<RewardBadge> badges;

  /// Smaller tiles (Teacher Dashboard).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final tileWidth = compact ? 104.0 : (narrow ? 100.0 : 132.0);
    return Wrap(
      spacing: 12,
      runSpacing: 14,
      children: [for (final b in badges) SizedBox(width: tileWidth, child: _BadgeTile(badge: b, compact: compact))],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.compact});

  final RewardBadge badge;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final b = badge;
    final size = compact ? 52.0 : 66.0;
    return Semantics(
      label: '${b.title}: ${b.description}. ${b.earned ? 'Earned' : '${b.progress} of ${b.goal}'}',
      excludeSemantics: true,
      child: Tooltip(
        message: b.description,
        child: Column(
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: b.earned ? AppColors.cream : AppColors.soft,
                shape: BoxShape.circle,
                border: Border.all(color: b.earned ? AppColors.yellow : AppColors.line, width: 3),
              ),
              child: Opacity(
                opacity: b.earned ? 1 : 0.35,
                child: Text(b.emoji, style: TextStyle(fontSize: size * 0.48, height: 1.1)),
              ),
            ),
            const SizedBox(height: 6),
            Text(b.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: AppText.body(compact ? 13 : 15, color: b.earned ? AppColors.ink : AppColors.muted, weight: FontWeight.w800)),
            Text(
              b.earned ? 'Earned!' : '${b.progress} / ${b.goal}',
              style: AppText.body(compact ? 12 : 13, color: b.earned ? AppColors.greenDark : AppColors.muted, weight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
