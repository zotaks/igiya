import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'say_it_screen.dart';

/// Learn Words: one word at a time with picture, syllables, meaning and audio.
class WordCardScreen extends StatefulWidget {
  const WordCardScreen(
      {super.key,
      required this.topic,
      this.words,
      this.offlinePractice = false});

  final Topic topic;
  final bool offlinePractice;

  /// The cards to show instead of the topic's own words (Home → Phrases: every phrase lesson at once).
  final List<Word>? words;

  @override
  State<WordCardScreen> createState() => _WordCardScreenState();
}

class _WordCardScreenState extends State<WordCardScreen> {
  late List<Word> _words =
      widget.words ?? Services.words.wordsInTopic(widget.topic.id);
  int _index = 0;
  final Set<int> _completedWordIds = <int>{};

  @override
  void initState() {
    super.initState();
    _restoreCompletedWords();
    if (!widget.offlinePractice) {
      _loadAssignedLesson();
    }
  }

  /// Restore Learn Words cards already completed by this learner on this device.
  /// This makes leaving a lesson with Back and opening it again resume progress
  /// instead of forcing the learner to repeat cards that were already passed.
  void _restoreCompletedWords() {
    final student = Services.session.student;
    if (student == null) return;
    _completedWordIds.addAll(Services.session.completedWordCards(student.id));
    _resumeAtFirstIncomplete();
  }

  void _resumeAtFirstIncomplete() {
    if (_words.isEmpty) return;
    final firstIncomplete =
        _words.indexWhere((word) => !_completedWordIds.contains(word.id));
    _index = firstIncomplete < 0 ? _words.length - 1 : firstIncomplete;
  }

  @override
  void dispose() {
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _loadAssignedLesson() async {
    final selected = await assignedActivityPool('learn_words', _words);
    if (!mounted || selected == null || selected.isEmpty) return;
    setState(() {
      _words = selected;
      // Do not clear completed cards here. They belong to the learner, not to
      // this temporary screen instance. Resume at the first unfinished card.
      _resumeAtFirstIncomplete();
    });
  }

  /// Listen only plays the word; it never completes the card.
  Future<void> _listenToWord(Word word) => Services.audio.speak(word);

  /// The card's task: SAY the word. Say It! checks it (Giya AI or the device recognizer); only a
  /// correct answer completes the card (saved as learned) and unlocks Next word / Done!.
  /// Said right and Next tapped in Say It!: go straight on to the next word.
  Future<void> _sayWord(Word word) async {
    final outcome = await Navigator.of(context).push<SayItResult>(
      MaterialPageRoute(
        builder: (_) => SayItScreen(singleWord: word),
      ),
    );

    if (!mounted || outcome == null) return;

    if (!outcome.practised) {
      _finishWord(word);
    }
    if (outcome.next) {
      if (_index < _words.length - 1) {
        _go(1);
      } else {
        Navigator.of(context).pop();
      }
    }
  }

  void _finishWord(Word word) {
    if (_completedWordIds.contains(word.id)) return;
    setState(() => _completedWordIds.add(word.id));

    // Save locally immediately, before navigation can close this screen.
    // The existing SessionService key is scoped by server + device + student,
    // so progress remains isolated between learners/tablets.
    final student = Services.session.student;
    if (student != null) {
      Services.session.rememberCompletedWordCards(student.id, [word.id]);
    }

    if (!widget.offlinePractice) {
      Services.api.saveResult(
          wordId: word.id, activity: Activity.learnWords, isCorrect: true);
    }
  }

  void _go(int delta) {
    setState(() => _index = (_index + delta).clamp(0, _words.length - 1));
    Services.audio.stop();
  }

  @override
  Widget build(BuildContext context) {
    if (_words.isEmpty) {
      return IgiyaPage(children: [
        TopBar(title: widget.topic.name),
        Text('No words yet.', style: AppText.body(22))
      ]);
    }
    final w = _words[_index];
    final last = _index == _words.length - 1;
    final completed = _completedWordIds.contains(w.id);
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 520;
    final land = context.isLandscape;
    final short = context.isShort;
    final gap = narrow || short ? 16.0 : 24.0;
    // Sideways: the card sits next to the buttons, so the picture follows the screen height.
    final pictureSize = (screen.height * (land ? 0.32 : 0.24))
        .clamp(96.0, narrow ? 200.0 : 280.0);

    final card = IgiyaCard(
      padding: EdgeInsets.symmetric(
          horizontal: 28, vertical: narrow || short ? 22 : (land ? 28 : 40)),
      child: Column(
        children: [
          // Tap the picture: the real animal sound for animal words that have one, else the word.
          WordPicture(
              word: w,
              size: pictureSize,
              speakOnTap: true,
              animalSoundOnTap: true),
          SizedBox(height: short ? 10 : 18),
          FittedBox(
              child: Text(w.pangasinan,
                  style: AppText.display(
                      short ? 56 : (narrow ? 72 : (land ? 88 : 112))))),
          SizedBox(height: short ? 8 : 14),
          // Tap the syllables: Giya says the word syllable by syllable (a … SO).
          Tooltip(
            message: 'Say it by syllable',
            child: GestureDetector(
              onTap: () => Services.audio.speakSyllables(w),
              child: SyllableChips(
                  syllables: w.syllables,
                  wordBreaks: w.wordBreaks,
                  fontSize: narrow || short ? 28 : 34),
            ),
          ),
          const SizedBox(height: 10),
          _SayItLine(word: w, fontSize: narrow || short ? 18 : 21),
          SizedBox(height: short ? 8 : 12),
          Text(w.english,
              textAlign: TextAlign.center,
              style: AppText.body(narrow || short ? 24 : 30,
                  color: AppColors.muted, weight: FontWeight.w800)),
          if (exampleFor(w) case final ex?) ...[
            SizedBox(height: short ? 10 : 16),
            ExampleBox(
              example: ex,
              small: narrow || short,
              onPractice: ex.phrase == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => SayItScreen(singleWord: ex.phrase))),
            ),
          ],
        ],
      ),
    );

