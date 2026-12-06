import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/game_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/celebration.dart';
import '../widgets/common.dart';
import '../widgets/game_widgets.dart';
import '../widgets/owl_guide.dart';
import '../widgets/word_widgets.dart';
import 'listen_find_screen.dart' show pictureKey;
import 'say_it_screen.dart';
import 'word_map_screen.dart';

enum _Kind { hearPick, readMeaning, meaningPick, yesNo, build }

class _Question {
  _Question(this.kind, this.word, {this.options = const [], this.said, this.pieces = const []});

  final _Kind kind;
  final Word word;

  /// Choices (the right one among them), for hearPick, readMeaning and meaningPick.
  final List<Word> options;

  /// yesNo: the word Giya says (the right word or another one).
  final Word? said;

  /// build: the syllables (or the words of a phrase) mixed with 2 extra ones.
  final List<String> pieces;
}

/// One Word Map level: about 6 quick, mixed questions about one lesson's words
/// (hear it → pick the picture, read it → pick the meaning, meaning → pick the word, yes or no, build it).
/// Wrong answers cost a heart; stars at the end: no mistakes 3★, 1-2 mistakes 2★, more 1★.
/// Every answer is saved (activity "map"), and the finished level too ("map_done", "L5 S3").
class MapLevelScreen extends StatefulWidget {
  const MapLevelScreen({super.key, required this.level, this.offlinePractice = false});

  final MapLevel level;

  /// Offline mode (no learner signed in): no hearts lost, nothing saved; stars kept for this practice only.
  final bool offlinePractice;

  static int questionsFor(MapLevel level) => level.words.length >= 6 ? 7 : 6;

  @override
  State<MapLevelScreen> createState() => _MapLevelScreenState();
}

class _MapLevelScreenState extends State<MapLevelScreen> {
  final repo = Services.words;
  final _random = math.Random();
  late List<_Question> _questions;
  List<Word>? _teacherWords;
  int _index = 0;
  int _mistakes = 0;
  int _right = 0;
  int _combo = 0;
  bool _finished = false;
  bool _preview = true;
  final Set<int> _previewHeard = <int>{}; // "Meet the words": indexes of the words already listened to
  bool _outOfHearts = false;
  int _stars = 0;

  // The question on screen.
  Object? _picked; // the option tapped (a Word, true/false, or the built text)
  bool? _correct;
  final List<int> _built = []; // build: indexes of the pieces tapped
  Timer? _autoNext;
  int _xpPop = 0; // "+10" floating up after a right answer

  ExperienceLevel get _exp => WordMap.experience;

  @override
  void initState() {
    super.initState();
    _questions = _makeQuestions();
    _loadTeacherWords();
    OwlGuide.buddy(hello: 'Level ${widget.level.number}! You can do it, ${OwlGuide.name}!');
    OwlGuide.once(context, 'map_level',
        'Ready, ${OwlGuide.name}? Answer the questions about ${widget.level.topic.name}. A wrong answer costs a heart, so take your time!');
  }

  @override
  void dispose() {
    _autoNext?.cancel();
    Services.audio.stop();
    super.dispose();
  }

  // ------------------------------------------------------------------ questions

  /// Pieces to build: syllables of a word, or the words of a phrase.
  static List<String> _piecesOf(Word w) => w.pangasinan.contains(' ') ? w.pangasinan.split(' ') : w.syllables;

  Future<void> _loadTeacherWords() async {
    final chosen = await assignedActivityPool('map', widget.level.words);
    if (!mounted || chosen == null || chosen.isEmpty || _index != 0 || _right != 0 || _mistakes != 0) return;
    setState(() { _teacherWords = chosen; _questions = _makeQuestions(); });
  }

