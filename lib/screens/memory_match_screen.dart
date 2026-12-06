import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/activity_assignment_filter.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/celebration.dart';
import '../widgets/common.dart';
import '../widgets/word_widgets.dart';
import 'activities_screen.dart';
import '../widgets/owl_guide.dart';
import 'listen_find_screen.dart' show pictureKey;

/// Memory Match: cards lie face down; turn two at a time to find each picture and its Pangasinan word.
/// A found pair stays open and Giya says the word. 4 pairs (8 cards).
/// First every card shows face up for [peekSeconds] seconds, so the learner can remember where things are
/// instead of guessing; a wrong pair stays open a little longer too.
class MemoryMatchScreen extends StatefulWidget {
  const MemoryMatchScreen({super.key});

  @override
  State<MemoryMatchScreen> createState() => _MemoryMatchScreenState();
}

class _MemoryCard {
  _MemoryCard(this.word, this.isPicture);

  final Word word;
  final bool isPicture;
  bool open = false;
  bool found = false;
}

class _MemoryMatchScreenState extends State<MemoryMatchScreen> {
  static const pairs = 4;
  static const peekSeconds = 4;

  /// Seconds left to look at the open cards before they turn over (0: playing).
  int _peek = 0;
  Timer? _peekTimer;
  final repo = Services.words;
  List<_MemoryCard> _cards = [];
  final List<_MemoryCard> _turned = [];
  int _found = 0;
  int _misses = 0;
  int _total = 0;
  bool _busy = false;
  List<Word>? _teacherTargets;
  int _burst = 0;
  Timer? _flipBack;

  @override
  void initState() {
    super.initState();
    OwlGuide.buddy(); // Giya flies to her corner and cheers every answer
    _start();
    _fetchTeacherTargets();
  }

  @override
  void dispose() {
    _flipBack?.cancel();
    _peekTimer?.cancel();
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _fetchTeacherTargets() async {
    final selected = await assignedActivityPool('memory_match', repo.picturePool(100));
    if (!mounted || selected == null || _found != 0) return;
    setState(() { _teacherTargets = selected; _start(); });
  }

  void _start() {
    _flipBack?.cancel();
    // Words with different pictures (two cards must never look the same).
    final seen = <String>{};
    final words = <Word>[];
    for (final w in repo.shuffled(_teacherTargets ?? repo.picturePool(pairs * 3))) {
      if (seen.add(pictureKey(w)) && seen.length <= pairs) words.add(w);
    }
    _cards = repo.shuffled([for (final w in words) ...[_MemoryCard(w, true), _MemoryCard(w, false)]]);
    _total = words.length;
    _found = 0;
    _misses = 0;
    _turned.clear();
    // Look first: every card face up, then they turn over.
    for (final c in _cards) {
      c.open = true;
    }
    _busy = true;
    _peek = peekSeconds;
    _peekTimer?.cancel();
    _peekTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        _peek--;
        if (_peek <= 0) {
          t.cancel();
          for (final c in _cards) {
            c.open = false;
          }
          _busy = false;
        }
      });
    });
  }

  void _tap(_MemoryCard c) {
    if (_busy || c.open || c.found) return;
    Services.audio.click();
    setState(() {
      c.open = true;
      _turned.add(c);
    });
    if (c.isPicture) Services.audio.speak(c.word); // hear the word when its picture turns over
    if (_turned.length < 2) return;
    final a = _turned[0], b = _turned[1];
    if (a.word.id == b.word.id) {
      Services.api.saveResult(wordId: a.word.id, activity: Activity.memoryMatch, isCorrect: true, answerGiven: a.word.pangasinan);
      Services.audio.right();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) Services.audio.speak(a.word);
      });
      setState(() {
        a.found = b.found = true;
        _turned.clear();
        _found++;
        _burst++;
      });
    } else {
      Services.audio.wrong();
      _busy = true;
      _misses++;
      _flipBack = Timer(const Duration(milliseconds: 1800), () {
        if (!mounted) return;
        setState(() {
          a.open = b.open = false;
          _turned.clear();
          _busy = false;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_total < 2) {
      return const IgiyaPage(children: [
        TopBar(title: 'Memory Match'),
        GiyaGuide(message: 'There are not enough words with pictures yet. Ask your teacher to add some!'),
      ]);
    }
    if (_found >= _total) {
      // Stars: all pairs, minus one for every two wrong turns (never under one).
      final score = (_total - _misses ~/ 2).clamp(1, _total);
      return RoundsDoneView(title: 'Memory Match', score: score, total: _total, onPlayAgain: () => setState(_start));
    }
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: 'Memory Match', trailing: Pill.counter('$_found of $_total pairs', color: AppColors.purpleDark)),
        GiyaGuide(
          boldLead: _peek > 0 ? 'Look carefully!' : null,
          message: _peek > 0
              ? 'Remember where each picture and word is. The cards turn over in $_peek…'
              : 'Turn two cards. Find each picture and its word!',
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 640 ? 4 : 2;
                return GridView.count(
                  crossAxisCount: cols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  clipBehavior: Clip.none,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 16,
                  childAspectRatio: cols == 4 ? 0.9 : 1.25,
                  children: [for (final c in _cards) _cardView(c)],
                );
              },
            ),
            if (_burst > 0) Positioned.fill(child: CelebrationBurst(key: ValueKey(_burst))),
          ],
        ),
      ],
    );
  }

  Widget _cardView(_MemoryCard c) {
    final face = c.open || c.found;
    return AnimatedSwitcher(
      duration: AppLook.duration(220),
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
      child: face
          ? ChoiceTile(
              key: ValueKey('face${c.word.id}${c.isPicture}'),
              semanticLabel: c.isPicture ? 'Picture: ${c.word.english}' : 'Word: ${c.word.pangasinan}',
              height: double.infinity,
              state: c.found ? ChoiceState.right : ChoiceState.idle,
              onTap: null,
              child: c.isPicture
                  ? WordPicture(word: c.word, size: 120)
                  : Text(c.word.pangasinan, style: AppText.display(44, color: AppColors.ink)),
            )
          : GestureDetector(
              key: ValueKey('back${c.word.id}${c.isPicture}'),
              onTap: () => _tap(c),
              child: Semantics(
                button: true,
                label: 'Turn this card',
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.purple,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: AppColors.purpleDark, offset: const Offset(0, 7))],
                  ),
                  child: Center(child: Text('?', style: AppText.display(64, color: Colors.white))),
                ),
              ),
            ),
    );
  }
}
