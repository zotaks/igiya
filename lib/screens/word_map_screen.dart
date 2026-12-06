import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/audio_service.dart' show MusicTrack;
import '../services/game_service.dart';
import '../services/word_repository.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar_widgets.dart';
import '../widgets/common.dart';
import '../widgets/game_widgets.dart';
import '../widgets/owl_guide.dart';
import 'activities_screen.dart';
import 'map_level_screen.dart';
import '../widgets/owl_loader.dart';

/// One level of the Word Map: one lesson (topic), in lesson order (Everyday Phrases first).
class MapLevel {
  const MapLevel({required this.number, required this.topic, required this.words, required this.worldIndex, required this.firstOfWorld});

  final int number;
  final Topic topic;
  final List<Word> words;

  /// Which category ("world") the level is in, for its colors; true on the first level of a category.
  final int worldIndex;
  final bool firstOfWorld;

  String get emoji => WordMap.emojiFor(topic.category);
}

/// The Word Map's levels and which are open.
class WordMap {
  WordMap._();

  /// Lessons with at least 3 words become levels (a level needs words to ask about).
  static List<MapLevel> levels() {
    final repo = Services.words;
    if (identical(_cacheOf, repo.words) && _cacheTopics == repo.topics.length) return _cache;
    _cache = _build(repo);
    _cacheOf = repo.words;
    _cacheTopics = repo.topics.length;
    return _cache;
  }

  static List<MapLevel> _cache = const [];
  static Object? _cacheOf;
  static int _cacheTopics = -1;

  static List<MapLevel> _build(WordRepository repo) {
    final out = <MapLevel>[];
    final worlds = <String>[];
    String? last;
    for (final t in repo.topics) {
      final seen = <String>{};
      final words = repo.wordsInTopic(t.id).where((w) => seen.add(w.pangasinan)).toList();
      if (words.length < 3) continue;
      if (!worlds.contains(t.category)) worlds.add(t.category);
      out.add(MapLevel(
        number: out.length + 1,
        topic: t,
        words: words,
        worldIndex: worlds.indexOf(t.category),
        firstOfWorld: t.category != last,
      ));
      last = t.category;
    }
    return out;
  }

  static ExperienceLevel get experience => ExperienceLevel.of(Services.session.student?.experience);

  /// The highest open level: where the learner's experience starts them, or one after the last finished.
  /// Offline mode (no learner signed in): stars of this practice only, kept in memory and never saved,
  /// so the next learner's progress on this tablet is not touched.
  static final Map<int, int> offlineStars = <int, int>{};

  static int openUpTo(Map<int, int> stars) {
    final finished = stars.keys.isEmpty ? 0 : stars.keys.reduce(math.max);
    return math.max(experience.mapStart, finished + 1);
  }

  /// The level to play next: the first open level without stars (or the last open one).
  static int current(Map<int, int> stars, int count) {
    final top = math.min(openUpTo(stars), count);
    for (var n = 1; n <= top; n++) {
      if ((stars[n] ?? 0) == 0 && n >= math.min(experience.mapStart, top)) return n;
    }
    return top;
  }

  static const _emojis = {
    'Phrases': '💬', 'Animals': '🐾', 'Body': '🖐️', 'Family': '👪', 'Nature': '🌿', 'Colors': '🎨', 'Numbers': '🔢',
    'Home': '🏠', 'Food': '🍚', 'Plants & Farming': '🌾', 'Water & Sea': '🌊', 'Clothes': '👕', 'People & Work': '🧑‍🌾',
    'Things & Tools': '🧰', 'Places': '📍', 'Time': '⏰', 'Feelings': '😊', 'Describing Words': '✨', 'Action Words': '🏃',
    'Everyday Words': '📚',
  };

  static String emojiFor(String category) => _emojis[category] ?? '⭐';