  List<_Question> _makeQuestions() {
    final words = repo.shuffled(_teacherWords ?? widget.level.words);
    final count = math.min(MapLevelScreen.questionsFor(widget.level), words.length);
    // Wrong choices come from this lesson first, then from the lessons around it.
    final near = <Word>[...(_teacherWords ?? widget.level.words)];
    final topics = repo.topics;
    final at = topics.indexWhere((t) => t.id == widget.level.topic.id);
    for (var d = 1; near.length < 16 && d < topics.length; d++) {
      for (final j in [at - d, at + d]) {
        if (j >= 0 && j < topics.length) near.addAll(repo.wordsInTopic(topics[j].id));
      }
    }
    const kinds = [_Kind.hearPick, _Kind.yesNo, _Kind.readMeaning,
      _Kind.meaningPick, _Kind.build, _Kind.hearPick, _Kind.meaningPick];
    final out = <_Question>[];
    for (var i = 0; i < count; i++) {
      final w = words[i % words.length];
      var kind = kinds[i % kinds.length];
      final pieces = _piecesOf(w);
      if (kind == _Kind.build && (pieces.length < 2 || pieces.length > 6)) kind = _Kind.meaningPick;
      final pics = w.hasPicture;
      final pool = near.where((o) => kind == _Kind.hearPick && pics ? o.hasPicture && pictureKey(o) != pictureKey(w) : true).toList();
      final options = repo.shuffled([w, ...repo.distractors(w, _exp.choices - 1, from: pool)]);
      switch (kind) {
        case _Kind.yesNo:
          final others = repo.distractors(w, 1, from: near);
          out.add(_Question(kind, w, said: (_random.nextBool() || others.isEmpty) ? w : others.first));
        case _Kind.build:
          final extra = repo.shuffled(near.expand(_piecesOf).toSet().where((p) => !pieces.contains(p))).take(2);
          out.add(_Question(kind, w, pieces: repo.shuffled([...pieces, ...extra])));
        default:
          out.add(_Question(kind, w, options: options));
      }
    }
    return out;
  }

  _Question get _q => _questions[_index];

  void _sayIfListening() {
    if (_finished || _outOfHearts) return;
    final q = _q;
    final say = switch (q.kind) { _Kind.hearPick => q.word, _Kind.yesNo => q.said, _Kind.readMeaning => q.word, _ => null };
    if (say != null) {
      Future.delayed(const Duration(milliseconds: 450), () {
        if (mounted && _correct == null && identical(q, _q)) Services.audio.speak(say);
      });
    }
  }

  // ------------------------------------------------------------------ answering

