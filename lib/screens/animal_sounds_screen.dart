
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
import '../widgets/owl_loader.dart';

/// Animal Sounds: a REAL animal sound plays (a dog barking, a rooster crowing …; recordings, never an
/// AI voice); the child taps the animal, each shown with its Pangasinan name under it, and Giya says the name.
/// Only animals with a picture. Up to 5 rounds, 3 animals.
///
/// Fixes (23 Nov 2026):
/// - More animals: mosquito (ageyet), kitten (koting) and wasp (akot) join the game.
/// - Look/sound-alike animals (hen and rooster, crow and other birds, cat and kitten, mosquito and wasp) are never shown
///   together, so every round has exactly one animal that can make the sound.
/// - No more auto-skip: after the right answer Giya says the name, and the child taps Next when ready
///   (the old 2.6 s timer cut Giya off and could skip a round twice).
/// - Delayed sounds belong to their round: tapping Next quickly no longer plays the old animal's
///   name over the new sound.
/// - A wrong pick replays the sound so the child can listen again.
/// - If a teacher's lesson selection leaves fewer than 3 different animals, the full set is used.
class AnimalSoundsScreen extends StatefulWidget {
  const AnimalSoundsScreen({super.key});

  @override
  State<AnimalSoundsScreen> createState() => _AnimalSoundsScreenState();
}

class _AnimalSoundsScreenState extends State<AnimalSoundsScreen> {
  static const rounds = 5;
  final repo = Services.words;
  List<Word>? _animals;
  List<Word> _targets = [];
  List<Word> _choices = [];
  int _round = 0;
  int _score = 0;
  final Set<int> _wrong = {};
  bool _solved = false;
  bool _missedThisRound = false;
  int _roundToken = 0; // changes every round: delayed sounds of an old round are dropped
  Map<String, String> _soundOf = const {}; // word id → animal sound file

  /// Sounds that a child cannot tell apart (same kind of animal): never offered side by side.
  static const _soundFamily = <String, String>{
    'hen.mp3': 'chicken',
    'rooster.mp3': 'chicken',
    'crow.mp3': 'bird',
    'birds.mp3': 'bird',
    'cat.mp3': 'cat',
    'kitten.mp3': 'cat',
    'buzzing.mp3': 'insect',
    'mosquito.mp3': 'insect',
  };

  String _family(Word w) {
    final file = _soundOf['${w.id}'] ?? '';
    return _soundFamily[file] ?? file;
  }

