import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/audio_service.dart' show MusicTrack;
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar_widgets.dart';
import '../widgets/common.dart';
import '../widgets/level_widgets.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import '../widgets/game_widgets.dart';
import '../widgets/owl_guide.dart';
import 'activities_screen.dart';
import 'guided_start_screen.dart';
import 'avatar_screen.dart';
import 'leaderboard_screen.dart';
import 'login_screen.dart';
import 'progress_screen.dart';
import 'quests_screen.dart';
import 'quiz_levels_screen.dart';
import 'say_it_screen.dart';
import 'settings_screen.dart';
import 'topics_screen.dart';
import 'word_card_screen.dart';
import 'word_map_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.firstVisit = false});

  /// Just made a profile on the Welcome page: Giya flies in to show the way.
  final bool firstVisit;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  ProgressReport? _report;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the background (maybe on a new day): fresh stars and quest chip.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && (ModalRoute.of(context)?.isCurrent ?? false)) _refreshStats();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Services.audio.playMusic(MusicTrack.home);
    final student = Services.session.student;
    if (student != null) Services.locks.loadFor(student.id); // locked levels this tablet remembers
    // Load words in the background and send any answers saved while offline.
    Services.words.load().then((_) {
      if (mounted) setState(() {});
    }).catchError((_) {});
    _refreshStats();
    Services.ai.check(); // is the Meta MMS Pangasinan voice available?
    final name = OwlGuide.name;
    OwlGuide.once(
      context,
      'home',
      widget.firstVisit
          ? 'Welcome to iGiya, $name! I’m Giya. Tap the Word Map to start your Pangasinan adventure!'
          : 'Hi $name! The Word Map is your adventure. Play a little every day to keep your 🔥 streak!',
      delay: const Duration(milliseconds: 1200),
    );
  }

  /// Stars, badges, words and streak for the header at the top.
  /// Hidden when the server can't be reached.
  Future<void> _refreshStats() async {
    final student = Services.session.student;
    if (student == null) return;
    try {
      await Services.api.syncPending();
      final r = await Services.api.progress(student.id);
      if (mounted) setState(() => _report = r);
    } catch (_) {
      // Offline: keep the last numbers (or show just the name).
    }
    if (mounted) await celebrateUnlocked(context);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    Services.audio.playMusic(MusicTrack.home); // back from the Word Map's brighter music
    if (mounted) setState(() {}); // pick up Settings changes (decorations, …)
    _refreshStats();
  }

  /// "Today 2/3 · Week 1/3" (hidden when the server can't be reached).
  String? _questChip() {
    final q = _report?.quests;
    if (q == null) return null;
    return 'Today ${q.daily.doneCount}/${q.daily.quests.length} · Week ${q.weekly.doneCount}/${q.weekly.quests.length}';
  }

  String? _questBadge() {
    final q = _report?.quests;
    if (q == null) return null;
    if (q.daily.done) return '✓ Done today';
    return q.streak > 0 ? '🔥 ${q.streak}' : null;
  }

  /// A word with a picture, the same all day for the whole class, a new one every day.
  Word? _wordOfTheDay() {
    if (!Services.words.isLoaded) return null;
    final words = Services.words.activityPool('sayIt', 1, where: (w) => w.hasPicture);
    if (words.isEmpty) return null;
    final now = DateTime.now();
    final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return words[(day * 37) % words.length]; // 37: neighbouring days get words far apart in the list
  }

  /// Shared tablet: back to "Who is learning today?" (this learner's profile stays on the tablet).
  Future<void> _logout() async {
    OwlGuide.hide();
    Services.heartbeat.stop();
    await Services.session.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  void _openPhrases() {
    final lessons = Services.words.topicsByCategory['Phrases'] ?? const <Topic>[];
    if (lessons.isEmpty) {
      OwlGuide.say('The phrases are still loading, ${OwlGuide.name}. Try again in a moment!');
      return;
    }
    // The everyday phrases of every phrase lesson the learner has opened (locked levels: Lesson 2 opens after
    // most of Lesson 1's cards are seen).
    final all = [for (final t in lessons) if (Services.locks.topicOpen(t.id)) ...Services.words.learnWordsInTopic(t.id)];
    _open(WordCardScreen(topic: lessons.first, words: all));
  }

  @override
  Widget build(BuildContext context) {
    final student = Services.session.student;
    final name = student?.name ?? '';
    final narrow = context.isNarrow;
    final wordOfTheDay = _wordOfTheDay();
    // Small screens: a round icon button instead of the "My Progress" pill, so the name keeps its room.
    final progressButton = context.screenSize.width < 700
        ? RoundIconButton(
            icon: Icons.bar_chart_rounded,
            tooltip: 'My Progress',
            size: narrow ? 46 : 52,
            color: AppColors.teal,
            onPressed: () => _open(const ProgressScreen()),
          )
        : Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                AppLook.tap();
                _open(const ProgressScreen());
              },
              child: const Pill.counter('My Progress', icon: Icons.bar_chart_rounded, iconColor: AppColors.teal),
            ),
          );
    final settingsButton = RoundIconButton(
      icon: Icons.settings_rounded,
      tooltip: 'Settings',
      size: narrow ? 46 : 52,
      color: AppColors.muted,
      onPressed: () => _open(const SettingsScreen()),
    );
    return IgiyaPage(
      fit: true,
      children: [
        // "Hi, Ana!" with the avatar and achievements (stars, badges, words, streak).
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProfileHeader(
              name: name,
              avatar: student?.avatar ?? _report?.avatar ?? Avatar.starter,
              report: _report,
              stats: GameStatsRow(compact: narrow, onStreak: () => showStreakSheet(context), onHearts: () => showHeartsSheet(context)),
              onEditAvatar: () => _open(const AvatarScreen()),
              trailing: [
                const SizedBox(width: 8),
                // Phones: the two buttons stacked, so the name keeps its room.
                if (narrow)
                  Column(mainAxisSize: MainAxisSize.min, children: [progressButton, const SizedBox(height: 8), settingsButton])
                else ...[
                  progressButton,
                  const SizedBox(width: 12),
                  settingsButton,
                ],
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: _logout,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text('Switch learner',
                      style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w600).copyWith(decoration: TextDecoration.underline)),
                ),
              ),
            ),
          ],
        ),
        BigButton(label: 'Learn with Giya', icon: Icons.auto_awesome_rounded,
          color: AppColors.purple, edge: AppColors.purpleDark, textColor: Colors.white,
          onPressed: () => _open(const GuidedStartScreen())),
        // The Word Map (the main game) and the word of the day, side by side when wide.
        SplitView(
          startFlex: 3,
          endFlex: 2,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: _WordMapHero(onTap: () => _open(const WordMapScreen())),
          end: wordOfTheDay != null
              ? _WordOfTheDayCard(word: wordOfTheDay, onSayIt: () => _open(SayItScreen(singleWord: wordOfTheDay)))
              : const GiyaGuide(boldLead: 'Maabig ya agew!', message: 'I’m Giya. What do you want to do today?'),
        ),
        if (Services.words.usingOfflineCopy)
          Pill('Offline: your answers will be saved when the server is back',
              background: AppColors.orangeLight, color: AppColors.orangeDark, dot: true),
        // One column in portrait, two side by side in landscape.
        AdaptiveGrid(
          minItemWidth: 300,
          maxColumns: 3,
          spacing: 24,
          runSpacing: narrow ? 20 : 28,
          children: [
            // Server can't be reached: this card opens the Word Map (it runs on the words built into the app; answers
            // wait in the outbox). Online it is Learn Words as before.
            if (Services.words.usingOfflineCopy)
              MenuCard(
                title: 'Word Map',
                subtitle: 'Offline: play the lessons',
                icon: const Icon(Icons.map_rounded, color: AppColors.blue, size: 60),
                color: AppColors.yellow,
                edge: AppColors.yellowDark,
                textColor: AppColors.onBright,
                arrowColor: AppColors.yellowArrow,
                onTap: () => _open(const WordMapScreen()),
              )
            else
              MenuCard(
                title: 'Learn Words',
                subtitle: '5,094 vocabulary',
                icon: const Icon(Icons.menu_book_rounded, color: AppColors.blue, size: 60),
                color: AppColors.yellow,
                edge: AppColors.yellowDark,
                textColor: AppColors.onBright,
                arrowColor: AppColors.yellowArrow,
                onTap: () => _open(const TopicsScreen()),
              ),
            MenuCard(
              title: 'Activities',
              subtitle: 'Listen, speak and build words',
              icon: const Icon(Icons.extension_rounded, color: AppColors.aqua, size: 60),
              color: AppColors.teal,
              edge: AppColors.tealDark,
              onTap: () => _open(const ActivitiesScreen()),
            ),
            MenuCard(
              title: 'Quizzes',
              subtitle: 'Pick a level: easy to hard',
              icon: Text('?', style: AppText.display(60, color: AppColors.purple)),
              color: AppColors.purple,
              edge: AppColors.purpleDark,
              onTap: () => _open(const QuizLevelsScreen()),
            ),
            MenuCard(
              title: 'Quests',
              subtitle: 'Daily and weekly goals for badges',
              icon: const Text('🎯', style: TextStyle(fontSize: 60)),
              color: AppColors.orange,
              edge: AppColors.orangeDark,
              chip: _questChip(),
              badge: _questBadge(),
              badgeColor: AppColors.yellow,
              badgeTextColor: AppColors.onBright,
              onTap: () => _open(const QuestsScreen()),
            ),
            MenuCard(
              title: 'Leaderboard',
              subtitle: 'Daily, weekly and monthly ranks',
              icon: const Text('🏆', style: TextStyle(fontSize: 60)),
              color: AppColors.blue,
              edge: AppColors.blueInk,
              onTap: () => _open(const LeaderboardScreen()),
            ),
            MenuCard(
              title: 'Phrases',
              subtitle: 'Greetings to use every day',
              icon: const Text('💬', style: TextStyle(fontSize: 60)),
              color: AppColors.pink,
              edge: AppColors.pinkDark,
              onTap: _openPhrases,
            ),
          ],
        ),
      ],
    );
  }
}

