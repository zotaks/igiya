import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/celebration.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'activities_screen.dart';
import '../widgets/owl_guide.dart';
import 'listen_find_screen.dart' show SpeakerButton, pictureKey;

/// Yes or No: a picture, and Giya says a Pangasinan word. Is it the right word for the picture?
/// Quick and easy for the youngest learners. 6 rounds; about half are "yes".
/// Fair questions: only words a native speaker recorded (so Giya's word can always be heard), and a wrong word from
/// another topic, never one that means nearly the same (no "we are going now" for the goodbye picture).
/// The picture's word in a sentence is shown as a help before answering.
class YesNoScreen extends StatefulWidget {
  const YesNoScreen({super.key});

  @override
  State<YesNoScreen> createState() => _YesNoScreenState();
}

class _YesNoScreenState extends State<YesNoScreen> {
  static const rounds = 6;
  final repo = Services.words;
  final _random = math.Random();
  late List<Word> _pictures;
  late List<Word> _targets;
  late Word _said;
  int _round = 0;
  int _score = 0;
  List<Word>? _teacherTargets;
  bool? _answeredRight; // null: not answered yet
  Timer? _autoNext;

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _start();
    _fetchTeacherTargets();
  }

  @override
  void dispose() {
    _autoNext?.cancel();
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _fetchTeacherTargets() async {
    final selected = await assignedActivityPool('yes_no', repo.picturePool(100));
    if (!mounted || selected == null || _round != 0 || _answeredRight != null) return;
    setState(() { _teacherTargets = selected; _start(); });
  }

  void _start() {
    final all = repo.picturePool(60);
    final recorded = all.where(Services.audio.hasRecording).toList();
    _pictures = recorded.length >= rounds + 4 ? recorded : all;
    _targets = repo.sample(rounds, from: _teacherTargets ?? _pictures);
    _round = 0;
    _score = 0;
    _newRound();
  }

  void _newRound() {
    _autoNext?.cancel();
    _answeredRight = null;
    if (_round >= _targets.length) return;
    final t = _targets[_round];
    final key = pictureKey(t);
    final topicOf = {for (final x in repo.topics) x.id: x.category};
    final others = repo.distractors(t, 1,
        from: _pictures.where((w) => pictureKey(w) != key && topicOf[w.topicId] != topicOf[t.topicId]).toList());
    _said = (_random.nextBool() || others.isEmpty) ? t : others.first;
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted && _answeredRight == null) Services.audio.speak(_said);
    });
  }

  void _answer(bool yes) {
    if (_answeredRight != null) return;
    final t = _targets[_round];
    final right = yes == (_said.id == t.id);
    Services.api.saveResult(wordId: t.id, activity: Activity.yesNo, isCorrect: right, answerGiven: '${yes ? 'yes' : 'no'}: ${_said.pangasinan}');
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _answeredRight = right;
      if (right) _score++;
    });
    if (right) {
      _autoNext = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) _next();
      });
    } else {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) Services.audio.speak(t); // the right word for this picture
      });
    }
  }

  void _next() => setState(() {
        _round++;
        _newRound();
      });

  @override
  Widget build(BuildContext context) {
    if (_targets.isEmpty) {
      return const IgiyaPage(children: [
        TopBar(title: 'Yes or No'),
        GiyaGuide(message: 'There are no words with pictures yet. Ask your teacher to add some!'),
      ]);
    }
    if (_round >= _targets.length) {
      return RoundsDoneView(title: 'Yes or No', score: _score, total: _targets.length, onPlayAgain: () => setState(_start));
    }
    final t = _targets[_round];
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final land = context.isLandscape;
    final answered = _answeredRight != null;
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Yes or No', trailing: Pill.counter('${_round + 1} of ${_targets.length}', color: AppColors.greenDark)),
        SplitView(
          minWidth: land ? 600 : 860,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: Stack(
            clipBehavior: Clip.none,
            children: [
              IgiyaCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    WordPicture(word: t, size: narrow ? 170 : 230),
                    // A clue before answering: the picture's word used in a simple English sentence.
                    if (!answered && englishClueFor(t) != null) ...[
                      const SizedBox(height: 14),
                      ExampleBox(example: englishClueFor(t)!, small: true, title: 'Clue'),
                    ],
                    // After answering: the word in a sentence (Pangasinan when there is one, else English).
                    if (answered && exampleFor(t, self: true) != null) ...[
                      const SizedBox(height: 10),
                      ExampleBox(example: exampleFor(t, self: true)!, small: true, title: 'In a sentence'),
                    ],
                    if (answered) ...[
                      const SizedBox(height: 10),
                      Text(t.pangasinan, style: AppText.display(narrow ? 44 : 56)),
                      Text(t.english, style: AppText.body(20, color: AppColors.muted, weight: FontWeight.w800)),
                    ],
                  ],
                ),
              ),
              if (_answeredRight == true) Positioned.fill(child: CelebrationBurst(key: ValueKey(_round))),
            ],
          ),
          end: GapColumn(
            children: [
              const GiyaGuide(message: 'Listen to Giya. Is this the right word for the picture?'),
              SpeakerButton(onPressed: () => Services.audio.speak(_said)),
              Row(
                children: [
                  Expanded(
                    child: BigButton(
                      label: 'Yes',
                      icon: Icons.thumb_up_alt_rounded,
                      color: AppColors.green,
                      edge: AppColors.greenDark,
                      textColor: Colors.white,
                      height: narrow ? 84 : 100,
                      onPressed: answered ? null : () => _answer(true),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: BigButton(
                      label: 'No',
                      icon: Icons.thumb_down_alt_rounded,
                      color: AppColors.orange,
                      edge: AppColors.orangeDark,
                      textColor: Colors.white,
                      height: narrow ? 84 : 100,
                      onPressed: answered ? null : () => _answer(false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_answeredRight == true)
          FeedbackBar(good: true, message: 'Maong! Next one coming…', buttonLabel: 'Next', onPressed: _next)
        else if (_answeredRight == false)
          FeedbackBar(
            good: false,
            message: _said.id == t.id ? 'It was right: this is ${t.pangasinan}.' : 'Giya said ${_said.pangasinan}. This is ${t.pangasinan}.',
            buttonLabel: 'Next',
            onPressed: _next,
          ),
      ],
    );
  }
}
