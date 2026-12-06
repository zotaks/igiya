import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'activities_screen.dart';
import '../widgets/owl_guide.dart';

/// What a word's picture looks like (image, color or emoji): two words with the same
/// key can't both be choices in a picture game.
String pictureKey(Word w) => (w.imageFile ?? '').isNotEmpty
    ? 'image:${w.imageFile}'
    : (w.colorHex != null ? 'color:${w.colorHex!.toLowerCase()}' : 'emoji:${(w.picture ?? '').trim()}');

/// Listen & Find: hear a word, tap the matching picture (5 rounds, 4 pictures).
/// Only words with a picture are used (many words have none yet).
class ListenFindScreen extends StatefulWidget {
  const ListenFindScreen({super.key});

  @override
  State<ListenFindScreen> createState() => _ListenFindScreenState();
}

class _ListenFindScreenState extends State<ListenFindScreen> {
  static const rounds = 5;
  final repo = Services.words;
  late List<Word> _pictures;
  late List<Word> _targets;
  late List<Word> _choices;
  int _round = 0;
  int _score = 0;
  int? _picked;
  int? _selectedChoiceId;
  bool _submitted = false;
  List<Word>? _teacherTargets;
  bool _solved = false;

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _start();
    _fetchTeacherTargets();
  }

  Future<void> _fetchTeacherTargets() async {
    final selected = await assignedActivityPool('listen_find', repo.picturePool(100));
    if (!mounted || selected == null || _round != 0 || _submitted) return;
    setState(() { _teacherTargets = selected; _start(); });
  }

  @override
  void dispose() {
    Services.audio.stop();
    super.dispose();
  }

  void _start() {
    // Words a native speaker recorded first, so every word can be heard (even without Giya's AI voice).
    final all = repo.picturePool(60);
    final recorded = all.where(Services.audio.hasRecording).toList();
    _pictures = recorded.length >= rounds + 3 ? repo.shuffled(recorded).take(rounds + 3).toList() : repo.picturePool(rounds + 3);
    // Fewer picture words than rounds: play as many rounds as there are words.
    // Always include the teacher-selected targets even when randomized picture candidates differ.
    if (_teacherTargets != null) {
      final all = [..._teacherTargets!, ..._pictures];
      final seenIds = <int>{};
      _pictures = all.where((w) => seenIds.add(w.id)).toList();
    }
    _targets = repo.sample(rounds, from: _teacherTargets ?? _pictures);
    _round = 0;
    _score = 0;
    _newRound();
  }

  void _newRound() {
    _picked = null;
    _selectedChoiceId = null;
    _submitted = false;
    _solved = false;
    if (_round >= _targets.length) return;
    final t = _targets[_round];
    final key = pictureKey(t);
    _choices = repo.shuffled([t, ...repo.distractors(t, 3, from: _pictures.where((w) => pictureKey(w) != key).toList())]);
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) Services.audio.speak(t);
    });
  }

  void _choose(Word w) {
    if (_submitted) return;
    setState(() => _selectedChoiceId = w.id);
  }

  void _submit() {
    if (_submitted || _selectedChoiceId == null) return;
    final w = _choices.firstWhere((c) => c.id == _selectedChoiceId);
    _pick(w);
  }

  void _pick(Word w) {
    if (_submitted) return;
    _submitted = true;
    final t = _targets[_round];
    final right = w.id == t.id;
    Services.api.saveResult(wordId: t.id, activity: Activity.listenFind, isCorrect: right, answerGiven: w.pangasinan);
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _picked = w.id;
      if (right) {
        _solved = true;
        _score++;
      }
    });
  }

  void _next() => setState(() {
        _round++;
        _newRound();
      });

  @override
  Widget build(BuildContext context) {
    if (_targets.isEmpty) {
      return const IgiyaPage(children: [
        TopBar(title: 'Listen & Find'),
        GiyaGuide(message: 'There are no words with pictures yet. Ask your teacher to add some!'),
      ]);
    }
    if (_round >= _targets.length) {
      return RoundsDoneView(title: 'Listen & Find', score: _score, total: _targets.length, onPlayAgain: () => setState(_start));
    }
    final t = _targets[_round];
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final land = context.isLandscape;
    final short = context.isShort;
    final gap = narrow || short ? 16.0 : 24.0;
    final feedback = _solved
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            FeedbackBar(good: true, message: 'Maong! ${t.pangasinan} means ${t.english}.', buttonLabel: 'Next', onPressed: _next),
            if (exampleFor(t, self: true) case final ex?) ...[
              const SizedBox(height: 12),
              ExampleBox(example: ex, small: MediaQuery.sizeOf(context).width < 520, title: 'In a sentence'),
            ],
          ])
        : (_picked != null
            ? FeedbackBar(good: false, message: 'The correct answer is: ${t.pangasinan} (${t.english}).', buttonLabel: 'Continue', onPressed: _next)
            : null);
    // No syllable hints here: the child must find the picture from the sound.
    final grid = GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      clipBehavior: Clip.none, // don't cut off the cards' bottom edge
      mainAxisSpacing: short ? 18 : 24,
      crossAxisSpacing: short ? 16 : 22,
      childAspectRatio: short ? 2.0 : 1.6,
      children: [
        for (final c in _choices)
          ChoiceTile(
            semanticLabel: c.english,
            height: double.infinity,
            state: _submitted
                ? (c.id == t.id ? ChoiceState.right : (c.id == _picked ? ChoiceState.wrong : ChoiceState.disabled))
                : (c.id == _selectedChoiceId ? ChoiceState.selected : ChoiceState.idle),
            onTap: () => _choose(c),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(height: narrow ? 75 : 110, child: Center(child: WordPicture(word: c, size: narrow ? 72 : 100, hideAnswer: true))),
              const SizedBox(height: 4),
              Text(c.english, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: AppText.body(narrow ? 13 : 17, weight: FontWeight.w800)),
            ]),
          ),
      ],
    );
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Listen & Find', trailing: Pill.counter('${_round + 1} of ${_targets.length}', color: AppColors.tealDark)),
        // Sideways: Giya and the speaker on the left, the pictures on the right.
        SplitView(
          minWidth: land ? 600 : 860,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: GapColumn(
            gap: gap,
            children: [
              const GiyaGuide(message: 'Listen to the word, then tap the right picture!'),
              SpeakerButton(onPressed: () => Services.audio.speak(t)),
            ],
          ),
          end: grid,
        ),
        if (!_submitted)
          BigButton(label: 'SUBMIT', icon: Icons.check_circle_outline,
            onPressed: _selectedChoiceId == null ? null : _submit,
            color: AppColors.purple, textColor: Colors.white),
        if (feedback != null) feedback,
      ],
    );
  }
}