/// "Word of the day": a picture word on Home, to hear and to say. The same word all day.
class _WordOfTheDayCard extends StatelessWidget {
  const _WordOfTheDayCard({required this.word, required this.onSayIt});

  final Word word;
  final VoidCallback onSayIt;

  @override
  Widget build(BuildContext context) {
    final narrow = context.isNarrow;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 24, vertical: narrow ? 14 : 18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.yellow, width: 4),
        boxShadow: const [BoxShadow(color: AppColors.yellowDark, offset: Offset(0, 7))],
      ),
      child: Row(
        children: [
          WordPicture(word: word, size: narrow ? 84 : 110, speakOnTap: true, animalSoundOnTap: true),
          SizedBox(width: narrow ? 14 : 22),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('🌞 Word of the day', style: AppText.body(narrow ? 15 : 17, color: AppColors.yellowInk, weight: FontWeight.w800)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(word.pangasinan, style: AppText.display(narrow ? 38 : 48)),
                ),
                Text(word.english, style: AppText.body(narrow ? 17 : 20, color: AppColors.muted, weight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RoundIconButton(icon: Icons.volume_up_rounded, tooltip: 'Listen', size: narrow ? 50 : 60, color: AppColors.orange, onPressed: () => Services.audio.speak(word)),
              const SizedBox(height: 10),
              RoundIconButton(icon: Icons.mic_rounded, tooltip: 'Say it', size: narrow ? 50 : 60, color: AppColors.pink, onPressed: onSayIt),
            ],
          ),
        ],
      ),
    );
  }
}


