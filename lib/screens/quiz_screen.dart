import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/owl.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'listen_find_screen.dart' show SpeakerButton, pictureKey;
import 'quiz_levels_screen.dart';
import '../widgets/owl_guide.dart';

class _Question {
  _Question(this.target, this.choices);
  final Word target;
  final List<Word> choices;
}

class _Answer {
  _Answer(this.word, this.right, {this.missed = false});
  final Word word;
  final bool right;

  /// Not answered because the time ran out.
  final bool missed;
}

/// A scored, timed quiz. Easy: picture → word. Medium: listen → word.
/// Hard: read the word → meaning. When the clock reaches 0:00 the quiz ends
/// and the questions left are shown as missed. Easy only uses words with a picture;
/// with fewer words than questions the quiz is shorter.
class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.level});

  final QuizLevel level;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final repo = Services.words;
  late String _session;
  late List<_Question> _questions;
  final List<_Answer> _answers = [];
  int _q = 0;
  int? _picked;
  int? _selectedChoiceId;
  List<Word>? _teacherTargets;
  Timer? _timer;
  int _secondsLeft = 0;
  bool _timeUp = false;
  bool _finished = false;

  QuizLevel get level => widget.level;

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _start();
    _fetchTeacherTargets();
  }

  Future<void> _fetchTeacherTargets() async {
    final activity = 'quiz_${level.key}';
    final base = level == QuizLevel.easy ? repo.picturePool(50) : repo.pool(50);
    final selected = await assignedActivityPool(activity, base);
    if (!mounted || selected == null || _q != 0 || _answers.isNotEmpty) return;
    setState(() { _teacherTargets = selected; _start(); });
  }

  @override
  void dispose() {
    _timer?.cancel();
    Services.audio.stop();
    super.dispose();
  }

  void _start() {
    _session = ApiService.newQuizSession();
    final need = level.questions + level.choices;
    // Easy shows the picture, so its words (and wrong answers) must have one.
    final pool = level == QuizLevel.easy ? repo.picturePool(need) : repo.pool(need);
    List<Word> wrongFor(Word t) => level == QuizLevel.easy
        ? repo.distractors(t, level.choices - 1, from: pool.where((w) => pictureKey(w) != pictureKey(t)).toList())
        : repo.distractors(t, level.choices - 1, from: pool);
    _questions = [
      for (final t in repo.sample(level.questions, from: _teacherTargets ?? pool)) _Question(t, repo.shuffled([t, ...wrongFor(t)])),
    ];
    _answers.clear();
    _q = 0;
    _picked = null;
    _selectedChoiceId = null;
    _timeUp = false;
    _finished = false;
    _secondsLeft = level.seconds;
    _timer?.cancel();
    if (_questions.isEmpty) {
      _finish(); // no words to ask
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _autoPlay();
  }

  void _tick() {
    if (!mounted || _finished) return;
    setState(() {
      _secondsLeft--;
      if (_secondsLeft <= 0) {
        _secondsLeft = 0;
        _timeUp = true;
        _finish();
      }
    });
  }

  /// Ends the quiz: stops the clock and marks unanswered questions as missed.
  void _finish() {
    _timer?.cancel();
    _finished = true;
    Services.audio.stop();
    final answered = _answers.length;
    for (var i = answered; i < _questions.length; i++) {
      _answers.add(_Answer(_questions[i].target, false, missed: true));
    }
    _q = _questions.length;
  }

  void _autoPlay() {
    if (level != QuizLevel.medium || _q >= _questions.length) return;
    final t = _questions[_q].target;
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted && !_finished) Services.audio.speak(t);
    });
  }

  String _label(Word w) => level == QuizLevel.hard ? w.english : w.pangasinan;

  void _choose(Word w) {
    if (_finished || _picked != null) return;
    setState(() => _selectedChoiceId = w.id);
  }

  void _submit() {
    if (_finished || _picked != null || _selectedChoiceId == null) return;
    final w = _questions[_q].choices.firstWhere((c) => c.id == _selectedChoiceId);
    _answer(w);
  }

  void _answer(Word w) {
    if (_finished || _picked != null) return;
    final t = _questions[_q].target;
    final right = w.id == t.id;
    Services.api.saveResult(
      wordId: t.id,
      activity: Activity.quiz,
      isCorrect: right,
      answerGiven: _label(w),
      sessionCode: _session,
      difficulty: level.key,
    );
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _picked = w.id;
      _answers.add(_Answer(t, right));
    });
  }

  void _next() => setState(() {
        if (_q + 1 >= _questions.length) {
          _finish();
          return;
        }
        _q++;
        _picked = null;
        _selectedChoiceId = null;
        _autoPlay();
      });

  static String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_finished || _q >= _questions.length) return _results(context);
    final question = _questions[_q];
    final t = question.target;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final land = context.isLandscape;
    final short = context.isShort;
    final gap = narrow || short ? 16.0 : 24.0;
    final answered = _picked != null;
    final right = answered && _picked == t.id;
    final hurry = _secondsLeft <= 10;

    final askStyle = AppText.display(narrow || short ? 26 : 34);
    Widget prompt;
    switch (level) {
      case QuizLevel.easy:
        prompt = Column(children: [
          Text('Which word is this?', style: askStyle, textAlign: TextAlign.center),
          SizedBox(height: short ? 10 : 16),
          // Tap the picture to hear the word.
          WordPicture(
            word: t,
            size: (screenHeight * (land ? 0.3 : 0.2)).clamp(96.0, narrow ? 150.0 : 220.0),
            speakOnTap: true,
          ),
        ]);
      case QuizLevel.medium:
        prompt = Column(children: [
          Text('Listen. Which word did you hear?', style: askStyle, textAlign: TextAlign.center),
          SizedBox(height: short ? 12 : 20),
          SpeakerButton.round(onPressed: () => Services.audio.speak(t)),
        ]);
      case QuizLevel.hard:
        prompt = Column(children: [
          Text('What does this word mean?', style: askStyle, textAlign: TextAlign.center),
          SizedBox(height: short ? 10 : 16),
          FittedBox(child: Text(t.pangasinan, style: AppText.display(narrow || short ? 64 : 88))),
        ]);
    }

    ChoiceState stateOf(Word c) => !answered
        ? (c.id == _selectedChoiceId ? ChoiceState.selected : ChoiceState.idle)
        : c.id == t.id
            ? ChoiceState.right
            : (c.id == _picked ? ChoiceState.wrong : ChoiceState.disabled);

    // Easy and Medium answers are Pangasinan words: a small "a·SO" line shows how to say each.
    // Hard answers are English meanings: no hint.
    String? hintOf(Word c) => level == QuizLevel.hard ? null : c.pronunciationHint;

    // 2 or 3 choices: one wide row each. 4 choices: a 2 × 2 grid.
    // Shorter tiles when sideways or on a short screen, so the answers fit without scrolling.
    final Widget choices = question.choices.length <= 3
        ? GapColumn(
            gap: short ? 16 : 22,
            children: [
              for (final c in question.choices)
                ChoiceTile(
                  semanticLabel: _label(c),
                  hint: hintOf(c),
                  height: short ? 76 : (narrow ? 90 : (land ? 100 : 112)),
                  state: stateOf(c),
                  onTap: () => _choose(c),
                  child: Text(_label(c), style: AppText.display(46)),
                ),
            ],
          )
        : GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            clipBehavior: Clip.none, // don't cut off the cards' bottom edge
            mainAxisSpacing: short ? 16 : 22,
            crossAxisSpacing: 20,
            childAspectRatio: narrow ? 1.6 : (short ? 3.0 : 2.4),
            children: [
              for (final c in question.choices)
                ChoiceTile(
                  semanticLabel: _label(c),
                  hint: hintOf(c),
                  height: double.infinity,
                  state: stateOf(c),
                  onTap: () => _choose(c),
                  child: Text(_label(c), style: AppText.display(34)),
                ),
            ],
          );

    return IgiyaPage(
      fit: true,
      children: [
        TopBar(
          title: 'Quiz',
          trailing: Pill.counter('${level.label} · ${_q + 1} of ${_questions.length}', color: level.dark),
        ),
        Row(
          children: [
            Expanded(
              child: ProgressTrack(
                value: _q / _questions.length,
                color: AppColors.purple,
                background: AppColors.line,
                height: 18,
                semanticsLabel: 'Quiz progress: question ${_q + 1} of ${_questions.length}',
              ),
            ),
            const SizedBox(width: 16),
            Semantics(
              label: 'Time left ${_clock(_secondsLeft)}',
              liveRegion: hurry,
              child: Pill(
                _clock(_secondsLeft),
                background: hurry ? AppColors.redLight : AppColors.card,
                color: hurry ? AppColors.redDark : AppColors.purpleDark,
                icon: Icons.timer_outlined,
                iconColor: hurry ? AppColors.red : AppColors.purple,
                shadow: true,
                fontSize: 20,
              ),
            ),
          ],
        ),
        // Sideways: the question on the left, the answers on the right. Upright: stacked.
        SplitView(
          minWidth: land ? 600 : 860,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: IgiyaCard(padding: EdgeInsets.all(short ? 18 : 28), child: Center(child: prompt)),
          end: choices,
        ),
        if (!answered) ...[
          BigButton(label: 'SUBMIT', icon: Icons.check_circle_outline, onPressed: _selectedChoiceId == null ? null : _submit, color: AppColors.purple, textColor: Colors.white),
        ],
        if (answered) ...[
          FeedbackBar(
            good: right,
            message: right ? 'Correct! ${t.pangasinan} means ${t.english}.' : 'The correct answer is: ${_label(t)} (${t.english}).',
            buttonLabel: _q + 1 < _questions.length ? 'Continue' : 'See score',
            onPressed: _next,
          ),
          // The word in a sentence, once it is answered (before, it would give the answer away).
          if (exampleFor(t, self: true) case final ex?) ExampleBox(example: ex, small: narrow || short, title: 'In a sentence'),
        ] else
          Text('Tap your answer', textAlign: TextAlign.center, style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800)),
      ],
    );
  }

  Widget _results(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final score = _answers.where((a) => a.right).length;
    final total = _questions.length;
    final ratio = total == 0 ? 0.0 : score / total;
    final stars = ratio >= 0.9 ? 3 : (ratio >= 0.6 ? 2 : (score > 0 ? 1 : 0));
    final title = total == 0 ? 'No words yet' : _timeUp ? 'Time’s up!' : (score == total ? 'Perfect!' : (ratio >= 0.6 ? 'Maong!' : 'Good try!'));
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Quiz', trailing: Pill.counter(level.label, color: level.dark)),
        IgiyaCard(
          padding: EdgeInsets.all(narrow ? 22 : 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Pill(
                  _timeUp ? 'Time ran out' : 'Time left ${_clock(_secondsLeft)}',
                  background: _timeUp ? AppColors.orangeLight : AppColors.purpleLight,
                  color: _timeUp ? AppColors.orangeDark : AppColors.purpleDark,
                  icon: Icons.timer_outlined,
                  fontSize: 16,
                ),
              ),
              Row(
                children: [
                  Owl(size: narrow ? 84 : 120),
                  SizedBox(width: narrow ? 16 : 34),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(child: Text(title, style: AppText.display(narrow ? 52 : 76))),
                        Text('You got $score of $total right!', style: AppText.body(narrow ? 20 : 26, color: AppColors.muted, weight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Semantics(
                          label: '$stars of 3 stars',
                          excludeSemantics: true,
                          child: Row(children: [
                            for (var i = 0; i < 3; i++) Icon(Icons.star_rounded, size: narrow ? 42 : 56, color: i < stars ? AppColors.yellow : AppColors.line),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (Services.locks.active) ...[
                const SizedBox(height: 18),
                _PassBanner(level: level, percent: total == 0 ? 0 : (score * 100 / total).round()),
              ],
            ],
          ),
        ),
        Text('Your answers', style: AppText.display(30)),
        IgiyaCard(
          padding: const EdgeInsets.all(22),
          child: LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth > 480 ? 2 : 1;
              final itemW = (box.maxWidth - (cols - 1) * 16) / cols;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [for (final a in _answers) SizedBox(width: itemW, child: _AnswerChip(answer: a))],
              );
            },
          ),
        ),
        Row(
          children: [
            Expanded(
              child: BigButton(
                label: 'Levels',
                color: Colors.white,
                edge: AppColors.line,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: BigButton(
                label: 'Play again',
                icon: Icons.replay_rounded,
                onPressed: () => setState(_start),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Locked levels: did this run pass, and does it open the next level?
class _PassBanner extends StatelessWidget {
  const _PassBanner({required this.level, required this.percent});

  final QuizLevel level;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final need = Services.locks.passRate;
    final passed = percent >= need;
    final i = QuizLevel.values.indexOf(level);
    final next = i + 1 < QuizLevel.values.length ? QuizLevel.values[i + 1] : null;
    final nextLabel = next?.label ?? '';
    final opens = next != null && !Services.locks.levelOpen(next.key);
    final message = passed
        ? (opens ? 'You passed with $percent%! $nextLabel is open now.' : 'You passed with $percent%!')
        : 'You got $percent%. Get $need% to pass${opens ? ' and open $nextLabel' : ''}. Try again!';
    return Semantics(
      liveRegion: true,
      label: message,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(color: passed ? AppColors.greenLight : AppColors.orangeLight, borderRadius: BorderRadius.circular(22)),
        child: Row(
          children: [
            Text(passed ? (opens ? '🔓' : '🏁') : '💪', style: const TextStyle(fontSize: 34)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(message, style: AppText.body(19, color: passed ? AppColors.greenDark : AppColors.feedbackOrangeInk, weight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnswerChip extends StatelessWidget {
  const _AnswerChip({required this.answer});

  final _Answer answer;

  @override
  Widget build(BuildContext context) {
    final a = answer;
    return Semantics(
      label: '${a.word.pangasinan}, ${a.word.english}, ${a.right ? 'right' : (a.missed ? 'missed' : 'wrong')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: a.right ? AppColors.greenLight : (a.missed ? AppColors.soft : AppColors.orangeLight),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            IconCircle(
              size: 40,
              background: a.right ? AppColors.green : (a.missed ? AppColors.hint : AppColors.orange),
              icon: a.right ? Icons.check_rounded : (a.missed ? Icons.timer_off_outlined : Icons.close_rounded),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(a.word.pangasinan, style: AppText.display(28), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(a.word.english,
                  style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800), overflow: TextOverflow.ellipsis, textAlign: TextAlign.right),
            ),
          ],
        ),
      ),
    );
  }
}
