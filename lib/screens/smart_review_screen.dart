import 'dart:math';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/responsive.dart';
import '../widgets/word_widgets.dart';
import 'activities_screen.dart';
import '../widgets/owl_guide.dart';
import '../widgets/owl_loader.dart';
import 'listen_find_screen.dart' show SpeakerButton;

/// Smart Review (AI-assisted practice).
/// The server looks at every answer this student gave (wrong answers, the last
/// answer, the Meta MMS pronunciation scores, and how long ago each word was
/// practised) and picks the words they need most. Each round: hear the word,
/// see its picture (or its meaning), and find the MISSING SYLLABLE of the word
/// ("a · __" → "so"). No other activity plays this way: Quizzes pick whole words,
/// Build the Word puts all the syllables in order. A one-syllable word is picked as a
/// whole word instead. A word missed again comes back at the end of the round.
class SmartReviewScreen extends StatefulWidget {
  const SmartReviewScreen({super.key});

  @override
  State<SmartReviewScreen> createState() => _SmartReviewScreenState();
}

class _Item {
  _Item(this.word, this.reason);

  final Word word;
  final String reason;
}

class _SmartReviewScreenState extends State<SmartReviewScreen> {
  final repo = Services.words;
  List<_Item>? _items;
  String? _error;
  int _round = 0;
  int _score = 0;
  int _total = 0;
  late List<Word> _choices;
  int? _picked;
  final _random = Random();