    final buttonHeight = short ? 76.0 : 92.0;
    final controls = GapColumn(
      gap: gap,
      children: [
        Row(
          children: [
            Expanded(
              child: BigButton(
                label: 'Listen',
                icon: Icons.volume_up_rounded,
                color: AppColors.orange,
                edge: AppColors.orangeDark,
                textColor: Colors.white,
                height: buttonHeight,
                onPressed: () => _listenToWord(w),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: BigButton(
                label: 'Say it',
                icon: Icons.mic_rounded,
                color: AppColors.pink,
                edge: AppColors.pinkDark,
                textColor: Colors.white,
                height: buttonHeight,
                onPressed: () => _sayWord(w),
              ),
            ),
          ],
        ),
        // A real recording of the animal (dog barking, rooster crowing …), only for animal words that have one.
        FutureBuilder<String?>(
          key: ValueKey('animal-${w.id}'),
          future: Services.audio.animalSoundFor(w),
          builder: (context, snap) => snap.data == null
              ? const SizedBox.shrink()
              : BigButton(
                  label: 'Animal sound',
                  icon: Icons.pets_rounded,
                  color: AppColors.yellow,
                  edge: AppColors.yellowInk,
                  textColor: AppColors.onBright,
                  height: short ? 64 : 76,
                  onPressed: () => Services.audio.playAnimalSound(w),
                ),
        ),
        Text(
          completed
              ? 'Word completed ✓'
              : (last
                  ? 'Listen, then tap Say it and say the word. Done! unlocks when you say it right.'
                  : 'Listen, then tap Say it and say the word. Next word unlocks when you say it right.'),
          textAlign: TextAlign.center,
          style: completed
              ? AppText.body(17, color: AppColors.tealDark)
              : AppText.body(16, color: AppColors.muted),
        ),
        _PageDots(count: _words.length, index: _index),
        Row(
          children: [
            Expanded(
              child: BigButton(
                label: 'Back',
                icon: Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                edge: AppColors.line,
                textColor: AppColors.muted,
                height: short ? 72 : 84,
                onPressed: _index == 0 ? null : () => _go(-1),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: last
                  ? BigButton(
                      label: 'Done!',
                      icon: Icons.check_rounded,
                      color: AppColors.green,
                      edge: AppColors.greenDark,
                      textColor: Colors.white,
                      height: short ? 72 : 84,
                      onPressed:
                          completed ? () => Navigator.of(context).pop() : null,
                    )
                  : BigButton(
                      label: 'Next word',
                      icon: Icons.arrow_forward_rounded,
                      iconRight: true,
                      height: short ? 72 : 84,
                      onPressed: completed ? () => _go(1) : null,
                    ),
            ),
          ],
        ),
      ],
    );

    return IgiyaPage(
      fit: true,
      children: [
        TopBar(
          title: widget.topic.name,
          trailing: Pill.counter('${_index + 1} of ${_words.length}',
              color: AppColors.yellowInk),
        ),
        // Sideways: card on the left, buttons on the right. Upright: card above the buttons.
        SplitView(
          minWidth: land ? 600 : 860,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: card,
          end: controls,
        ),
      ],
    );
  }
}

/// "Say it: a·SO" — how to pronounce the word (the stressed syllable in capitals).
class _SayItLine extends StatelessWidget {
  const _SayItLine({required this.word, required this.fontSize});

  final Word word;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Say it: ${word.pronunciationHint}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: 'Say it: ',
                style: AppText.body(fontSize,
                    color: AppColors.muted, weight: FontWeight.w700)),
            TextSpan(
                text: word.pronunciationHint,
                style: AppText.body(fontSize,
                    color: AppColors.tealDark, weight: FontWeight.w900)),
          ]),
        ),
      ),
    );
  }
}

/// Small dots under the card: the current word is a wide yellow dot.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    if (count > 14) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: AppLook.duration(200),
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: i == index ? 34 : 12,
              height: 12,
              decoration: BoxDecoration(
                  color: i == index ? AppColors.yellowDark : AppColors.line,
                  borderRadius: BorderRadius.circular(6)),
            ),
        ],
      ),
    );
  }
}
