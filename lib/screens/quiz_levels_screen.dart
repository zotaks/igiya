import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/level_widgets.dart';
import '../widgets/responsive.dart';
import 'loading_view.dart';
import 'quiz_screen.dart';

/// Quiz difficulty, from easy to hard.
enum QuizLevel {
  easy('easy', 'Easy', 5, 2, 'Look at the picture, pick the word', 1, 90, AppColors.green, 0),
  medium('medium', 'Medium', 8, 3, 'Listen, then pick the word', 2, 120, AppColors.medium, 1),
  hard('hard', 'Hard', 10, 4, 'Read the word, no pictures to help', 3, 150, AppColors.hard, 2);

  const QuizLevel(this.key, this.label, this.questions, this.choices, this.description, this.stars, this.seconds, this.color, this._dark);

  /// Saved in the database as activity_results.difficulty.
  final String key;
  final String label;
  final int questions;
  final int choices;
  final String description;
  final int stars;

  /// Time limit for the whole quiz.
  final int seconds;
  final Color color;
  final int _dark;

  /// The deep color of this level (edges, text on its soft tint): it changes with the light / dark look.
  Color get dark => [AppColors.greenDark, AppColors.mediumDark, AppColors.hardDark][_dark];

  String get timeLabel {
    final m = seconds ~/ 60, s = seconds % 60;
    return s == 0 ? '$m min' : '$m:${s.toString().padLeft(2, '0')} min';
  }
}

class QuizLevelsScreen extends StatefulWidget {
  const QuizLevelsScreen({super.key});

  @override
  State<QuizLevelsScreen> createState() => _QuizLevelsScreenState();
}

class _QuizLevelsScreenState extends State<QuizLevelsScreen> {
  ProgressReport? _report;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final student = Services.session.student;
    if (student == null) return;
    try {
      await Services.api.syncPending();
      final r = await Services.api.progress(student.id); // also updates the level locks
      if (mounted) setState(() => _report = r);
    } catch (_) {
      // Offline: no "Best" tags; the locks this tablet remembers still apply.
    }
    if (mounted) await celebrateUnlocked(context);
  }

  @override
  Widget build(BuildContext context) {
    return WordsLoader(
      builder: (context) => IgiyaPage(
      fit: true,
        children: [
          const TopBar(title: 'Quizzes'),
          GiyaGuide(
            message: Services.locks.active
                ? 'Start with Easy! Get ${Services.locks.passRate}% or more to open the next level.'
                : 'Pick a level! Start with Easy, then try a harder one.',
          ),
          // One column in portrait; two or three side by side when wide.
          AdaptiveGrid(
            minItemWidth: 400,
            maxColumns: 3,
            spacing: 24,
            runSpacing: 28,
            children: [for (final level in QuizLevel.values) _levelCard(context, level)],
          ),
          Text(
            'Each quiz is timed. Answer before the clock runs out!',
            textAlign: TextAlign.center,
            style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _levelCard(BuildContext context, QuizLevel level) {
    final p = _report?.level(level.key);
    final locks = Services.locks;
    final open = locks.levelOpen(level.key);
    final passed = p?.passed ?? locks.level(level.key)?.passed ?? false;
    String? badge;
    Color? badgeColor;
    var badgeText = Colors.white;
    if (!open) {
      badge = '🔒 Locked';
      badgeColor = AppColors.muted;
    } else if (locks.active && passed) {
      badge = '✓ Passed${p?.bestPercent != null ? ' · ${p!.bestPercent}%' : ''}';
      badgeColor = AppColors.green;
    } else if (p != null) {
      if (p.tries > 0 && p.bestCorrect != null) {
        badge = 'Best: ${p.bestCorrect} / ${level.questions}';
        badgeColor = level.dark;
      } else {
        badge = 'New!';
        badgeColor = AppColors.yellow;
        badgeText = AppColors.ink;
      }
    }
    return MenuCard(
      title: level.label,
      subtitle: open ? level.description : 'Pass ${locks.levelNeeds(level.key)} with ${locks.passRate}% to open',
      chip: '${level.questions} questions · ${level.choices} choices · ${level.timeLabel}',
      chipColor: level.dark,
      badge: badge,
      badgeColor: badgeColor,
      badgeTextColor: badgeText,
      locked: !open,
      icon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < level.stars; i++) const Icon(Icons.star_rounded, color: AppColors.yellow, size: 44)],
      ),
      color: level.color,
      edge: level.dark,
      onTap: () async {
        if (!open) {
          await showLevelLocked(context, level.label);
          return;
        }
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuizScreen(level: level)));
        _loadProgress();
      },
    );
  }
}