  void _answer(bool right, String given) {
    if (_correct != null) return;
    final q = _q;
    if (!widget.offlinePractice) {
      Services.api.saveResult(wordId: q.word.id, activity: Activity.map, isCorrect: right, answerGiven: given);
    }
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _correct = right;
      if (right) {
        _right++;
        _combo++;
        _xpPop++;
      } else {
        _mistakes++;
        _combo = 0;
      }
    });
    if (right) {
      _autoNext = Timer(const Duration(milliseconds: 1300), () {
        if (mounted) _next();
      });
    } else {
      if (!widget.offlinePractice) Services.game.loseHeart();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) Services.audio.speak(q.word);
      });
      if (!widget.offlinePractice && Services.game.hearts <= 0) {
        // The heart is taken in loseHeart (async); this is the last one.
        _autoNext = Timer(const Duration(milliseconds: 1600), () {
          if (mounted) setState(() => _outOfHearts = true);
        });
      }
    }
  }

  void _pick(Word option) {
    if (_correct != null) return;
    setState(() => _picked = option);
    _answer(option.id == _q.word.id || option.pangasinan == _q.word.pangasinan && option.english == _q.word.english,
        _q.kind == _Kind.readMeaning ? option.english : option.pangasinan);
  }

  void _yesNo(bool yes) {
    if (_correct != null) return;
    setState(() => _picked = yes);
    final q = _q;
    _answer(yes == (q.said!.pangasinan == q.word.pangasinan), '${yes ? 'yes' : 'no'}: ${q.said!.pangasinan}');
  }

  void _tapPiece(int i) {
    if (_correct != null || _built.contains(i)) return;
    final q = _q;
    final target = _piecesOf(q.word);
    setState(() => _built.add(i));
    if (_built.length < target.length) return;
    final sep = q.word.pangasinan.contains(' ') ? ' ' : '';
    final made = _built.map((j) => q.pieces[j]).join(sep);
    _answer(made == target.join(sep), _built.map((j) => q.pieces[j]).join('-'));
  }

  void _undoPiece() {
    if (_correct != null || _built.isEmpty) return;
    setState(() => _built.removeLast());
  }

  void _next() {
    _autoNext?.cancel();
    if (_outOfHearts) return;
    if (_index + 1 >= _questions.length) {
      _finish();
      return;
    }
    setState(() {
      _index++;
      _picked = null;
      _correct = null;
      _built.clear();
    });
    _sayIfListening();
  }

  Future<void> _finish() async {
    final stars = _mistakes == 0 ? 3 : (_mistakes <= 2 ? 2 : 1);
    setState(() {
      _finished = true;
      _stars = stars;
    });
    if (widget.offlinePractice) {
      final best = WordMap.offlineStars[widget.level.number] ?? 0;
      if (stars > best) WordMap.offlineStars[widget.level.number] = stars;
      Services.audio.right();
      return;
    }
    Services.api.saveResult(
      wordId: widget.level.words.first.id,
      activity: Activity.mapDone,
      isCorrect: false,
      answerGiven: 'L${widget.level.number} S$stars',
    );
    await Services.game.recordLevel(widget.level.number, stars, xp: stars * 5, coins: stars * 5);
    Services.audio.right();
  }

  void _restart() => setState(() {
        _questions = _makeQuestions();
        _index = 0;
        _mistakes = 0;
        _right = 0;
        _combo = 0;
        _finished = false;
        _outOfHearts = false;
        _picked = null;
        _correct = null;
        _built.clear();
        _sayIfListening();
      });

  // ------------------------------------------------------------------ page

  @override
  Widget build(BuildContext context) {
    if (_preview) {
      // The task here: listen to every word. Start lesson stays locked until each one was heard.
      final words = widget.level.words;
      final allHeard = _previewHeard.length >= words.length;
      return IgiyaPage(children: [
        const TopBar(title: 'Meet the words'),
        GiyaGuide(message: allHeard
            ? 'Great listening! Now try the lesson.'
            : 'Explore ${widget.level.topic.name} first. Tap 🔊 on every word, then start the lesson! (${_previewHeard.length} of ${words.length} heard)'),
        for (var i = 0; i < words.length; i++)
          IgiyaCard(child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(words[i].pangasinan, style: AppText.display(28)),
              Text(words[i].english, style: AppText.body(18)),
            ])),
            if (_previewHeard.contains(i))
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.check_circle_rounded, color: AppColors.green, semanticLabel: 'Heard'),
              ),
            IconButton(tooltip: 'Hear ${words[i].pangasinan}',
              onPressed: () async {
                await Services.audio.speak(words[i]);
                if (mounted) setState(() => _previewHeard.add(i));
              },
              icon: const Icon(Icons.volume_up_rounded)),
          ])),
        BigButton(label: 'Start lesson', icon: Icons.play_arrow_rounded, onPressed: allHeard ? () {
          Services.audio.stop();
          setState(() => _preview = false);
          _sayIfListening();
        } : null),
      ]);
    }
    if (_outOfHearts) return _OutOfHearts(onBack: () => Navigator.pop(context));
    if (_finished) {
      return _LevelComplete(
        level: widget.level,
        stars: _stars,
        right: _right,
        total: _questions.length,
        onMap: () => Navigator.pop(context),
        onNext: () => Navigator.pop(context, true),
        onAgain: widget.offlinePractice || Services.game.hearts > 0 ? _restart : null,
        practice: widget.offlinePractice,
      );
    }
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final q = _q;
    return IgiyaPage(
      fit: true,
      children: [
        Row(
          children: [
            RoundIconButton(icon: Icons.close_rounded, tooltip: 'Leave level', size: narrow ? 48 : 56, color: AppColors.muted, onPressed: () => Navigator.pop(context)),
            const SizedBox(width: 12),
            Expanded(
              child: ProgressTrack(
                value: (_index + (_correct != null ? 1 : 0)) / _questions.length,
                color: AppColors.green,
                height: 18,
                semanticsLabel: 'Question ${_index + 1} of ${_questions.length}',
              ),
            ),
            const SizedBox(width: 12),
            if (widget.offlinePractice)
              Pill('Practice', background: AppColors.orangeLight, color: AppColors.orangeDark, fontSize: 15)
            else
              ListenableBuilder(listenable: Services.game, builder: (_, __) => HeartsRow(hearts: Services.game.hearts, size: narrow ? 22 : 28)),
          ],
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _prompt(q, narrow),
            if (_correct == true) Positioned.fill(child: IgnorePointer(child: CelebrationBurst(key: ValueKey('c$_index')))),
            if (_correct == true)
              Positioned(
                right: 12,
                top: 0,
                child: IgnorePointer(child: _FloatUp(key: ValueKey('x$_xpPop'), text: _combo >= 2 ? '+10 XP · Combo x$_combo' : '+10 XP')),
              ),
          ],
        ),
        _answers(q, narrow),
        if (_correct == false)
          FeedbackBar(good: false, message: _wrongMessage(q), buttonLabel: 'Next', onPressed: _next)
        else if (_correct == true)
          FeedbackBar(good: true, message: _praise(), buttonLabel: 'Next', onPressed: _next),
        // The word in a sentence, once the question is answered.
        if (_correct != null && exampleFor(q.word, self: true) != null)
          ExampleBox(example: exampleFor(q.word, self: true)!, small: narrow, title: 'In a sentence'),
      ],
    );
  }

  String _praise() => const ['Maong!', 'Galing!', 'Super!', 'Wow!', 'Maong ya maong!'][_index % 5];

  String _wrongMessage(_Question q) => switch (q.kind) {
        _Kind.yesNo => q.said!.pangasinan == q.word.pangasinan
            ? 'Yes! That was ${q.word.pangasinan} (${q.word.english}).'
            : 'Giya said ${q.said!.pangasinan}. This is ${q.word.pangasinan}.',
        _ => 'It’s ${q.word.pangasinan}: ${q.word.english}.',
      };

  String get _title => switch (_q.kind) {
        _Kind.hearPick => 'Listen. Which one is it?',
        _Kind.readMeaning => 'What does it mean?',
        _Kind.meaningPick => 'How do you say it in Pangasinan?',
        _Kind.yesNo => 'Is this the right word?',
        _Kind.build => 'Build the word!',
      };

  Widget _prompt(_Question q, bool narrow) {
    final w = q.word;
    final showHint = _exp.hints;
    final children = <Widget>[
      Text(_title, style: AppText.display(narrow ? 24 : 30), textAlign: TextAlign.center),
      const SizedBox(height: 10),
    ];
    switch (q.kind) {
      case _Kind.hearPick:
        children.add(_BigSpeaker(onTap: () => Services.audio.speak(w)));
      case _Kind.readMeaning:
        children.addAll([
          Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(w.pangasinan, style: AppText.display(narrow ? 44 : 58)))),
            const SizedBox(width: 10),
            RoundIconButton(icon: Icons.volume_up_rounded, tooltip: 'Listen', size: 56, color: AppColors.orange, onPressed: () => Services.audio.speak(w)),
          ]),
        ]);
      case _Kind.meaningPick:
        children.addAll([
          if (w.hasPicture) WordPicture(word: w, size: narrow ? 110 : 150),
          Text(w.english, style: AppText.display(narrow ? 30 : 38, color: AppColors.purple), textAlign: TextAlign.center),
        ]);
      case _Kind.yesNo:
        children.addAll([
          w.hasPicture ? WordPicture(word: w, size: narrow ? 120 : 160) : Text(w.english, style: AppText.display(narrow ? 30 : 38, color: AppColors.purple)),
          if (w.hasPicture && showHint) Text(w.english, style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => Services.audio.speak(q.said!),
            icon: const Icon(Icons.volume_up_rounded, color: AppColors.orange, size: 32),
            label: Text('Hear Giya again', style: AppText.body(18, color: AppColors.orangeDark, weight: FontWeight.w800)),
          ),
        ]);
      case _Kind.build:
        final target = _piecesOf(w);
        final sep = w.pangasinan.contains(' ') ? ' ' : '';
        children.addAll([
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (w.hasPicture) ...[WordPicture(word: w, size: narrow ? 70 : 90), const SizedBox(width: 12)],
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(w.english, style: AppText.display(narrow ? 26 : 32, color: AppColors.purple)),
                if (showHint)
                  TextButton.icon(
                    onPressed: () => Services.audio.speak(w),
                    icon: const Icon(Icons.volume_up_rounded, color: AppColors.orange),
                    label: Text('Hear it', style: AppText.body(17, color: AppColors.orangeDark, weight: FontWeight.w800)),
                  ),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          // The slots being filled.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < target.length; i++)
                Container(
                  constraints: const BoxConstraints(minWidth: 64),
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i < _built.length
                        ? (_correct == null ? AppColors.yellow : (_correct! ? AppColors.greenLight : AppColors.redLight))
                        : AppColors.soft,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.line, width: 3),
                  ),
                  child: Text(i < _built.length ? q.pieces[_built[i]] : '', style: AppText.display(26, color: _correct == null && i < _built.length ? AppColors.onBright : null)),
                ),
            ],
          ),
          if (_correct == false) ...[
            const SizedBox(height: 6),
            Text(target.join(sep == '' ? '·' : ' '), style: AppText.body(20, color: AppColors.greenDark, weight: FontWeight.w900)),
          ],
        ]);
    }
    return IgiyaCard(padding: EdgeInsets.all(narrow ? 16 : 24), child: Column(mainAxisSize: MainAxisSize.min, children: children));
  }

  Widget _answers(_Question q, bool narrow) {
    switch (q.kind) {
      case _Kind.yesNo:
        Color edge(bool yes) {
          if (_picked != yes) return yes ? AppColors.greenDark : AppColors.orangeDark;
          return _correct == true ? AppColors.greenDark : AppColors.redDark;
        }
        return Row(children: [
          Expanded(
            child: BigButton(
              label: 'Yes',
              icon: Icons.thumb_up_alt_rounded,
              color: AppColors.green,
              edge: edge(true),
              textColor: Colors.white,
              height: narrow ? 80 : 96,
              onPressed: _correct != null ? null : () => _yesNo(true),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: BigButton(
              label: 'No',
              icon: Icons.thumb_down_alt_rounded,
              color: AppColors.orange,
              edge: edge(false),
              textColor: Colors.white,
              height: narrow ? 80 : 96,
              onPressed: _correct != null ? null : () => _yesNo(false),
            ),
          ),
        ]);
      case _Kind.build:
        return Column(
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < q.pieces.length; i++)
                  _CandyTile(
                    color: AppColors.logo[i % AppColors.logo.length],
                    used: _built.contains(i),
                    onTap: () => _tapPiece(i),
                    child: Text(q.pieces[i], style: AppText.display(narrow ? 26 : 30, color: Colors.white)),
                  ),
              ],
            ),
            if (_built.isNotEmpty && _correct == null)
              TextButton.icon(onPressed: _undoPiece, icon: const Icon(Icons.undo_rounded), label: Text('Undo', style: AppText.body(17, weight: FontWeight.w800))),
          ],
        );
      default:
        final pictures = q.kind == _Kind.hearPick && q.options.every((o) => o.hasPicture);
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          alignment: WrapAlignment.center,
          children: [
            for (final (i, o) in q.options.indexed)
              _OptionCard(
                color: AppColors.logo[i % AppColors.logo.length],
                state: _correct == null
                    ? null
                    : (o.id == q.word.id ? true : (identical(o, _picked) ? false : null)),
                onTap: _correct != null ? null : () => _pick(o),
                width: pictures ? (narrow ? 130 : 170) : (narrow ? 260 : 330),
                child: pictures
                    ? WordPicture(word: o, size: narrow ? 96 : 130, hideAnswer: true)
                    : (q.kind == _Kind.readMeaning || q.kind == _Kind.hearPick) && o.hasPicture
                        // A meaning with its picture, so a learner who can't read English yet can still answer.
                        // (Pangasinan-word choices get no pictures: the picture would give the answer away.)
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            WordPicture(word: o, size: narrow ? 64 : 84),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(o.english,
                                  textAlign: TextAlign.center, style: AppText.body(narrow ? 20 : 24, weight: FontWeight.w800)),
                            ),
                          ])
                        : Text(
                            q.kind == _Kind.readMeaning || q.kind == _Kind.hearPick ? o.english : o.pangasinan,
                            textAlign: TextAlign.center,
                            style: AppText.body(narrow ? 22 : 26, weight: FontWeight.w800),
                          ),
              ),
          ],
        );
    }
  }
}