/// The Word Map card on Home: the main game, big and bright, with the next level and stars won.
class _WordMapHero extends StatelessWidget {
  const _WordMapHero({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final narrow = context.isNarrow;
    return ListenableBuilder(
      listenable: Services.game,
      builder: (context, _) {
        final stars = Services.game.mapStars;
        final count = Services.words.isLoaded ? WordMap.levels().length : 0;
        final next = count == 0 ? 1 : WordMap.current(stars, count);
        final total = stars.values.fold(0, (a, b) => a + b);
        return Semantics(
          button: true,
          label: 'Word Map. Play level $next. $total stars.',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () {
              AppLook.tap();
              onTap();
            },
            child: Container(
              padding: EdgeInsets.all(narrow ? 16 : 22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFF6F91), Color(0xFFFF8A3D), Color(0xFFFFC93C)],
                ),
                boxShadow: const [BoxShadow(color: Color(0xFFC2453A), offset: Offset(0, 8))],
              ),
              child: Row(
                children: [
                  // A tiny winding path of dots and level circles.
                  SizedBox(
                    width: narrow ? 82 : 110,
                    height: narrow ? 82 : 110,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final (i, o) in const [Offset(-0.6, 0.65), Offset(0.1, 0.1), Offset(-0.25, -0.6)].indexed)
                          Align(
                            alignment: Alignment(o.dx, o.dy),
                            child: CircleAvatar(
                              radius: narrow ? 16 : 21,
                              backgroundColor: AppColors.card,
                              child: Text('${next + i}', style: AppText.display(narrow ? 16 : 20, color: AppColors.pink)),
                            ),
                          ),
                        const Align(alignment: Alignment(0.85, -0.85), child: Text('⭐', style: TextStyle(fontSize: 26))),
                      ],
                    ),
                  ),
                  SizedBox(width: narrow ? 12 : 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Word Map', style: AppText.display(narrow ? 32 : 42, color: Colors.white)),
                        Text(total > 0 ? '⭐ $total stars won' : 'Your Pangasinan adventure',
                            style: AppText.body(narrow ? 16 : 19, color: Colors.white, weight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.play_arrow_rounded, color: AppColors.pink, size: 30),
                            Text('Play level $next', style: AppText.body(narrow ? 18 : 21, color: const Color(0xFFA62E52), weight: FontWeight.w900)),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
