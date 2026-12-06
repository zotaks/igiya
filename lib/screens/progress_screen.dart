import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/library_widgets.dart';
import '../widgets/avatar_widgets.dart';
import '../widgets/badge_widgets.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import 'avatar_screen.dart';
import 'quiz_levels_screen.dart';
import 'smart_review_screen.dart';
import '../widgets/owl_loader.dart';

/// My Progress: words learned, stars, days played, topics, activities, quiz scores.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  late Future<ProgressReport> _future = _load();

  Future<ProgressReport> _load() async {
    final student = Services.session.student;
    if (student == null) throw ApiException('Please log in first.');
    await Services.api.syncPending();
    return Services.api.progress(student.id);
  }

  /// Opens a game from My Progress; the report is read again when the child comes back.
  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ProgressReport>(
      future: _future,
      builder: (context, snap) {
        // While reading it again, keep showing the last report.
        if (snap.connectionState != ConnectionState.done && !snap.hasData) {
          return const IgiyaPage(children: [
            TopBar(title: 'My Progress'),
            Center(child: OwlLoader())
          ]);
        }
        if (snap.hasError) {
          return IgiyaPage(children: [
            const TopBar(title: 'My Progress'),
            Text('${snap.error}',
                style: AppText.body(20, color: AppColors.redDark)),
            BigButton(
                label: 'Try again',
                onPressed: () => setState(() {
                      _future = _load();
                    })),
          ]);
        }
        return _Report(report: snap.data!, onOpen: _open);
      },
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report, required this.onOpen});

  final ProgressReport report;

  /// Opens a screen and refreshes the report afterwards.
  final Future<void> Function(Widget screen) onOpen;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final narrow = context.isNarrow;
    final student = Services.session.student;
    final name =
        r.studentName.isNotEmpty ? r.studentName : (student?.name ?? '');
    final badges = r.badges.isEmpty
        ? null
        : IgiyaCard(
            padding: EdgeInsets.all(narrow ? 20 : 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: Text('My badges', style: AppText.display(30))),
                    Pill('${r.badgesEarned} of ${r.badges.length}',
                        background: AppColors.cream,
                        color: AppColors.yellowInk,
                        fontSize: 16),
                  ],
                ),
                const SizedBox(height: 16),
                BadgeGrid(badges: r.badges),
              ],
            ),
          );
    final pronunciation = r.pronunciationAvg == null &&
            !r.review.any((w) => !w.isNew)
        ? null
        : IgiyaCard(
            padding: EdgeInsets.all(narrow ? 20 : 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r.pronunciationAvg != null) ...[
                  Row(
                    children: [
                      IconCircle(
                          size: 48,
                          background: AppColors.pinkLight,
                          emoji: '🎤'),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Say It! pronunciation',
                            style: AppText.display(24)),
                      ),
                      // Stars, not a percentage: children see how they are doing without a discouraging number.
                      StarRow(
                          filled: _sayItStars(r.pronunciationAvg!),
                          total: 3,
                          size: 30),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 60, top: 2),
                    child: Text(
                        'Giya listened ${r.pronunciationTries} ${r.pronunciationTries == 1 ? 'time' : 'times'}. '
                        '${_sayItStars(r.pronunciationAvg!) >= 2 ? 'Great talking!' : 'Keep practising, you are learning!'}',
                        style: AppText.body(15,
                            color: AppColors.muted, weight: FontWeight.w600)),
                  ),
                ],
                if (r.review.any((w) => !w.isNew)) ...[
                  if (r.pronunciationAvg != null)
                    Divider(height: 28, color: AppColors.line, thickness: 2),
                  Text('Words to practise', style: AppText.display(24)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final w in r.review.where((w) => !w.isNew))
                        Pill(w.pangasinan,
                            background: AppColors.purpleLight,
                            color: AppColors.purpleDark,
                            fontSize: 17),
                    ],
                  ),
                  const SizedBox(height: 16),
                  BigButton(
                    label: 'Smart Review',
                    icon: Icons.auto_awesome_rounded,
                    color: AppColors.purple,
                    edge: AppColors.purpleDark,
                    textColor: Colors.white,
                    height: 64,
                    fontSize: 24,
                    onPressed: () => onOpen(const SmartReviewScreen()),
                  ),
                ],
              ],
            ),
          );
    final categories = _byCategory(r);
    return IgiyaPage(
      children: [
        const TopBar(title: 'My Progress'),
        _AvatarHeader(
          name: name,
          avatar: student?.avatar ?? r.avatar ?? Avatar.starter,
          onEdit: () => onOpen(const AvatarScreen()),
        ),
        AdaptiveGrid(
          minItemWidth: 150,
          maxColumns: 3,
          spacing: 20,
          runSpacing: 22,
          children: [
            _Stat(
                emoji: '📖',
                background: AppColors.cream,
                label: 'Words learned',
                value: '${r.wordsLearned}'),
            _Stat(
                emoji: '⭐',
                background: AppColors.orangeLight,
                label: 'Stars earned',
                value: '${r.stars}'),
            _Stat(
                emoji: '🔥',
                background: AppColors.pinkLight,
                label: 'Days played',
                value: '${r.daysPlayed}'),
          ],
        ),
        // How many words iGiya has, and how many more are waiting for a native speaker's recording.
        const LibraryCard(),
        // Two columns when wide (badges, games and quizzes | voice and words), one in portrait.
        SplitView(
          start: GapColumn(
            gap: narrow ? 16 : 24,
            children: [
              if (badges != null) badges,
              Text('Activities', style: AppText.display(30)),
              AdaptiveGrid(
                minItemWidth: 150,
                maxColumns: 3,
                spacing: 20,
                runSpacing: 22,
                children: [
                  _ActivityBox(
                      label: 'Listen & Find',
                      icon: Icons.headphones_rounded,
                      correct: r.activity(Activity.listenFind).correct,
                      color: AppColors.teal,
                      edge: AppColors.tealDark),
                  _ActivityBox(
                      label: 'Say It!',
                      icon: Icons.mic_rounded,
                      correct: r.activity(Activity.sayIt).correct,
                      color: AppColors.pink,
                      edge: AppColors.pinkDark),
                  _ActivityBox(
                      label: 'Build the Word',
                      icon: Icons.extension_rounded,
                      correct: r.activity(Activity.buildWord).correct,
                      color: AppColors.yellow,
                      edge: AppColors.yellowDark,
                      textColor: AppColors.onBright),
                  _ActivityBox(
                      label: 'Memory Match',
                      icon: Icons.style_rounded,
                      correct: r.activity(Activity.memoryMatch).correct,
                      color: AppColors.purple,
                      edge: AppColors.purpleDark),
                  _ActivityBox(
                      label: 'Animal Sounds',
                      icon: Icons.pets_rounded,
                      correct: r.activity(Activity.animalSounds).correct,
                      color: AppColors.orange,
                      edge: AppColors.orangeDark),
                  _ActivityBox(
                      label: 'Yes or No',
                      icon: Icons.thumbs_up_down_rounded,
                      correct: r.activity(Activity.yesNo).correct,
                      color: AppColors.green,
                      edge: AppColors.greenDark),
                ],
              ),
              Text('Quizzes', style: AppText.display(30)),
              IgiyaCard(
                padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 18 : 28, vertical: 12),
                child: Column(
                  children: [
                    for (final level in QuizLevel.values)
                      _QuizRow(
                          level: level,
                          progress: r.level(level.key),
                          lockActive: r.rules.lockLevels,
                          onOpen: onOpen),
                  ],
                ),
              ),
            ],
          ),
          end: GapColumn(
            gap: narrow ? 16 : 24,
            children: [
              if (pronunciation != null) pronunciation,
              // ~110 lessons: one bar per category (Animals, Body, …) instead of one per lesson.
              IgiyaCard(
                padding: EdgeInsets.all(narrow ? 20 : 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Words by topic', style: AppText.display(30)),
                    const SizedBox(height: 14),
                    for (var i = 0; i < categories.length; i++)
                      _CategoryRow(
                        progress: categories[i],
                        color:
                            AppColors.topicBars[i % AppColors.topicBars.length],
                        locked: r.rules.lockLevels && !categories[i].anyOpen,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Sums the lessons' words per category, in lesson order.
  static List<_CategoryProgress> _byCategory(ProgressReport r) {
    final categoryOf = {
      for (final t in Services.words.topics) t.id: t.category
    };
    final byName = <String, _CategoryProgress>{};
    for (final t in r.topics) {
      // Words not loaded: "Animals 2" → "Animals".
      final name =
          categoryOf[t.topicId] ?? t.name.replaceFirst(RegExp(r'\s+\d+$'), '');
      final c = byName[name] ??= _CategoryProgress(name);
      c.learned += t.learned;
      c.total += t.total;
      c.lessons++;
      if (t.unlocked) c.anyOpen = true;
    }
    return byName.values.toList();
  }
}

class _CategoryProgress {
  _CategoryProgress(this.name);

  final String name;
  int learned = 0;
  int total = 0;
  int lessons = 0;
  bool anyOpen = false;
}

/// "Animals  ━━━━━──  23/40"
class _CategoryRow extends StatelessWidget {
  const _CategoryRow(
      {required this.progress, required this.color, required this.locked});

  final _CategoryProgress progress;
  final Color color;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final c = progress;
    final narrow = context.isNarrow;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: narrow ? 110 : 170,
            child: Text(
              '${locked ? '🔒 ' : ''}${c.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(narrow ? 17 : 19,
                  weight: FontWeight.w800,
                  color: locked ? AppColors.muted : AppColors.ink),
            ),
          ),
          Expanded(
            child: ProgressTrack(
              value: c.total == 0 ? 0 : c.learned / c.total,
              color: color,
              height: 16,
              semanticsLabel:
                  '${c.name}: ${c.learned} of ${c.total} words, ${c.lessons} ${c.lessons == 1 ? 'lesson' : 'lessons'}',
            ),
          ),
          SizedBox(
            width: 80,
            child: Text('${c.learned}/${c.total}',
                maxLines: 1,
                textAlign: TextAlign.right,
                style: AppText.body(narrow ? 16 : 18,
                    color: AppColors.muted, weight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

/// The learner's avatar and name, with "Change my avatar".
class _AvatarHeader extends StatelessWidget {
  const _AvatarHeader(
      {required this.name, required this.avatar, required this.onEdit});

  final String name;
  final Avatar avatar;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final narrow = context.isNarrow;
    return IgiyaCard(
      padding: EdgeInsets.all(narrow ? 16 : 24),
      child: Row(
        children: [
          Tooltip(
            message: 'Change my avatar',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                AppLook.tap();
                onEdit();
              },
              child: AvatarView(
                  avatar: avatar,
                  size: narrow ? 72 : 104,
                  semanticLabel: '$name’s avatar. Tap to change it.'),
            ),
          ),
          SizedBox(width: narrow ? 14 : 22),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(name,
                      style: AppText.display(narrow ? 28 : 36), maxLines: 1),
                ),
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label: 'Change my avatar',
                  excludeSemantics: true,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        AppLook.tap();
                        onEdit();
                      },
                      child: const Pill('Change my avatar',
                          icon: Icons.edit_rounded, fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.emoji,
    required this.background,
    required this.label,
    required this.value,
  });

  final String emoji;
  final Color background;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return IgiyaCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconCircle(
                size: 48,
                background: background,
                emoji: emoji,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: AppText.body(
                    15,
                    color: AppColors.muted,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppText.display(40),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityBox extends StatelessWidget {
  const _ActivityBox(
      {required this.label,
      required this.icon,
      required this.correct,
      required this.color,
      required this.edge,
      this.textColor = Colors.white});

  final String label;
  final IconData icon;
  final int correct;
  final Color color;
  final Color edge;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 7))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: textColor, size: 30),
          const SizedBox(height: 8),
          Text(label,
              style: AppText.body(16,
                  color: textColor.withAlpha(230), weight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$correct right',
                  style: AppText.display(30, color: textColor))),
        ],
      ),
    );
  }
}

class _QuizRow extends StatelessWidget {
  const _QuizRow(
      {required this.level,
      required this.progress,
      required this.onOpen,
      this.lockActive = false});

  final QuizLevel level;
  final QuizLevelProgress progress;
  final Future<void> Function(Widget screen) onOpen;

  /// Locked levels are on: show 🔒 / ✓ passed.
  final bool lockActive;

  @override
  Widget build(BuildContext context) {
    final tried = progress.tries > 0 && progress.bestCorrect != null;
    final best = progress.bestCorrect ?? 0;
    final total =
        level.questions; // questions left when time ran out count as wrong
    final locked = lockActive && !progress.unlocked;
    final ratio = total == 0 ? 0.0 : best / total;
    final stars = !tried
        ? 0
        : (ratio >= 0.9 ? 3 : (ratio >= 0.6 ? 2 : (best > 0 ? 1 : 0)));
    final label = SizedBox(
        width: 110,
        child: Align(
            alignment: Alignment.centerLeft,
            child: Pill(level.label,
                background: level.color, color: Colors.white, fontSize: 15)));
    final starRow = Semantics(
      label: '$stars of 3 stars',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++)
          Icon(Icons.star_rounded,
              size: 26, color: i < stars ? AppColors.yellow : AppColors.line)
      ]),
    );
    final status = Text(
      locked
          ? '🔒 Pass ${progress.needs ?? 'the level before'} first'
          : tried
              ? 'Best: $best / $total${lockActive && progress.passed ? '  ✓ Passed' : ''}'
              : 'Not tried yet',
      style: AppText.body(18,
          color: locked
              ? AppColors.muted
              : (lockActive && progress.passed
                  ? AppColors.greenDark
                  : (tried ? AppColors.ink : AppColors.muted)),
          weight: FontWeight.w800),
    );
    final Widget action = locked
        ? const SizedBox.shrink()
        : tried
            ? Text('${progress.tries} ${progress.tries == 1 ? 'try' : 'tries'}',
                style: AppText.body(16, color: AppColors.muted))
            : FilledButton(
                style:
                    FilledButton.styleFrom(backgroundColor: AppColors.purple),
                onPressed: () => onOpen(const QuizLevelsScreen()),
                child: const Text('Try it'),
              );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (context, box) {
          // Not much room (phone, or a column of a wide screen): the status goes under the stars.
          if (box.maxWidth < 440) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [label, starRow, const Spacer(), action]),
                const SizedBox(height: 4),
                status,
              ],
            );
          }
          return Row(
            children: [
              label,
              starRow,
              const SizedBox(width: 14),
              Expanded(child: status),
              action,
            ],
          );
        },
      ),
    );
  }
}

/// Stars for a learner's Say It! average (same rule as the stars after each word): 3 = very clear,
/// 2 = passes the class pass score, 1 = still learning (never 0).
int _sayItStars(int average) {
  if (average >= 90) return 3;
  return average >= Services.locks.rules.aiPassScore ? 2 : 1;
}
