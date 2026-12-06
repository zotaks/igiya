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
import 'listen_find_screen.dart' show SpeakerButton;

/// Build the Word: look at the picture (or listen, for a word with no picture yet)
/// and tap the syllables in order (5 rounds, fewer if there aren't enough words).
class BuildWordScreen extends StatefulWidget {
  const BuildWordScreen({super.key});

  @override
  State<BuildWordScreen> createState() => _BuildWordScreenState();
}

class _Tile {
  _Tile(this.key, this.text);
  final String key;
  final String text;
}

class _BuildWordScreenState extends State<BuildWordScreen> {
  static const rounds = 5;
  final repo = Services.words;
  late List<Word> _words;
  late List<Word> _targets;
  late List<_Tile> _tiles;
  final List<_Tile> _answer = [];
  int _round = 0;
  int _score = 0;
  int _tries = 0;
  List<Word>? _teacherTargets;
  bool? _right; // null = still building

  // Words of the open topics (locked levels), topped up with the next topics if needed.
  List<Word> get _pool => repo.pool(rounds, where: (w) => w.syllables.length >= 2 && w.syllables.length <= 3);

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _start();
    _fetchTeacherTargets();
  }

  Future<void> _fetchTeacherTargets() async {
    final selected = await assignedActivityPool('build_word', _pool);
    if (!mounted || selected == null || _round != 0 || _answer.isNotEmpty) return;
    setState(() { _teacherTargets = selected; _start(); });
  }

  void _start() {
    _words = _pool;
    _targets = repo.sample(rounds, from: _teacherTargets ?? _words);
    _round = 0;
    _score = 0;
    _newRound();
  }

  void _newRound() {
    _answer.clear();
    _right = null;
    _tries = 0;
    if (_round >= _targets.length) return;
    final t = _targets[_round];
    final allSyllables = _words.expand((w) => w.syllables).toSet().where((s) => !t.syllables.contains(s));
    final extra = repo.shuffled(allSyllables).take(2);
    _tiles = repo.shuffled([
      for (var i = 0; i < t.syllables.length; i++) _Tile('t$i', t.syllables[i]),
      for (final (i, s) in extra.indexed) _Tile('x$i', s),
    ]);
  }

  void _tap(_Tile tile) {
    final t = _targets[_round];
    setState(() => _answer.add(tile));
    if (_answer.length < t.syllables.length) return;
    final built = _answer.map((a) => a.text).join();
    final right = built == t.syllables.join();
    _tries++;
    Services.api.saveResult(wordId: t.id, activity: Activity.buildWord, isCorrect: right, answerGiven: _answer.map((a) => a.text).join('-'));
    right ? Services.audio.right() : Services.audio.wrong();
    setState(() {
      _right = right;
      if (right && _tries == 1) _score++;
    });
  }

  void _clear() => setState(() {
        _answer.clear();
        _right = null;
      });

  void _next() => setState(() {
        _round++;
        _newRound();
      });

  @override
  Widget build(BuildContext context) {
    if (_round >= _targets.length) {
      return RoundsDoneView(title: 'Build the Word', score: _score, total: _targets.length, onPlayAgain: () => setState(_start));
    }
    final t = _targets[_round];
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 520;
    final land = context.isLandscape;
    final short = context.isShort;
    final gap = narrow || short ? 16.0 : 24.0;
    // A phone or a short screen: smaller slots and tiles.
    final small = narrow || short;
    (Color, Color) colorsOf(_Tile tile) => syllableColors[_tiles.indexOf(tile) % syllableColors.length];

    final prompt = GapColumn(
      gap: gap,
      children: [
        GiyaGuide(
          message: t.hasPicture
              ? 'Look at the picture. Tap the syllables in the right order!'
              : 'Listen to the word. Tap the syllables in the right order!',
        ),
        IgiyaCard(
          padding: EdgeInsets.symmetric(horizontal: 28, vertical: small ? 20 : 28),
          child: Column(
            children: [
              // Tap the picture to hear the word. A word with no picture would show its
              // spelling (the answer), so it gets the speaker instead.
              if (t.hasPicture)
                WordPicture(word: t, size: (screen.height * (land ? 0.26 : 0.16)).clamp(90.0, narrow ? 150.0 : 190.0), speakOnTap: true)
              else
                SpeakerButton.round(onPressed: () => Services.audio.speak(t)),
              const SizedBox(height: 12),
              Text(t.english, style: AppText.body(small ? 22 : 26, color: AppColors.muted, weight: FontWeight.w800), textAlign: TextAlign.center),
            ],
          ),
        ),
      ],
    );

    final answerArea = GapColumn(
      gap: gap,
      children: [
        // Answer slots
        Wrap(
          alignment: WrapAlignment.center,
          spacing: small ? 12 : 24,
          runSpacing: 12,
          children: [
            for (var i = 0; i < t.syllables.length; i++)
              Builder(builder: (context) {
                final filled = i < _answer.length;
                final (Color fill, Color ink) = _right == null
                    ? (filled ? colorsOf(_answer[i]) : (AppColors.card, AppColors.line))
                    : (_right! ? (AppColors.greenLight, AppColors.green) : (AppColors.orangeLight, AppColors.orange));
                return Container(
                  constraints: BoxConstraints(minWidth: small ? 110 : (land ? 150 : 200)),
                  height: small ? 90 : (land ? 104 : 120),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: filled || _right != null ? ink : AppColors.lockedEdge, width: 4),
                  ),
                  child: Text(filled ? _answer[i].text : '?',
                      style: AppText.display(small ? 40 : 52, color: filled ? (_right == null ? ink : AppColors.ink) : AppColors.line)),
                );
              }),
          ],
        ),
        Text('Tap a syllable', textAlign: TextAlign.center, style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800)),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: small ? 12 : 22,
          runSpacing: 18,
          children: [
            for (final tile in _tiles)
              SizedBox(
                width: small ? 100 : (land ? 160 : 180),
                child: BigButton(
                  label: tile.text,
                  height: small ? 80 : (land ? 96 : 110),
                  fontSize: small ? 34 : (land ? 44 : 50),
                  color: colorsOf(tile).$1,
                  edge: colorsOf(tile).$2,
                  textColor: colorsOf(tile).$2,
                  onPressed: (_answer.contains(tile) || _right != null) ? null : () => _tap(tile),
                ),
              ),
          ],
        ),
      ],
    );

    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Build the Word', trailing: Pill.counter('${_round + 1} of ${_targets.length}', color: AppColors.yellowInk)),
        // Sideways: Giya and the picture on the left, the syllables on the right. Upright: stacked.
        SplitView(
          minWidth: land ? 600 : 860,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          start: prompt,
          end: answerArea,
        ),
        if (_right == true)
          FeedbackBar(good: true, message: 'Maong! ${t.syllables.join(' + ')} = ${t.pangasinan}', buttonLabel: 'Next', onPressed: _next)
        else if (_right == false)
          FeedbackBar(good: false, message: 'Almost! Say each part slowly and try again.', buttonLabel: 'Clear', onPressed: _clear)
        else if (_answer.isNotEmpty)
          BigButton(label: 'Clear', icon: Icons.replay_rounded, color: Colors.white, edge: AppColors.line, textColor: AppColors.muted, height: 80, onPressed: _clear),
      ],
    );
  }
}
