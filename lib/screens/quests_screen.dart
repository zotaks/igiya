import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/badge_widgets.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import 'activities_screen.dart';
import 'animal_sounds_screen.dart';
import 'build_word_screen.dart';
import 'listen_find_screen.dart';
import 'loading_view.dart';
import 'memory_match_screen.dart';
import 'quiz_levels_screen.dart';
import 'say_it_screen.dart';
import 'smart_review_screen.dart';
import 'word_map_screen.dart';
import 'topics_screen.dart';
import 'yes_no_screen.dart';
import '../widgets/owl_loader.dart';

/// Daily and weekly quests.
/// Every day the server picks 4 daily quests, every week (Monday to Sunday) 4
/// weekly quests. Finishing all quests of a day or week earns quest badges:
/// 🎯 Quest starter, 🗓️ Quest hero, 🏅 Weekly champion, 👑 Quest legend.
/// Each quest has a "Go" button that opens the game that counts for it.
class QuestsScreen extends StatefulWidget {
  const QuestsScreen({super.key});

  @override
  State<QuestsScreen> createState() => _QuestsScreenState();
}

class _QuestsScreenState extends State<QuestsScreen> with WidgetsBindingObserver {
  QuestBoard? _board;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the background (tablet woke up, maybe on a new day): fresh quests.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    if (_loading || !mounted) return;
    setState(() => _loading = true);
    try {
      final b = await Services.api.quests(); // sends the waiting answers first
      if (!mounted) return;
      setState(() {
        _board = b;
        _error = null;
      });
    } on OldServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on OfflineException {
      if (mounted) setState(() => _error = 'Quests need the iGiya server. Your answers are saved and will count when it’s back.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      // e.g. an unexpected answer from the server: show a message, never a spinner forever.
      debugPrint('iGiya quests: $e');
      if (mounted) setState(() => _error = 'Quests can’t be shown right now. Ask your teacher to check the iGiya server.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The game that counts for a quest (null: nothing to open, e.g. "play on 4 days").
  Widget? _screenFor(Quest q) => switch (q.metric) {
        'correct' || 'words_right' || 'activities' || 'in_a_row' => const ActivitiesScreen(),
        'cards' || 'new_words' => const TopicsScreen(),
        'listen_find' => WordsLoader(builder: (_) => const ListenFindScreen()),
        'say_it' || 'say_tries' => WordsLoader(builder: (_) => const SayItScreen()),
        'build_word' => WordsLoader(builder: (_) => const BuildWordScreen()),
        'review' => const SmartReviewScreen(),
        'memory_match' => WordsLoader(builder: (_) => const MemoryMatchScreen()),
        'animal_sounds' => WordsLoader(builder: (_) => const AnimalSoundsScreen()),
        'yes_no' => WordsLoader(builder: (_) => const YesNoScreen()),
        'quizzes' || 'quiz_pass' || 'quiz_perfect' => const QuizLevelsScreen(),
        'map_levels' => const WordMapScreen(),
        _ => null,
      };

  Future<void> _go(Quest q) async {
    final screen = _screenFor(q);
    if (screen == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load(); // count what was just played
  }

  @override
  Widget build(BuildContext context) {
    final b = _board;
    if (b == null) {
      return IgiyaPage(children: [
        const TopBar(title: 'Quests'),
        if (_error != null) ...[
          IgiyaCard(child: Text(_error!, style: AppText.body(19, color: AppColors.redDark))),
          BigButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: _loading ? null : _load),
        ] else ...[
          const GiyaGuide(boldLead: 'Wait lang!', message: 'Let me look at your quests…'),
          const Center(child: OwlLoader()),
        ],
      ]);
    }
    final allDone = b.daily.done && b.weekly.done;
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(
          title: 'Quests',
          trailing: b.streak > 0
              ? Pill.counter('${b.streak} ${b.streak == 1 ? 'day' : 'days'}', icon: Icons.local_fire_department_rounded, iconColor: AppColors.orange, color: AppColors.orangeDark)
              : null,
        ),
        // A refresh failed: the quests below are from the last time the server answered.
        if (_error != null) Pill(_error!, background: AppColors.orangeLight, color: AppColors.orangeDark, dot: true, fontSize: 15),
        GiyaGuide(
          boldLead: allDone ? 'Maong!' : (b.daily.done ? 'Great job!' : 'Let’s go!'),
          message: allDone
              ? 'You finished all your quests. New ones come tomorrow!'
              : b.daily.done
                  ? 'Today’s quests are done. Keep going with this week’s quests!'
                  : 'Finish all your quests to earn quest badges. New ones every day!',
        ),
        // Today's and this week's quests side by side when wide, stacked in portrait.
        SplitView(
          start: _QuestSetCard(
            emoji: '☀️',
            title: 'Today’s quests',
            color: AppColors.orange,
            light: AppColors.orangeLight,
            set: b.daily,
            resetLabel: 'New quests in ${_left(b.daily.endsInSeconds)}',
            doneLabel: 'All done today! +1 day for your quest badges',
            onGo: _go,
            canGo: (q) => _screenFor(q) != null,
          ),
          end: _QuestSetCard(
            emoji: '📅',
            title: 'This week’s quests',
            color: AppColors.purple,
            light: AppColors.purpleLight,
            set: b.weekly,
            resetLabel: 'New quests in ${_left(b.weekly.endsInSeconds)}',
            doneLabel: 'All done this week! +1 week for your quest badges',
            onGo: _go,
            canGo: (q) => _screenFor(q) != null,
          ),
        ),
        IgiyaCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('🏆', style: TextStyle(fontSize: 30)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Quest badges', style: AppText.display(26))),
                  Pill('${b.dailySets} days · ${b.weeklySets} weeks', background: AppColors.cream, color: AppColors.yellowInk, fontSize: 15),
                ],
              ),
              const SizedBox(height: 16),
              BadgeGrid(badges: b.badges),
            ],
          ),
        ),
      ],
    );
  }

  static String _left(int seconds) {
    if (seconds <= 0) return 'a moment';
    final days = seconds ~/ 86400;
    final hours = (seconds % 86400) ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (days >= 1) return '$days ${days == 1 ? 'day' : 'days'}${hours > 0 ? ' $hours h' : ''}';
    if (hours >= 1) return '$hours h ${minutes.toString().padLeft(2, '0')} min';
    return '$minutes min';
  }
}