  /// Candy colors for the worlds (node color, light band behind it).
  static List<(Color, Color)> get worldColors => AppColors.dark
      ? const [
          (Color(0xFFFF6F91), Color(0xFF45223A)),
          (Color(0xFF22B8A7), Color(0xFF173F3C)),
          (Color(0xFFFF8A3D), Color(0xFF432D1F)),
          (Color(0xFF7B61FF), Color(0xFF332B58)),
          (Color(0xFF4CC46A), Color(0xFF1D3D2A)),
          (Color(0xFF4C8DFF), Color(0xFF1F2E50)),
          (Color(0xFFE0A800), Color(0xFF3D3420)),
        ]
      : const [
          (Color(0xFFFF6F91), Color(0xFFFFE6EE)),
          (Color(0xFF22B8A7), Color(0xFFDDF6F2)),
          (Color(0xFFFF8A3D), Color(0xFFFFEBDC)),
          (Color(0xFF7B61FF), Color(0xFFEAE5FF)),
          (Color(0xFF4CC46A), Color(0xFFE2F6E6)),
          (Color(0xFF4C8DFF), Color(0xFFE0EBFF)),
          (Color(0xFFE0A800), Color(0xFFFFF4D1)),
        ];
}

/// The Word Map: a winding, colorful path of levels (like a candy game), from level 1 at the bottom up.
/// Each level is a lesson; finish it with few mistakes for up to 3 stars. Wrong answers cost hearts.
///
/// [offlinePractice] (Offline mode on the Start page, no learner signed in): every level is open, no hearts, and
/// stars last only for this practice; nothing is saved. The normal (online) Word Map is unchanged.
class WordMapScreen extends StatefulWidget {
  const WordMapScreen({super.key, this.offlinePractice = false});

  final bool offlinePractice;

  @override
  State<WordMapScreen> createState() => _WordMapScreenState();
}

class _WordMapScreenState extends State<WordMapScreen> {
  final _scroll = ScrollController();
  List<MapLevel> _levels = const [];
  bool _loading = true;
  static const rowHeight = 132.0;

