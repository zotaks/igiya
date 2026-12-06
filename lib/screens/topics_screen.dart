import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/level_widgets.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'loading_view.dart';
import 'word_card_screen.dart';

/// Learn Words: pick a topic (category, e.g. Animals), then one of its lessons
/// (about 10 words each). Each lesson card shows how many of its words the
/// student has learned (when the server can be reached).
/// Locked levels on: lessons open in order within each topic. A lesson is finished when
/// most of its word cards (the class pass rate, 75 %) were looked at; then the next one opens.
class TopicsScreen extends StatefulWidget {
  const TopicsScreen({super.key, this.offlinePractice = false});

  final bool offlinePractice;

  @override
  State<TopicsScreen> createState() => _TopicsScreenState();
}

class _TopicsScreenState extends State<TopicsScreen> {
  Map<String, TopicProgress> _progress = {};

  /// The category the child picked ([_all]: every lesson). Null: not picked yet,
  /// so the first category with an open, unfinished lesson is shown.
  String? _category;
  static const _all = '*';

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    if (widget.offlinePractice) return;
    final student = Services.session.student;
    if (student == null) return;
    try {
      final r = await Services.api.progress(student.id); // also updates the topic locks
      if (mounted) setState(() => _progress = {for (final t in r.topics) t.name: t});
    } catch (_) {
      // Offline: cards show the number of words instead (the remembered locks still apply).
    }
    if (mounted) await celebrateUnlocked(context);
  }

  TopicProgress? _progressOf(Topic t) => _progress[t.name] ?? Services.locks.topic(t.id);

  /// Lesson completion is based on the learner’s word cards.
  bool _done(Topic t) {
    final p = _progressOf(t);
    return p != null && p.total > 0 && (Services.locks.active ? p.finished : p.seen >= p.total);
  }

  /// Where the child is now: the first category with an open lesson not finished yet.
  String _defaultCategory(Map<String, List<Topic>> groups) {
    for (final e in groups.entries) {
      if (e.value.any((t) => _topicOpen(t.id) && !_done(t))) return e.key;
    }
    return groups.keys.first;
  }

  bool _topicOpen(int id) => widget.offlinePractice || Services.locks.topicOpen(id);

  Future<void> _openTopic(Topic topic) async {
    // Locked levels: a lesson opens when the lesson before it in the same topic is finished (75 % of its cards).
    if (!_topicOpen(topic.id)) {
      await showTopicLocked(context, topic);
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WordCardScreen(topic: topic, offlinePractice: widget.offlinePractice)));
    _loadProgress(); // waits for the card answers to reach the server first
  }

  @override
  Widget build(BuildContext context) {
    return WordsLoader(
      refresh: !widget.offlinePractice,
      builder: (context) {
        final repo = Services.words;
        final narrow = context.isNarrow;
        final groups = repo.topicsByCategory;
        if (groups.isEmpty) {
          return const IgiyaPage(children: [TopBar(title: 'Learn Words'), GiyaGuide(message: 'There are no lessons yet. Ask your teacher!')]);
        }
        final picked = _category;
        final selected = picked != null && (picked == _all || groups.containsKey(picked)) ? picked : _defaultCategory(groups);
        // Colors follow the lesson's place in the whole list; pictures come from one pass over the words.
        final indexOf = {for (var i = 0; i < repo.topics.length; i++) repo.topics[i].id: i};
        Word? pictureFor(Topic t) {
          final words = repo.learnWordsInTopic(t.id);
          return words.where((w) => w.hasPicture).firstOrNull ?? words.firstOrNull;
        }

        final chips = <Widget>[
          for (final e in groups.entries)
            _CategoryChip(
              label: e.key,
              selected: selected == e.key,
              done: e.value.every(_done),
              locked: e.value.every((t) => !_topicOpen(t.id)),
              onTap: () => setState(() => _category = e.key),
            ),
          _CategoryChip(label: 'All lessons', selected: selected == _all, onTap: () => setState(() => _category = _all)),
        ];
        final shown = selected == _all ? groups.entries.toList() : [MapEntry(selected, groups[selected]!)];
        return IgiyaPage(
          children: [
            TopBar(
              title: 'Learn Words',
              trailing: Pill.counter('${groups.values.fold<int>(0, (total, lessons) => total + lessons.length)} lessons', color: AppColors.yellowInk),
            ),
            GiyaGuide(
              message: !widget.offlinePractice && Services.locks.active
                  ? 'Start with Lesson 1! Answer the card checks to open the next lesson.'
                  : 'Pick a topic, then a lesson! Tap a card to see its words.',
            ),
            // Topic picker: one row to swipe on phones, wrapped rows on bigger screens.
            if (narrow)
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: chips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => chips[i],
                ),
              )
            else
              Wrap(spacing: 10, runSpacing: 10, children: chips),
            for (final e in shown)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(e.key, style: AppText.display(narrow ? 26 : 32), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 8),
                      Pill('${e.value.where(_done).length} of ${e.value.length} done',
                          background: AppColors.cream, color: AppColors.yellowInk, fontSize: 15),
                    ],
                  ),
                  SizedBox(height: narrow ? 12 : 16),
                  // As many lesson tiles per row as fit: 2 on a phone, 3 upright tablet, 5–6 sideways.
                  GridView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    clipBehavior: Clip.none, // don't cut off the cards' bottom edge
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: narrow ? 200 : 240,
                      mainAxisSpacing: 28,
                      crossAxisSpacing: narrow ? 16 : 22,
                      childAspectRatio: narrow ? 0.78 : 0.86,
                    ),
                    children: [
                      for (final topic in e.value)
                        _TopicTile(
                          topic: topic,
                          title: e.value.length == 1 ? topic.name : 'Lesson ${topic.lesson}',
                          firstWord: pictureFor(topic),
                          background: AppColors.topicBackgrounds[(indexOf[topic.id] ?? 0) % AppColors.topicBackgrounds.length],
                          barColor: AppColors.topicBars[(indexOf[topic.id] ?? 0) % AppColors.topicBars.length],
                          progress: _progressOf(topic),
                          locked: !_topicOpen(topic.id),
                          lockActive: !widget.offlinePractice && Services.locks.active,
                          onTap: () => _openTopic(topic),
                        ),
                    ],
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// A topic (category) button above the lessons: "Animals", "Body", … "All lessons".
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.selected, required this.onTap, this.done = false, this.locked = false});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Every lesson in it finished.
  final bool done;

  /// Every lesson in it still locked.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label${locked ? ', locked' : done ? ', done' : ''}',
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.yellow : AppColors.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.yellowDark : AppColors.line, width: 2)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            AppLook.tap();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (locked)
                  Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.lock_rounded, size: 18, color: AppColors.muted))
                else if (done)
                  const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.check_circle_rounded, size: 20, color: AppColors.green)),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(17, color: selected ? AppColors.onBright : (locked ? AppColors.muted : AppColors.ink), weight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.topic,
    required this.title,
    required this.firstWord,
    required this.background,
    required this.barColor,
    required this.progress,
    required this.onTap,
    this.locked = false,
    this.lockActive = false,
  });

  final Topic topic;

  /// "Lesson 2" (the topic's name is the section title above).
  final String title;
  final Word? firstWord;
  final Color background;
  final Color barColor;
  final TopicProgress? progress;
  final VoidCallback onTap;

  /// Locked levels: this topic opens after the one before it is finished.
  final bool locked;

  /// Whether the configured completion percentage applies.
  final bool lockActive;

  @override
  Widget build(BuildContext context) {
    final w = firstWord;
    final p = progress;
    final done = p != null && p.total > 0 && (lockActive ? p.finished : p.seen >= p.total);
    final subtitle = locked
        ? 'Finish ${p?.needs ?? 'the topic before'} first'
        : p == null
            ? '${Services.words.learnWordsInTopic(topic.id).length} cards'
            : '${p.seen} of ${p.total} cards checked';
    final bar = p == null || p.total == 0 ? 0.0 : p.seen / p.total;
    final radius = BorderRadius.circular(30);
    return Semantics(
      button: true,
      label: '${topic.name}, ${locked ? 'locked, ' : ''}$subtitle',
      excludeSemantics: true,
      // The bottom edge is painted OUTSIDE the Material, so the Material can't clip it.
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: [BoxShadow(color: AppColors.line, offset: const Offset(0, 8))]),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: () {
              AppLook.tap();
              onTap();
            },
            child: Ink(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              decoration: BoxDecoration(color: locked ? AppColors.lockedFill : AppColors.card, borderRadius: radius),
              child: Stack(
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Opacity(
                          opacity: locked ? 0.35 : 1,
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              decoration: BoxDecoration(color: background, shape: BoxShape.circle),
                              alignment: Alignment.center,
                              child: FittedBox(
                                child: Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: w == null
                                      ? const SizedBox()
                                      : w.isNumber
                                          ? Text('123', style: AppText.display(48, color: AppColors.medium))
                                          : WordPicture(word: w, size: 90),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(title, style: AppText.display(28), maxLines: 1)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center),
                      const SizedBox(height: 10),
                      ProgressTrack(
                        value: locked ? 0 : bar,
                        color: barColor,
                        semanticsLabel: subtitle,
                      ),
                    ],
                  ),
                  if (locked)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconCircle(size: 36, background: AppColors.muted, icon: Icons.lock_rounded),
                    )
                  else if (done)
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: IconCircle(size: 36, background: AppColors.green, icon: Icons.check_rounded),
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