class _QuestSetCard extends StatelessWidget {
  const _QuestSetCard({
    required this.emoji,
    required this.title,
    required this.color,
    required this.light,
    required this.set,
    required this.resetLabel,
    required this.doneLabel,
    required this.onGo,
    required this.canGo,
  });

  final String emoji;
  final String title;
  final Color color;
  final Color light;
  final QuestSet set;
  final String resetLabel;
  final String doneLabel;
  final ValueChanged<Quest> onGo;
  final bool Function(Quest) canGo;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return IgiyaCard(
      padding: EdgeInsets.all(narrow ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: AppText.display(narrow ? 24 : 28))),
              Pill('${set.doneCount} / ${set.quests.length}', background: light, color: color, fontSize: 16),
            ],
          ),
          const SizedBox(height: 4),
          Text(resetLabel, style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (final q in set.quests) _QuestRow(quest: q, color: color, light: light, onGo: canGo(q) ? () => onGo(q) : null),
          if (set.done) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: AppColors.greenLight, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  const Text('🎉', style: TextStyle(fontSize: 28)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(doneLabel, style: AppText.body(17, color: AppColors.greenDark, weight: FontWeight.w800))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuestRow extends StatelessWidget {
  const _QuestRow({required this.quest, required this.color, required this.light, this.onGo});

  final Quest quest;
  final Color color;
  final Color light;
  final VoidCallback? onGo;

  @override
  Widget build(BuildContext context) {
    final q = quest;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Semantics(
      label: '${q.title}. ${q.done ? 'Done' : '${q.progress} of ${q.goal}'}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: narrow ? 48 : 56,
              height: narrow ? 48 : 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: q.done ? AppColors.greenLight : light, shape: BoxShape.circle),
              child: Text(q.emoji, style: TextStyle(fontSize: narrow ? 24 : 28)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q.title,
                      style: AppText.body(narrow ? 17 : 19, color: AppColors.ink, weight: FontWeight.w800).copyWith(
                        decoration: q.done ? TextDecoration.lineThrough : null,
                        decorationColor: AppColors.muted,
                      )),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(child: ProgressTrack(value: q.progress / q.goal, color: q.done ? AppColors.green : color)),
                      const SizedBox(width: 10),
                      Text('${q.progress} / ${q.goal}', style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w800)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (q.done)
              const IconCircle(size: 44, background: AppColors.green, icon: Icons.check_rounded)
            else if (onGo != null)
              RoundIconButton(icon: Icons.play_arrow_rounded, tooltip: 'Go', size: 46, color: color, onPressed: onGo!)
            else
              const SizedBox(width: 46),
          ],
        ),
      ),
    );
  }
}

/// Shows a big "quests done" message anywhere in the app when a saved answer
/// finishes all of today's (or this week's) quests. Started once in main.dart.
class QuestCelebrations {
  QuestCelebrations._();

  static StreamSubscription<String>? _sub;

  static void start(GlobalKey<ScaffoldMessengerState> messenger) {
    _sub ??= Services.api.questsCompleted.stream.listen((period) {
      final weekly = period == 'weekly';
      Services.audio.right();
      messenger.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: weekly ? AppColors.purpleDark : AppColors.greenDark,
          duration: const Duration(seconds: 5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          content: Row(
            children: [
              Text(weekly ? '🏅' : '🎯', style: const TextStyle(fontSize: 34)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  weekly ? 'Maong! You finished all of this week’s quests!' : 'Maong! You finished all of today’s quests!',
                  style: AppText.body(19, color: Colors.white, weight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