  @override
  void initState() {
    super.initState();
    Services.audio.playMusic(MusicTrack.play);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    Services.audio.playMusic(MusicTrack.home);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await Services.words.load();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _levels = WordMap.levels();
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToCurrent(animate: false));
    final name = OwlGuide.name;
    OwlGuide.once(context, 'map',
        'This is your Word Map, $name! Each circle is a level. Tap the glowing one to play, and try to get 3 stars!',
        delay: const Duration(milliseconds: 900));
  }

  Map<int, int> get _stars => widget.offlinePractice ? WordMap.offlineStars : Services.game.mapStars;

  int get _current => widget.offlinePractice
      ? (_levels.isEmpty ? 1 : (List.generate(_levels.length, (i) => i + 1).firstWhere((n) => (_stars[n] ?? 0) == 0, orElse: () => _levels.length)))
      : WordMap.current(Services.game.mapStars, _levels.length);

  void _jumpToCurrent({bool animate = true}) {
    if (!_scroll.hasClients || _levels.isEmpty) return;
    final viewport = _scroll.position.viewportDimension;
    final target = ((_current - 1) * rowHeight - viewport / 2 + rowHeight).clamp(0.0, _scroll.position.maxScrollExtent);
    animate && AppLook.animations
        ? _scroll.animateTo(target, duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic)
        : _scroll.jumpTo(target);
  }

  Future<void> _openLevel(MapLevel level) async {
    final stars = _stars;
    final open = widget.offlinePractice || Services.locks.unlockAll || level.number <= WordMap.openUpTo(stars);
    if (!open) {
      AppLook.tap();
      OwlGuide.say('Level ${level.number} is still locked, ${OwlGuide.name}. Finish level ${level.number - 1} first!');
      return;
    }
    final play = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (ctx) => _LevelSheet(level: level, stars: stars[level.number] ?? 0),
    );
    if (play != true || !mounted) return;
    final next = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MapLevelScreen(level: level, offlinePractice: widget.offlinePractice)));
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToCurrent());
    // "Next level" on the finish page: open the next level's card at once.
    if (next == true && level.number < _levels.length) _openLevel(_levels[level.number]);
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(narrow ? 12 : 24, 12, narrow ? 12 : 24, 8),
              child: Row(
                children: [
                  RoundIconButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', size: narrow ? 50 : 60, onPressed: () => Navigator.pop(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Word Map', style: AppText.display(narrow ? 28 : 36)),
                        if (!narrow) Text('One lesson per level · up to 3 stars each', style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  if (widget.offlinePractice)
                    Pill('Offline practice', background: AppColors.orangeLight, color: AppColors.orangeDark, fontSize: 15)
                  else
                    Flexible(child: GameStatsRow(compact: narrow, onStreak: () => showStreakSheet(context), onHearts: () => showHeartsSheet(context))),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: OwlLoader(ride: true, message: 'Driving to the Word Map…'))
                  : _levels.isEmpty
                      ? const Center(child: GiyaGuide(message: 'There are no lessons yet. Ask your teacher to add words!'))
                      : ListenableBuilder(
                          listenable: Services.game,
                          builder: (context, _) {
                            final stars = _stars;
                            final openUpTo = widget.offlinePractice || Services.locks.unlockAll ? _levels.length : WordMap.openUpTo(stars);
                            final current = _current;
                            final avatar = Services.session.student?.avatar ?? Avatar.starter;
                            return LayoutBuilder(
                              builder: (context, box) {
                                final w = math.min(box.maxWidth, 760.0);
                                double xOf(int i) => w / 2 + math.sin(i * 1.05) * w * (narrow ? 0.26 : 0.30);
                                return ListView.builder(
                                  controller: _scroll,
                                  reverse: true, // level 1 at the bottom, like climbing a path
                                  padding: const EdgeInsets.only(top: 40, bottom: 24),
                                  itemCount: _levels.length,
                                  itemBuilder: (context, i) {
                                    final level = _levels[i];
                                    return Center(
                                      child: SizedBox(
                                        width: w,
                                        height: rowHeight,
                                        child: _MapRow(
                                          width: w,
                                          level: level,
                                          x: xOf(i),
                                          prevX: i > 0 ? xOf(i - 1) : null,
                                          nextX: i < _levels.length - 1 ? xOf(i + 1) : null,
                                                                          stars: stars[level.number] ?? 0,
                                          open: level.number <= openUpTo,
                                          current: level.number == current,
                                          avatar: avatar,
                                          onTap: () => _openLevel(level),
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      floatingActionButton: _levels.isEmpty
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.yellow,
              foregroundColor: AppColors.onBright,
              onPressed: () {
                AppLook.tap();
                _openLevel(_levels[_current - 1]);
              },
              icon: const Icon(Icons.play_arrow_rounded, size: 32),
              label: Text('Play level $_current', style: AppText.body(20, weight: FontWeight.w800)),
            ),
    );
  }
}

/// One row of the map: the band of its world, half of the road to the levels below and above, the level.
class _MapRow extends StatelessWidget {
  const _MapRow({
    required this.width,
    required this.level,
    required this.x,
    required this.prevX,
    required this.nextX,
    required this.stars,
    required this.open,
    required this.current,
    required this.avatar,
    required this.onTap,
  });

  final double width;
  final MapLevel level;
  final double x;
  final double? prevX;
  final double? nextX;
  final int stars;
  final bool open;
  final bool current;
  final Avatar avatar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = WordMap.worldColors[level.worldIndex % WordMap.worldColors.length];
    final node = current ? 88.0 : 76.0;
    // Little scenery on the side away from the road (decorations on).
    final scenery = const ['🌴', '🌸', '🌳', '🍄', '🌻', '🪨', '🌵', '🐚', '🦋', '🌾'];
    final left = x > width / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: CustomPaint(painter: _RoadPainter(x: x, prevX: prevX, nextX: nextX, band: colors.$2, open: open))),
        if (AppLook.decorations)
          Positioned(
            left: left ? 24 + (level.number * 37 % 60) : null,
            right: left ? null : 24 + (level.number * 37 % 60),
            top: 26 + (level.number * 13 % 50),
            child: IgnorePointer(child: Opacity(opacity: 0.75, child: Text(scenery[level.number % scenery.length], style: const TextStyle(fontSize: 34)))),
          ),
        if (level.firstOfWorld)
          Positioned(
            left: left ? 8 : null,
            right: left ? null : 8,
            bottom: 6,
            child: _WorldBanner(text: '${level.emoji} ${level.topic.category}', color: colors.$1),
          ),
        Positioned(
          left: x - node / 2,
          top: (132 - node) / 2,
          child: _LevelNode(level: level, size: node, color: colors.$1, stars: stars, open: open, current: current, onTap: onTap),
        ),
        if (current)
          Positioned(
            left: x + node / 2 - 6,
            top: (132 - node) / 2 - 18,
            child: IgnorePointer(child: _Bouncing(child: AvatarView(avatar: avatar, size: 46, semanticLabel: 'You are here'))),
          ),
      ],
    );
  }
}

/// Half of the road below this level and half of the road above it (one cubic curve between two levels,
/// split in the middle), over the world's light band.
class _RoadPainter extends CustomPainter {
  _RoadPainter({required this.x, required this.prevX, required this.nextX, required this.band, required this.open});

  final double x;
  final double? prevX;
  final double? nextX;
  final Color band;
  final bool open;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = band);
    final path = Path();
    if (nextX case final b?) {
      final a = x;
      path
        ..moveTo(a, h / 2)
        ..cubicTo(a, h / 4, (3 * a + b) / 4, h / 8, (a + b) / 2, 0);
    }
    if (prevX case final a?) {
      final b = x;
      path
        ..moveTo((a + b) / 2, h)
        ..cubicTo((a + 3 * b) / 4, 7 * h / 8, b, 3 * h / 4, b, h / 2);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0x22000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 30
          ..strokeCap = StrokeCap.round);
    canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24
          ..strokeCap = StrokeCap.round);
    // Dots along the middle of the road.
    for (final metric in path.computeMetrics()) {
      for (var d = 8.0; d < metric.length; d += 22) {
        final p = metric.getTangentForOffset(d)?.position;
        if (p != null) canvas.drawCircle(p, 3.5, Paint()..color = open ? const Color(0xFFFFC93C) : const Color(0xFFD9D3E6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) => old.x != x || old.prevX != prevX || old.nextX != nextX || old.band != band || old.open != open;
}

class _WorldBanner extends StatelessWidget {
  const _WorldBanner({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [BoxShadow(color: color.withAlpha(110), offset: const Offset(0, 4))],
      ),
      child: Text(text, style: AppText.body(16, color: Colors.white, weight: FontWeight.w900)),
    );
  }
}

/// A round level button: its number, the stars won above it, a lock when closed, a glow when it's next.
class _LevelNode extends StatefulWidget {
  const _LevelNode({required this.level, required this.size, required this.color, required this.stars, required this.open, required this.current, required this.onTap});

  final MapLevel level;
  final double size;
  final Color color;
  final int stars;
  final bool open;
  final bool current;
  final VoidCallback onTap;

  @override
  State<_LevelNode> createState() => _LevelNodeState();
}

class _LevelNodeState extends State<_LevelNode> with SingleTickerProviderStateMixin {
  late final _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _LevelNode oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.current && AppLook.animations) {
      if (!_glow.isAnimating) _glow.repeat(reverse: true);
    } else {
      _glow.stop();
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final color = widget.open ? widget.color : AppColors.lockedFill;
    final dark = widget.open ? Color.lerp(widget.color, Colors.black, 0.28)! : AppColors.lockedEdge;
    return Semantics(
      button: true,
      label: 'Level ${widget.level.number}, ${widget.level.topic.name}. '
          '${widget.open ? (widget.stars > 0 ? '${widget.stars} stars' : 'Open') : 'Locked'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _glow,
          builder: (context, child) => Container(
            decoration: widget.current
                ? BoxDecoration(shape: BoxShape.circle, boxShadow: [
                    BoxShadow(color: AppColors.yellow.withAlpha(200), blurRadius: 10 + 16 * _glow.value, spreadRadius: 2 + 6 * _glow.value),
                  ])
                : null,
            child: child,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: widget.open
                      ? RadialGradient(center: const Alignment(-0.35, -0.45), colors: [Color.lerp(color, Colors.white, 0.45)!, color])
                      : null,
                  color: widget.open ? null : color,
                  border: Border.all(color: Colors.white, width: 5),
                  boxShadow: [BoxShadow(color: dark, offset: const Offset(0, 6))],
                ),
                alignment: Alignment.center,
                child: widget.open
                    ? Text('${widget.level.number}', style: AppText.display(s * 0.4, color: Colors.white))
                    : Icon(Icons.lock_rounded, color: AppColors.muted, size: s * 0.4),
              ),
              if (widget.open)
                Positioned(
                  top: -14,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: EdgeInsets.only(bottom: i == 1 ? 6 : 0),
                          child: Icon(Icons.star_rounded,
                              size: 24, color: i < widget.stars ? AppColors.yellow : Colors.white, shadows: const [Shadow(color: Color(0x55000000), blurRadius: 3)]),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bouncing extends StatefulWidget {
  const _Bouncing({required this.child});

  final Widget child;

  @override
  State<_Bouncing> createState() => _BouncingState();
}

class _BouncingState extends State<_Bouncing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    if (AppLook.animations) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(offset: Offset(0, -6 * Curves.easeOut.transform(_c.value)), child: child),
        child: widget.child,
      );
}

/// The card shown when a level is tapped: the lesson, stars won, hearts, and Play.
class _LevelSheet extends StatelessWidget {
  const _LevelSheet({required this.level, required this.stars});

  final MapLevel level;
  final int stars;

  @override
  Widget build(BuildContext context) {
    final hearts = Services.game.hearts;
    final colors = WordMap.worldColors[level.worldIndex % WordMap.worldColors.length];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: colors.$2, shape: BoxShape.circle, border: Border.all(color: colors.$1, width: 4)),
              alignment: Alignment.center,
              child: Text(level.emoji, style: const TextStyle(fontSize: 48)),
            ),
            const SizedBox(height: 10),
            Text('Level ${level.number}', style: AppText.body(18, color: colors.$1, weight: FontWeight.w900)),
            Text(level.topic.name, style: AppText.display(32), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            StarRow(filled: stars, total: 3, size: 40),
            const SizedBox(height: 8),
            Text('${MapLevelScreen.questionsFor(level)} questions · ${level.words.length} words',
                style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w700)),
            const SizedBox(height: 14),
            HeartsRow(hearts: hearts, size: 32),
            const SizedBox(height: 4),
            Text(hearts > 0 ? 'A wrong answer costs a heart.' : 'Out of hearts!',
                style: AppText.body(16, color: hearts > 0 ? AppColors.muted : AppColors.redDark, weight: FontWeight.w700)),
            if (hearts == 0) NextHeartText(style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
            const SizedBox(height: 18),
            if (hearts > 0)
              BigButton(
                label: stars > 0 ? 'Play again' : 'Play!',
                icon: Icons.play_arrow_rounded,
                color: colors.$1,
                edge: Color.lerp(colors.$1, Colors.black, 0.28)!,
                textColor: Colors.white,
                onPressed: () => Navigator.pop(context, true),
              )
            else
              BigButton(
                label: 'Practise to win hearts',
                icon: Icons.extension_rounded,
                color: AppColors.teal,
                edge: AppColors.tealDark,
                textColor: Colors.white,
                onPressed: () {
                  Navigator.pop(context, false);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ActivitiesScreen()));
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Hearts: how many, when the next comes back, how to win them back.
Future<void> showHeartsSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
          child: ListenableBuilder(
            listenable: Services.game,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HeartsRow(hearts: Services.game.hearts, size: 44),
                const SizedBox(height: 10),
                Text('Hearts', style: AppText.display(30)),
                const SizedBox(height: 6),
                Text('You need hearts to play the Word Map. A wrong answer costs one.\n'
                    'One comes back every 10 minutes, and every 2 right answers in Activities, Quizzes or Say It win one back.',
                    textAlign: TextAlign.center, style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                NextHeartText(style: AppText.body(18, color: AppColors.redDark, weight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