  int _familyCount(List<Word> words) => words.map(_family).toSet().length;


  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _loadAnimals();
  }

  @override
  void dispose() {
    _roundToken++;
    Services.audio.stop();
    super.dispose();
  }

  /// Words that have a real animal recording (assets/audio/animals/animals.json), one per sound.
  Future<void> _loadAnimals() async {
    final found = <Word>[];
    final sounds = <String>{};
    final soundOf = <String, String>{};
    for (final w in repo.uniqueWords) {
      final file = await Services.audio.animalSoundFor(w);
      // A picture is needed: the child picks the animal by its picture (and its name under it).
      if (file != null && w.hasPicture && sounds.add(file)) {
        found.add(w);
        soundOf['${w.id}'] = file;
      }
    }
    _soundOf = soundOf;
    final chosen = await assignedActivityPool('animal_sounds', found);
    if (!mounted) return;
    setState(() {
      // A teacher selection with fewer than 3 different animals cannot make a round: use them all.
      _animals = (chosen != null && _familyCount(chosen) >= 3) ? chosen : found;
      _start();
    });
  }

  void _start() {
    final animals = _animals ?? const <Word>[];
    _targets = repo.sample(rounds, from: animals);
    _round = 0;
    _score = 0;
    _newRound();
  }

  void _newRound() {
    final token = ++_roundToken;
    _wrong.clear();
    _solved = false;
    _missedThisRound = false;
    if (_round >= _targets.length) return;
    final t = _targets[_round];
    // Two other animals, each of a different kind than the answer and than each other.
    final used = <String>{_family(t)};
    final others = <Word>[];
    for (final w in repo.shuffled(_animals ?? const <Word>[])) {
      if (others.length == 2) break;
      if (w.id != t.id && used.add(_family(w))) others.add(w);
    }
    _choices = repo.shuffled([t, ...others]);
    _later(token, 500, () {
      if (!_solved) Services.audio.playAnimalSound(t);
    });
  }

  /// Runs [action] after [ms] only if the same round is still on screen.
  void _later(int token, int ms, VoidCallback action) {
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted && token == _roundToken) action();
    });
  }

  void _pick(Word w) {
    final t = _targets[_round];
    final right = w.id == t.id;
    if (right) {
      // One saved answer per round: right only if it was the first try.
      Services.api.saveResult(wordId: t.id, activity: Activity.animalSounds, isCorrect: !_missedThisRound, answerGiven: w.pangasinan);
      Services.audio.right();
      setState(() {
        _solved = true;
        if (!_missedThisRound) _score++;
      });
      _later(_roundToken, 600, () => Services.audio.speak(t)); // Giya says its name in Pangasinan
    } else {
      Services.audio.wrong();
      setState(() {
        _wrong.add(w.id);
        _missedThisRound = true;
      });
      // Listen again: the same animal sound, after the "wrong" sound has finished.
      _later(_roundToken, 900, () {
        if (!_solved) Services.audio.playAnimalSound(t);
      });
    }
  }

  void _next() {
    if (!_solved) return; // Next only after the right animal was found
    Services.audio.stop();
    setState(() {
      _round++;
      _newRound();
    });
  }

  @override
  Widget build(BuildContext context) {
    final animals = _animals;
    if (animals == null) return const Scaffold(body: Center(child: OwlLoader()));
    if (_familyCount(animals) < 3) {
      return const IgiyaPage(children: [
        TopBar(title: 'Animal Sounds'),
        GiyaGuide(message: 'There are not enough animal sounds yet.'),
      ]);
    }
    if (_round >= _targets.length) {
      return RoundsDoneView(title: 'Animal Sounds', score: _score, total: _targets.length, onPlayAgain: () => setState(_start));
    }
    final t = _targets[_round];
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final land = context.isLandscape;
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Animal Sounds', trailing: Pill.counter('${_round + 1} of ${_targets.length}', color: AppColors.orangeDark)),
        SplitView(
          minWidth: land ? 600 : 860,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: GapColumn(
            children: [
              GiyaGuide(
                boldLead: _solved ? 'Maong!' : null,
                message: _solved ? 'It’s ${t.pangasinan} (${t.english})!' : 'Listen! Which animal makes this sound?',
              ),
              BigButton(
                label: 'Hear the sound',
                icon: Icons.pets_rounded,
                color: AppColors.yellow,
                edge: AppColors.yellowDark,
                onPressed: () => Services.audio.playAnimalSound(t),
              ),
            ],
          ),
          end: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                children: [
                  for (var i = 0; i < _choices.length; i++) ...[
                    if (i > 0) const SizedBox(width: 14),
                    Expanded(
                      child: ChoiceTile(
                        semanticLabel: '${_choices[i].pangasinan}, ${_choices[i].english}',
                        height: narrow ? 190 : 260,
                        state: _solved
                            ? (_choices[i].id == t.id ? ChoiceState.right : ChoiceState.disabled)
                            : (_wrong.contains(_choices[i].id) ? ChoiceState.wrong : ChoiceState.idle),
                        onTap: () => _pick(_choices[i]),
                        // The animal and its Pangasinan name under it.
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            WordPicture(word: _choices[i], size: narrow ? 104 : 150),
                            const SizedBox(height: 8),
                            FittedBox(child: Text(_choices[i].pangasinan, style: AppText.display(narrow ? 24 : 30))),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (_solved) Positioned.fill(child: CelebrationBurst(key: ValueKey(_round))),
            ],
          ),
        ),
        if (_solved)
          FeedbackBar(good: true, message: '${t.pangasinan} means ${t.english}. Tap Next for another animal.', buttonLabel: _round + 1 < _targets.length ? 'Next' : 'See score', onPressed: _next),
      ],
    );
  }
}