  /// The syllable left out ("a · __"), or null: pick the whole word (a one-syllable word).
  int? _gap;
  List<String> _sylChoices = const [];
  String? _pickedSyl;
  bool _solved = false;
  final Set<int> _requeued = {}; // a missed word comes back once, at the end

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _load();
  }

  @override
  void dispose() {
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _items = null;
      _error = null;
    });
    List<_Item> items;
    try {
      // Inside the try: opened from My Progress (no WordsLoader), a server error
      // here would otherwise leave the spinner forever.
      await repo.load();
      final review = await Services.api.reviewWords();
      items = [
        for (final r in review)
          if (repo.words.any((w) => w.id == r.wordId && repo.activityFor(w) != null)) _Item(repo.words.firstWhere((w) => w.id == r.wordId), r.reason),
      ];
    } on OfflineException {
      // Offline: practise a few words anyway.
      items = [for (final w in repo.sample(5, from: repo.pool(5, where: (w) => repo.activityFor(w) != null))) _Item(w, 'Practice')];
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    }
    if (items.isEmpty) items = [for (final w in repo.sample(5, from: repo.pool(5, where: (w) => repo.activityFor(w) != null))) _Item(w, 'Practice')];
    if (!mounted) return;
    setState(() {
      _items = items;
      _round = 0;
      _score = 0;
      _total = items.length;
      _requeued.clear();
      _newRound();
    });
  }

  void _newRound() {
    _picked = null;
    _solved = false;
    final items = _items!;
    if (_round >= items.length) return;
    final t = items[_round].word;
    _pickedSyl = null;
    final syl = t.syllables;
    if (syl.length >= 2) {
      final gap = _random.nextInt(syl.length);
      final right = syl[gap].toLowerCase();
      final others = <String>{
        for (final s in repo.shuffled(repo.uniqueWords.where((w) => repo.activityFor(w) != null).expand((w) => w.syllables)))
          if (s.toLowerCase() != right && !syl.map((x) => x.toLowerCase()).contains(s.toLowerCase())) s.toLowerCase(),
      };
      if (others.length >= 2) {
        _gap = gap;
        _sylChoices = repo.shuffled([right, ...others.take(2)]);
      } else {
        _gap = null;
      }
    } else {
      _gap = null;
    }
    _choices = repo.shuffled([t, ...repo.distractors(t, 2, from: repo.pool(3, where: (w) => repo.activityFor(w) != null))]);
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) Services.audio.speak(t);
    });
  }

  void _pick(Word w) {
    if (_solved) return;
    final item = _items![_round];
    final right = w.id == item.word.id;
    final firstTry = _picked == null;
    Services.api.saveResult(wordId: item.word.id, activity: Activity.review, isCorrect: right, answerGiven: w.pangasinan);
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _picked = w.id;
      if (right) {
        _solved = true;
        if (firstTry && item.reason != 'Again') _score++;
      } else if (firstTry && !_requeued.contains(item.word.id) && _items!.length < _total + 3) {
        // Missed: this word comes back once at the end (at most 3 repeats).
        _requeued.add(item.word.id);
        _items!.add(_Item(item.word, 'Again'));
      }
    });
  }

  /// The missing-syllable round: [s] goes into the gap.
  void _pickSyllable(String s) {
    if (_solved) return;
    final item = _items![_round];
    final t = item.word;
    final right = s == t.syllables[_gap!].toLowerCase();
    final firstTry = _pickedSyl == null;
    final said = [for (var i = 0; i < t.syllables.length; i++) i == _gap ? s : t.syllables[i]].join('-');
    Services.api.saveResult(wordId: t.id, activity: Activity.review, isCorrect: right, answerGiven: said);
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _pickedSyl = s;
      if (right) {
        _solved = true;
        if (firstTry && item.reason != 'Again') _score++;
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) Services.audio.speak(t); // the whole word again, now complete
        });
      } else if (firstTry && !_requeued.contains(t.id) && _items!.length < _total + 3) {
        _requeued.add(t.id);
        _items!.add(_Item(t, 'Again'));
      }
    });
  }

  void _next() => setState(() {
        _round++;
        _newRound();
      });

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (_error != null) {
      return IgiyaPage(children: [
        const TopBar(title: 'Smart Review'),
        IgiyaCard(child: Text(_error!, style: AppText.body(19, color: AppColors.redDark))),
        BigButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: _load),
      ]);
    }
    if (items == null) {
      return const IgiyaPage(children: [
        TopBar(title: 'Smart Review'),
        GiyaGuide(boldLead: 'Wait lang!', message: 'I’m picking the words you need to practise…'),
        Center(child: OwlLoader()),
      ]);
    }
    if (_round >= items.length) {
      return RoundsDoneView(title: 'Smart Review', score: _score, total: _total, onPlayAgain: _load);
    }
    final item = items[_round];
    final t = item.word;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final land = context.isLandscape;
    final short = context.isShort;
    final gap = narrow || short ? 16.0 : 24.0;
    // A word without a picture would show its own spelling (the answer): show its meaning instead.
    final look = t.hasPicture
        // FittedBox: on a phone the speaker column leaves less than 120 px here. Tap it to hear the word.
        ? FittedBox(child: WordPicture(word: t, size: short ? 110 : (narrow ? 120 : 170), speakOnTap: true, hideAnswer: true))
        : Text(t.english, textAlign: TextAlign.center, style: AppText.display(narrow || short ? 30 : 40, color: AppColors.tealDark));
    final prompt = GapColumn(
      gap: gap,
      children: [
        GiyaGuide(
          boldLead: _reasonLead(item.reason),
          message: _gap != null
              ? 'Listen! A piece of the word is missing. Which syllable goes in the gap?'
              : (t.hasPicture ? 'Listen, look at the picture, and tap the right word.' : 'Listen, read the meaning, and tap the right word.'),
        ),
        if (_gap != null) _gapWord(t, narrow || short),
        // A clue: the word's meaning used in a simple English sentence (never the Pangasinan answer).
        if (!_solved && englishClueFor(t) != null) ExampleBox(example: englishClueFor(t)!, small: true, title: 'Clue'),
        Row(
          children: [
            Expanded(
              child: IgiyaCard(
                padding: const EdgeInsets.all(18),
                child: Center(child: look),
              ),
            ),
            const SizedBox(width: 18),
            SpeakerButton.round(onPressed: () => Services.audio.speak(t)),
          ],
        ),
      ],
    );
    // Pangasinan words: a small "a·SO" line under each shows how to say it.
    final choices = _gap != null
        ? Row(
            children: [
              for (var i = 0; i < _sylChoices.length; i++) ...[
                if (i > 0) SizedBox(width: short ? 12 : 16),
                Expanded(
                  child: ChoiceTile(
                    semanticLabel: _sylChoices[i],
                    height: short ? 96 : (narrow ? 110 : 140),
                    state: _solved
                        ? (_sylChoices[i] == t.syllables[_gap!].toLowerCase() ? ChoiceState.right : ChoiceState.disabled)
                        : (_pickedSyl == _sylChoices[i] ? ChoiceState.wrong : ChoiceState.idle),
                    onTap: () => _pickSyllable(_sylChoices[i]),
                    child: FittedBox(child: Text(_sylChoices[i], style: AppText.display(narrow ? 40 : 52))),
                  ),
                ),
              ],
            ],
          )
        : GapColumn(
      gap: short ? 16 : gap,
      children: [
        for (final c in _choices)
          ChoiceTile(
            semanticLabel: c.pangasinan,
            hint: c.pronunciationHint,
            height: short ? 76 : (narrow ? 84 : 96),
            state: _solved
                ? (c.id == t.id ? ChoiceState.right : ChoiceState.disabled)
                : (_picked == c.id ? ChoiceState.wrong : ChoiceState.idle),
            onTap: () => _pick(c),
            child: Text(c.pangasinan, style: AppText.display(narrow ? 32 : 40)),
          ),
      ],
    );
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Smart Review', trailing: Pill.counter('${_round + 1} of ${items.length}', color: AppColors.purpleDark)),
        // Sideways: Giya, the picture and the speaker on the left, the words on the right.
        SplitView(
          minWidth: land ? 600 : 860,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: prompt,
          end: choices,
        ),
        if (_solved)
          FeedbackBar(good: true, message: 'Maong! ${t.pangasinan} means ${t.english}.', buttonLabel: 'Next', onPressed: _next)
        else if (_picked != null || _pickedSyl != null)
          FeedbackBar(good: false, message: 'Not yet. Listen again and try another word.', buttonLabel: 'Skip', onPressed: _next),
        // The word in a sentence, once it is found.
        if (_solved && exampleFor(t, self: true) != null)
          ExampleBox(example: exampleFor(t, self: true)!, small: narrow || short, title: 'In a sentence'),
      ],
    );
  }

  /// "a · __" : the word, syllable by syllable, with the missing one as a gap (filled in green when found).
  Widget _gapWord(Word t, bool small) {
    final size = small ? 34.0 : 44.0;
    return FittedBox(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < t.syllables.length; i++) ...[
            if (i > 0) Text(t.wordBreaks.contains(i) ? '   ' : ' · ', style: AppText.display(size, color: AppColors.muted)),
            if (i == _gap)
              Container(
                constraints: BoxConstraints(minWidth: size * 1.8),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: _solved ? AppColors.greenLight : AppColors.yellowLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _solved ? AppColors.green : AppColors.yellowDark, width: 3),
                ),
                child: Text(_solved ? t.syllables[i].toLowerCase() : '?',
                    textAlign: TextAlign.center, style: AppText.display(size, color: AppColors.ink)),
              )
            else
              Text(t.syllables[i].toLowerCase(), style: AppText.display(size)),
          ],
        ],
      ),
    );
  }

  String _reasonLead(String reason) => switch (reason) {
        'New word' => 'A new word!',
        'Again' => 'One more time!',
        'Practice' => 'Let’s practise!',
        _ => '$reason:',
      };
}