class _BigSpeaker extends StatelessWidget {
  const _BigSpeaker({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Listen again',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFFFFB37A), AppColors.orange]),
            boxShadow: [BoxShadow(color: AppColors.orangeDark, offset: const Offset(0, 7))],
          ),
          child: const Icon(Icons.volume_up_rounded, color: Colors.white, size: 64),
        ),
      ),
    );
  }
}

/// An answer choice: white card with a candy-colored edge; green when right, red when picked wrong.
class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.child, required this.color, required this.state, required this.onTap, required this.width});

  final Widget child;
  final Color color;
  final bool? state;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final edge = state == null ? color : (state! ? AppColors.green : AppColors.red);
    return AnimatedScale(
      duration: AppLook.duration(200),
      scale: state == true ? 1.06 : 1,
      child: Material(
        color: state == null ? AppColors.card : (state! ? AppColors.greenLight : AppColors.redLight),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap == null
              ? null
              : () {
                  AppLook.tap();
                  onTap!();
                },
          child: Container(
            width: width,
            constraints: const BoxConstraints(minHeight: 84),
            padding: const EdgeInsets.all(14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: edge, width: 4),
              boxShadow: [BoxShadow(color: edge.withAlpha(120), offset: const Offset(0, 6))],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A syllable like a candy: round, glossy, it pops away when used.
class _CandyTile extends StatelessWidget {
  const _CandyTile({required this.child, required this.color, required this.used, required this.onTap});

  final Widget child;
  final Color color;
  final bool used;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppLook.duration(180),
      opacity: used ? 0.25 : 1,
      child: GestureDetector(
        onTap: used
            ? null
            : () {
                AppLook.tap();
                onTap();
              },
        child: Container(
          constraints: const BoxConstraints(minWidth: 84),
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.white, 0.35)!, color]),
            boxShadow: [BoxShadow(color: Color.lerp(color, Colors.black, 0.3)!, offset: const Offset(0, 6))],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _FloatUp extends StatefulWidget {
  const _FloatUp({super.key, required this.text});

  final String text;

  @override
  State<_FloatUp> createState() => _FloatUpState();
}

class _FloatUpState extends State<_FloatUp> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Opacity(
          opacity: (1 - _c.value).clamp(0, 1),
          child: Transform.translate(offset: Offset(0, -40 * _c.value), child: child),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: AppColors.purple, borderRadius: BorderRadius.circular(999)),
          child: Text(widget.text, style: AppText.body(18, color: Colors.white, weight: FontWeight.w900)),
        ),
      );
}

