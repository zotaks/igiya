import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../models/models.dart';
import '../../services/recorder_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

/// Syllable voice: a native speaker records each SYLLABLE of the word list once (about 460 for the
/// 1,095 words; the most used first), and Giya builds every word from those real syllables, in the
/// word list's order, with the stressed syllable longer and higher, at the class pace
/// (backend/ai_service/syllable_voice.py). The sounds are a real Pangasinan speaker's, so learners
/// hear them right; a word with any syllable not recorded yet keeps Giya AI's voice.
class AdminSyllablesScreen extends StatefulWidget {
  const AdminSyllablesScreen({super.key});

  @override
  State<AdminSyllablesScreen> createState() => _AdminSyllablesScreenState();
}

enum _Rec { idle, recording, checking }

class _AdminSyllablesScreenState extends State<AdminSyllablesScreen> {
  SyllableBank? _bank;
  Object? _error;
  String? _current;
  _Rec _rec = _Rec.idle;
  Uint8List? _take;
  bool _busy = false;
  bool _showAll = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    Services.recorder.cancel();
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final b = await Services.api.adminSyllables();
      if (!mounted) return;
      setState(() {
        _bank = b;
        _error = null;
        final still = b.syllables.any((s) => s.syllable == _current);
        if (!still) _current = _firstToRecord(b)?.syllable ?? (b.syllables.isEmpty ? null : b.syllables.first.syllable);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  /// The next syllable to record: first those of the words Giya AI says unclearly, then the most used.
  SyllableEntry? _firstToRecord(SyllableBank b) {
    final byName = {for (final s in b.syllables) s.syllable: s};
    for (final w in b.unclear) {
      for (final s in w.syllables) {
        final e = byName[s.syllable];
        if (e != null && !e.recorded) return e;
      }
    }
    for (final s in b.syllables) {
      if (!s.recorded) return s;
    }
    return null;
  }

  SyllableEntry? get _entry {
    final b = _bank;
    if (b == null) return null;
    for (final s in b.syllables) {
      if (s.syllable == _current) return s;
    }
    return null;
  }

  void _select(String syllable) {
    if (_rec != _Rec.idle) return;
    setState(() {
      _current = syllable;
      _take = null;
    });
  }

  // ---------------------------------------------------------------- recording

  Future<void> _start() async {
    if (_current == null || _rec != _Rec.idle) return;
    await Services.audio.stop();
    final ok = await Services.recorder.start(rate: RecorderService.recordingRate, limit: const Duration(seconds: 3), onAutoStop: _stop);
    if (!mounted) return;
    if (!ok) {
      showAdminMessage(context, 'The microphone is not allowed. Allow it for this app or browser, then try again.');
      return;
    }
    setState(() {
      _rec = _Rec.recording;
      _take = null;
    });
  }

  Future<void> _stop() async {
    if (_rec != _Rec.recording) return;
    setState(() => _rec = _Rec.checking);
    final wav = await Services.recorder.stop();
    if (!mounted) return;
    final take = wav == null ? null : tidyRecording(wav);
    setState(() {
      _rec = _Rec.idle;
      _take = take?.wav;
    });
    if (take == null) {
      showAdminMessage(context, 'Nothing was heard. Tap Record, say the syllable, then tap Stop.');
    } else {
      await Services.audio.playBytes(take.wav, volume: 1.0);
    }
  }

  Future<void> _save() async {
    final s = _current;
    final take = _take;
    if (s == null || take == null || _busy) return;
    setState(() => _busy = true);
    try {
      await Services.api.saveSyllable(s, take);
      Services.audio.clearVoiceCache();
      if (!mounted) return;
      setState(() => _take = null);
      await _load();
      // Straight on to the next syllable that is still missing.
      final next = _bank == null ? null : _firstToRecord(_bank!);
      if (next != null && mounted) setState(() => _current = next.syllable);
      if (mounted) showAdminMessage(context, 'Saved “$s”.${next != null ? ' Next: “${next.syllable}”.' : ' Every syllable is recorded!'}');
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(SyllableEntry s) async {
    final ok = await confirmAction(
      context,
      title: 'Delete “${s.syllable}”?',
      message: 'The ${s.words} words with this syllable go back to Giya AI’s voice until it is recorded again.',
      confirmLabel: 'Delete',
      emoji: '🗑️',
    );
    if (!ok) return;
    try {
      await Services.api.deleteSyllable(s.syllable);
      Services.audio.clearVoiceCache();
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  Future<void> _setInUse(bool on) async {
    setState(() => _busy = true);
    try {
      await Services.api.saveVoiceSettings(syllableVoice: on);
      Services.audio.clearVoiceCache();
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// One of the words with this syllable, as learners hear it now (syllable voice when it is ready).
  Future<void> _hearWord(String word, int id) async {
    final ok = await Services.audio.speakWithGiya(Word(id: id, topicId: 0, pangasinan: word, syllables: [word], english: ''));
    if (!ok && mounted) showAdminMessage(context, 'The voice of “$word” is not available. Is the AI service running?');
  }

  // ---------------------------------------------------------------- page

  @override
  Widget build(BuildContext context) {
    final b = _bank;
    if (b == null) {
      if (_error != null) return AdminErrorPage(title: 'Syllable voice', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Syllable voice');
    }
    final total = b.syllables.length;
    final s = _entry;
    return IgiyaPage(
      children: [
        TopBar(title: 'Syllable voice', trailing: Pill.counter('${b.recorded} of $total', color: AppColors.tealDark)),
        AdminCard(
          emoji: '🗣️',
          color: AppColors.tealLight,
          title: 'The most accurate voice',
          children: [
            Text(
              'A Pangasinan speaker records each syllable once. Giya then says every word with those real syllables, '
              'in the right order, with the stressed syllable longer and a little higher, at the class pace. '
              'Record the syllables at the top first: they are in the most words.',
              style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: b.wordsTotal == 0 ? 0 : b.wordsReady / b.wordsTotal,
                minHeight: 14,
                backgroundColor: AppColors.soft,
                color: AppColors.green,
              ),
            ),
            const SizedBox(height: 6),
            Text('${b.wordsReady} of ${b.wordsTotal} words can use the syllable voice  ·  ${b.recorded} of $total syllables recorded',
                style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: b.inUse,
              onChanged: _busy ? null : _setInUse,
              title: Text('Use the syllable voice', style: AppText.body(16, weight: FontWeight.w800)),
              subtitle: Text('For words whose syllables are all recorded. A recording of the whole word still comes first.',
                  style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600)),
            ),
          ],
        ),
        if (b.unclear.isNotEmpty) _unclearCard(b),
        if (s != null) _recordCard(s),
        _listCard(b),
      ],
    );
  }

  Widget _recordCard(SyllableEntry s) {
    final recording = _rec == _Rec.recording;
    return AdminCard(
      emoji: '🎙️',
      color: AppColors.pinkLight,
      title: 'Record',
      children: [
        Center(child: Text(s.syllable, style: AppText.display(72, color: AppColors.pinkDark))),
        Center(
          child: Text('In ${s.words} ${s.words == 1 ? 'word' : 'words'}: ${s.examples.join(', ')}',
              style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700), textAlign: TextAlign.center),
        ),
        const SizedBox(height: 8),
        Text(
          'Say “${s.syllable}” clearly and evenly, the way it sounds inside a word (not stretched, not as a question). '
          'Same distance from the tablet and the same voice for every syllable.',
          style: AppText.body(15, color: AppColors.ink, weight: FontWeight.w600),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            SmallButton(
              label: recording ? 'Stop' : 'Record',
              icon: recording ? Icons.stop_rounded : Icons.fiber_manual_record_rounded,
              color: AppColors.redDark,
              onPressed: switch (_rec) {
                _Rec.idle => _start,
                _Rec.recording => _stop,
                _Rec.checking => null,
              },
            ),
            if (_take != null) ...[
              SmallButton(label: 'Play take', icon: Icons.play_arrow_rounded, onPressed: () => Services.audio.playBytes(_take!, volume: 1.0)),
              SmallButton(label: _busy ? 'Saving…' : 'Save', icon: Icons.save_rounded, color: AppColors.greenDark, onPressed: _busy ? null : _save),
            ],
            if (s.recorded) ...[
              SmallButton(label: 'Play saved', icon: Icons.volume_up_rounded, onPressed: () async {
                final played = await Services.audio.playServerAudio(s.file);
                if (mounted && !played) {
                  showAdminMessage(context, 'Could not play “${s.syllable}”. Check the WAV file in the server’s audio/syllables folder.');
                }
              }),
              SmallButton(label: 'Delete', icon: Icons.delete_outline_rounded, color: AppColors.redDark, onPressed: () => _delete(s)),
            ],
            SmallButton(
              label: 'Next to record',
              icon: Icons.skip_next_rounded,
              onPressed: _rec != _Rec.idle
                  ? null
                  : () {
                      final next = _bank == null ? null : _firstToRecord(_bank!);
                      if (next == null) {
                        showAdminMessage(context, 'Every syllable is recorded!');
                      } else {
                        _select(next.syllable);
                      }
                    },
            ),
          ],
        ),
        if (recording) ...[
          const SizedBox(height: 8),
          Center(child: Text('Recording… say “${s.syllable}” now.', style: AppText.body(16, color: AppColors.redDark, weight: FontWeight.w800))),
        ],
        if (s.examples.isNotEmpty) ...[
          Divider(height: 28, color: AppColors.line, thickness: 2),
          Text('Hear words with it (as learners hear them now):', style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < s.examples.length && i < s.exampleIds.length; i++)
                SmallButton(label: s.examples[i], icon: Icons.volume_up_rounded, color: AppColors.blueInk, onPressed: () => _hearWord(s.examples[i], s.exampleIds[i])),
            ],
          ),
        ],
      ],
    );
  }

  /// Words Giya AI's voice may get wrong (the speech recognizer didn't hear them well): fix these first.
  Widget _unclearCard(SyllableBank b) => AdminCard(
        emoji: '⚠️',
        color: AppColors.orangeLight,
        title: 'Fix these words first',
        children: [
          Text(
            'Giya listened to her own AI voice and did not hear these words well, so learners may not either. '
            'Record their syllables (Next to record starts with them), or record the whole word in Voice check.',
            style: AppText.body(15, color: AppColors.ink, weight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          for (final w in b.unclear.take(12))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  SmallButton(label: w.word, icon: Icons.volume_up_rounded, color: AppColors.blueInk, onPressed: () => _hearWord(w.word, w.wordId)),
                  Text('${w.score}%${w.heard.isNotEmpty && w.heard != w.word ? ' · heard “${w.heard}”' : ''}',
                      style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w700)),
                  for (final s in w.syllables)
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _select(s.syllable),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: s.recorded ? AppColors.greenLight : AppColors.soft, borderRadius: BorderRadius.circular(999)),
                        child: Text('${s.recorded ? '✓ ' : ''}${s.syllable}',
                            style: AppText.body(14, color: s.recorded ? AppColors.greenDark : AppColors.ink, weight: FontWeight.w800)),
                      ),
                    ),
                ],
              ),
            ),
          if (b.unclear.length > 12)
            Text('… and ${b.unclear.length - 12} more.', style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w700)),
        ],
      );

  Widget _listCard(SyllableBank b) {
    String searchKey(String value) => value.trim().toLowerCase().replaceAll('ë', 'e').replaceAll('ñ', 'n');
    final query = searchKey(_search.text);
    final matches = b.syllables.where((s) => searchKey(s.syllable).contains(query)).toList()
      ..sort((a, b) {
        final order = searchKey(a.syllable).compareTo(searchKey(b.syllable));
        return order != 0 ? order : a.syllable.compareTo(b.syllable);
      });
    final shown = _showAll ? matches : matches.take(120);
    return AdminCard(
      emoji: '🔤',
      color: AppColors.yellow,
      title: 'All syllables',
      children: [
        Text('A–Z. Green means recorded. Tap a syllable to select it.', style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
        const SizedBox(height: 10),
        AdminField(
          controller: _search,
          label: 'Search syllables',
          capitalize: false,
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() => _showAll = false),
          suffix: query.isEmpty ? null : IconButton(
            tooltip: 'Clear search',
            icon: const Icon(Icons.clear_rounded),
            onPressed: () => setState(() {
              _search.clear();
              _showAll = false;
            }),
          ),
        ),
        const SizedBox(height: 10),
        if (matches.isEmpty) const Text('No matching syllables.'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in shown)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _select(s.syllable),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: s.recorded ? AppColors.greenLight : AppColors.soft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: s.syllable == _current ? AppColors.pinkDark : Colors.transparent, width: 2),
                  ),
                  child: Text('${s.recorded ? '✓ ' : ''}${s.syllable}  ${s.words}',
                      style: AppText.body(15, color: s.recorded ? AppColors.greenDark : AppColors.ink, weight: FontWeight.w800)),
                ),
              ),
          ],
        ),
        if (!_showAll && matches.length > 120) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: SmallButton(label: 'Show all ${matches.length}', icon: Icons.expand_more_rounded, onPressed: () => setState(() => _showAll = true)),
          ),
        ],
      ],
    );
  }
}