/// "Tap to hear the word again": a white card with a big orange play button.
/// Use [SpeakerButton.round] for just the round button (Medium quiz).
class SpeakerButton extends StatelessWidget {
  const SpeakerButton({super.key, required this.onPressed}) : round = false;

  const SpeakerButton.round({super.key, required this.onPressed}) : round = true;

  final VoidCallback onPressed;
  final bool round;

  @override
  Widget build(BuildContext context) {
    if (round) {
      return Semantics(
        button: true,
        label: 'Tap to listen again',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _play(140, 76),
              const SizedBox(height: 18),
              Text('Tap to listen again', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800)),
            ],
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: 'Tap to hear the word again',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        // Sized from its own width: it may sit in half of a sideways screen.
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow = box.maxWidth < 440;
            return IgiyaCard(
              padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 28, vertical: narrow ? 14 : 19),
              child: Row(
                children: [
                  narrow ? _play(88, 46) : _play(112, 60),
                  SizedBox(width: narrow ? 16 : 28),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(fit: BoxFit.scaleDown, child: Text('Tap to hear', style: AppText.display(narrow ? 28 : 36))),
                        Text('the word again', style: AppText.body(narrow ? 17 : 20, color: AppColors.muted, weight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  if (box.maxWidth >= 580)
                    Row(
                      children: [
                        for (final h in const [18.0, 34.0, 52.0, 30.0, 44.0, 22.0, 38.0, 16.0])
                          Container(
                            width: 8,
                            height: h,
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: BoxDecoration(color: AppColors.orange.withAlpha(89), borderRadius: BorderRadius.circular(4)),
                          ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _play(double size, double iconSize) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.orange,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: AppColors.orangeDark, offset: const Offset(0, 7))],
        ),
        child: Icon(Icons.volume_up_rounded, color: Colors.white, size: iconSize),
      );
}