/// Level finished: the stars pop in one by one, XP and coins won, next level.
class _LevelComplete extends StatefulWidget {
  const _LevelComplete({
    required this.level,
    required this.stars,
    required this.right,
    required this.total,
    required this.onMap,
    required this.onNext,
    required this.onAgain,
    this.practice = false,
  });

  /// Offline practice: no XP or coins are given, so none are shown.
  final bool practice;
  final MapLevel level;
  final int stars;
  final int right;
  final int total;
  final VoidCallback onMap;
  final VoidCallback onNext;
  final VoidCallback? onAgain;

  @override
  State<_LevelComplete> createState() => _LevelCompleteState();
}

class _LevelCompleteState extends State<_LevelComplete> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void initState() {
    super.initState();
    if (AppLook.animations) {
      _c.forward();
    } else {
      _c.value = 1;
    }
    final name = OwlGuide.name;
    final msg = widget.stars == 3
        ? 'Perfect, $name! 3 stars! You know ${widget.level.topic.name} very well.'
        : 'Well done, $name! Play again without mistakes to get 3 stars.';
    OwlGuide.once(context, 'map_done_${widget.stars}', msg, delay: const Duration(milliseconds: 1600));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final xp = widget.right * 10 + widget.stars * 5;
    final coins = widget.stars * 5;
    final word = widget.level.words.first;
    return IgiyaPage(
      fit: true,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            IgiyaCard(
              padding: EdgeInsets.all(narrow ? 20 : 32),
              child: Column(
                children: [
                  Text('Level ${widget.level.number} done!', style: AppText.display(narrow ? 34 : 44)),
                  Text(widget.level.topic.name, style: AppText.body(20, color: AppColors.muted, weight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < 3; i++)
                          Transform.scale(
                            scale: Curves.elasticOut.transform(((_c.value - i * 0.22) / 0.5).clamp(0.0, 1.0)),
                            child: Padding(
                              padding: EdgeInsets.only(bottom: i == 1 ? 18 : 0, left: 4, right: 4),
                              child: Icon(Icons.star_rounded,
                                  size: narrow ? 72 : 96, color: i < widget.stars ? AppColors.yellow : AppColors.line,
                                  shadows: const [Shadow(color: Color(0x44000000), blurRadius: 6, offset: Offset(0, 3))]),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('${widget.right} of ${widget.total} right', style: AppText.body(22, weight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  if (!widget.practice) Wrap(spacing: 10, alignment: WrapAlignment.center, children: [
                    StatChip(emoji: '⚡', text: '+$xp XP', color: AppColors.purpleLight),
                    StatChip(emoji: '🪙', text: '+$coins coins', color: AppColors.cream),
                  ]),
                ],
              ),
            ),
            if (widget.stars >= 2) const Positioned.fill(child: IgnorePointer(child: CelebrationBurst(count: 18))),
          ],
        ),
        BigButton(
          label: 'Next level',
          icon: Icons.arrow_forward_rounded,
          iconRight: true,
          color: AppColors.green,
          edge: AppColors.greenDark,
          textColor: Colors.white,
          onPressed: widget.onNext,
        ),
        Row(children: [
          Expanded(child: BigButton(label: 'Map', icon: Icons.map_rounded, height: 72, onPressed: widget.onMap)),
          const SizedBox(width: 14),
          Expanded(
            child: BigButton(
              label: 'Play again',
              icon: Icons.replay_rounded,
              height: 72,
              color: AppColors.teal,
              edge: AppColors.tealDark,
              textColor: Colors.white,
              onPressed: widget.onAgain,
            ),
          ),
        ]),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SayItScreen(singleWord: word))),
          icon: const Icon(Icons.mic_rounded, color: AppColors.pink),
          label: Text('Bonus: say “${word.pangasinan}” out loud', style: AppText.body(19, color: AppColors.pinkDark, weight: FontWeight.w800)),
        ),
      ],
    );
  }
}

class _OutOfHearts extends StatelessWidget {
  const _OutOfHearts({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return IgiyaPage(
      fit: true,
      children: [
        IgiyaCard(
          child: Column(
            children: [
              const Text('💔', style: TextStyle(fontSize: 80)),
              Text('Out of hearts!', style: AppText.display(40)),
              const SizedBox(height: 8),
              Text('Practise in Activities, Quizzes or Say It to win hearts back,\nor wait for them to come back.',
                  textAlign: TextAlign.center, style: AppText.body(20, color: AppColors.muted, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              NextHeartText(style: AppText.body(20, color: AppColors.redDark, weight: FontWeight.w800)),
            ],
          ),
        ),
        BigButton(label: 'Back to the map', icon: Icons.map_rounded, onPressed: onBack),
      ],
    );
  }
}
