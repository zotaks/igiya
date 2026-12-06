import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/services.dart';

/// Offline-only Word Map practice: no speech recognition, server calls, or
/// online progression/heart/currency updates. Uses the already-loaded local
/// vocabulary selected by WordRepository.practiceOffline.
class OfflineWordMapScreen extends StatefulWidget {
  const OfflineWordMapScreen({super.key});

  @override
  State<OfflineWordMapScreen> createState() => _OfflineWordMapScreenState();
}

class _OfflineWordMapScreenState extends State<OfflineWordMapScreen> {
  final math.Random _rng = math.Random();
  int _level = 0;
  int _question = 0;
  int _correct = 0;
  String? _selected;
  bool _answered = false;
  List<Word> _questions = [];
  List<String> _options = [];
  late final List<List<Word>> _levels;

  @override
  void initState() {
    super.initState();
    final unique = <String, Word>{};
    for (final word in Services.words.words) {
      final name = word.pangasinan.trim();
      final meaning = word.english.trim();
      if (name.isEmpty || meaning.isEmpty) continue;
      unique.putIfAbsent('${name.toLowerCase()}|${meaning.toLowerCase()}', () => word);
    }
    final pool = unique.values.toList()..shuffle(_rng);
    _levels = [
      for (var i = 0; i < pool.length; i += 8)
        pool.sublist(i, math.min(i + 8, pool.length)),
    ];
    _prepare();
  }

  void _prepare() {
    if (_level >= _levels.length) return;
    _questions = List<Word>.from(_levels[_level]);
    _question = 0;
    _correct = 0;
    _makeOptions();
  }

  void _makeOptions() {
    _answered = false;
    _selected = null;
    if (_question >= _questions.length) return;
    final answer = _questions[_question].english.trim();
    final other = <String>{};
    for (final level in _levels) {
      for (final word in level) {
        final meaning = word.english.trim();
        if (meaning.isNotEmpty && meaning.toLowerCase() != answer.toLowerCase()) {
          other.add(meaning);
        }
      }
    }
    final distractors = other.toList()..shuffle(_rng);
    _options = [answer, ...distractors.take(3)]..shuffle(_rng);
  }

  void _pick(String choice) {
    if (_answered) return;
    setState(() {
      _selected = choice;
      _answered = true;
      if (choice == _questions[_question].english.trim()) _correct++;
    });
  }

  void _next() {
    setState(() {
      if (_question + 1 < _questions.length) {
        _question++;
        _makeOptions();
      } else if (_level + 1 < _levels.length) {
        _level++;
        _prepare();
      } else {
        _level = 0;
        _prepare();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = _levels.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Word Map')),
      body: total == 0
          ? const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No local vocabulary is available yet. Open iGiya online once to load the offline words.'),
            ))
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text('Level ${_level + 1} of $total', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: (_question + 1) / _questions.length),
                  const SizedBox(height: 16),
                  const Text('Match the Pangasinan word to its English meaning.'),
                  const SizedBox(height: 12),
                  Card(child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(children: [
                      Text(_questions[_question].pangasinan,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium),
                      const SizedBox(height: 12),
                      Text('Question ${_question + 1} / ${_questions.length}'),
                    ]),
                  )),
                  const SizedBox(height: 12),
                  for (final option in _options)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: OutlinedButton(
                        onPressed: _answered ? null : () => _pick(option),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          backgroundColor: _answered && option == _questions[_question].english.trim()
                              ? colors.primaryContainer : null,
                        ),
                        child: Text(option, textAlign: TextAlign.center),
                      ),
                    ),
                  if (_answered) ...[
                    const SizedBox(height: 12),
                    Text(_selected == _questions[_question].english.trim()
                        ? 'Correct!' : 'Try Again! Correct answer: ${_questions[_question].english}',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _next,
                      child: Text(_question + 1 == _questions.length
                          ? (_level + 1 == total ? 'Restart map' : 'Next level')
                          : 'Next word'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text('Practice only • $_correct correct this level • No internet needed',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
    );
  }
}
