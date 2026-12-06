import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/word_bank_models.dart';
import '../../services/recorder_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/library_widgets.dart';
import 'admin_common.dart';

/// Teacher Dashboard → Word bank: real Pangasinan words that are NOT in the lessons yet. Learners never get them
/// until a teacher adds them. For each word the teacher can:
///   • record it (or a native speaker records it through the Recording Studio link): "needs native voice" → "recorded"
///   • change its class (category): when added, it goes into a lesson of that class
///   • add it to the lessons (one word, or every recorded word at once)
///   • pull it from the list (and put it back later)
/// Import adds more words to the bank (e.g. from a native speaker's list or Benton's Pangasinan Dictionary).
class AdminWordBankScreen extends StatefulWidget {
  const AdminWordBankScreen({super.key});

  @override
  State<AdminWordBankScreen> createState() => _AdminWordBankScreenState();
}

enum _Filter { waiting, recorded, adopted, removed, all }

class _AdminWordBankScreenState extends State<AdminWordBankScreen> {
  WordBankData? _data;
  Object? _error;
  _Filter _filter = _Filter.waiting;
  String? _category;
  String _search = '';
  int _shown = 40;
  bool _busy = false;

  // Recording one word at a time.
  int? _recordingId;
  int? _takeFor;
  ({Uint8List wav, int ms})? _take;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    Services.recorder.cancel();
    Services.audio.stop();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await Services.api.adminWordBank();
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<BankWord> get _visible {
    final d = _data;
    if (d == null) return const [];
    final q = _search.trim().toLowerCase();
    return d.words.where((w) {
      final statusOk = switch (_filter) {
        _Filter.waiting => w.status == BankStatus.waiting,
        _Filter.recorded => w.status == BankStatus.recorded,
        _Filter.adopted => w.status == BankStatus.adopted,
        _Filter.removed => w.status == BankStatus.removed,
        _Filter.all => true,
      };
      return statusOk &&
          (_category == null || w.category == _category) &&
          (q.isEmpty ||
              w.pangasinan.toLowerCase().contains(q) ||
              w.english.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final message = await action();
      await _load();
      if (mounted && message != null) showAdminMessage(context, message);
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------- recording

  Future<void> _recStart(BankWord w) async {
    if (_recordingId != null) return;
    await Services.audio.stop();
    final ok = await Services.recorder.start(
      rate: RecorderService.recordingRate,
      limit: const Duration(seconds: 5),
      onAutoStop: _recStop,
    );
    if (!mounted) return;
    if (!ok) {
      showAdminMessage(context,
          'The microphone is not allowed. Allow it for this app or browser, then try again.');
      return;
    }
    setState(() {
      _recordingId = w.id;
      _take = null;
      _takeFor = null;
    });
  }

  Future<void> _recStop() async {
    final id = _recordingId;
    if (id == null) return;
    final wav = await Services.recorder.stop();
    if (!mounted) return;
    final take = wav == null ? null : tidyRecording(wav);
    setState(() {
      _recordingId = null;
      _take = take;
      _takeFor = take == null ? null : id;
    });
    if (take == null) {
      showAdminMessage(context,
          'No word was heard. Tap Record, wait a moment, say the word, then tap Stop.');
    } else {
      await Services.audio.playBytes(take.wav, volume: 1.0); // hear it at once
    }
  }

  Future<void> _recSave(BankWord w) async {
    final take = _take;
    if (take == null || _takeFor != w.id) return;
    await _run(() async {
      await Services.api.saveBankRecording(w.id, take.wav, take.ms);
      _take = null;
      _takeFor = null;
      return 'Saved the native recording of ${w.pangasinan}. It is ready to add to the lessons.';
    });
  }

  Future<void> _recDelete(BankWord w) async {
    final ok = await confirmAction(context,
        title: 'Delete the recording of ${w.pangasinan}?',
        message: 'The word goes back to "needs native voice recording".',
        confirmLabel: 'Delete',
        emoji: '🗑️');
    if (ok) {
      await _run(() async {
        await Services.api.deleteBankRecording(w.id);
        return null;
      });
    }
  }

  // ---------------------------------------------------------------- decisions

  Future<void> _adopt(BankWord w) async {
    if (!w.hasRecording) {
      final ok = await confirmAction(context,
          title: 'Add ${w.pangasinan} without a native recording?',
          message:
              'Learners will hear Giya’s AI voice for it until a native speaker records it (Voice check). '
              'It goes into a lesson of "${w.category}".',
          confirmLabel: 'Add anyway',
          danger: false,
          emoji: '🤖');
      if (!ok) return;
    }
    await _run(() async {
      final r = await Services.api
          .adoptBankWords(ids: [w.id], allowUnrecorded: !w.hasRecording);
      return r.adopted == 1
          ? '${w.pangasinan} is now in the "${w.category}" lessons${r.newLessons > 0 ? ' (a new lesson was made)' : ''}.'
          : '${w.pangasinan} was not added (it may already be in the lessons).';
    });
  }

  Future<void> _adoptAllRecorded() async {
    final n = _data?.counts.bankRecorded ?? 0;
    if (n == 0) return;
    final ok = await confirmAction(context,
        title:
            'Add all $n recorded ${n == 1 ? 'word' : 'words'} to the lessons?',
        message:
            'Each goes into a lesson of its class, with its native recording. New lessons are added after the last ones, '
            'so the Word Map levels and stars learners already have stay the same.',
        confirmLabel: 'Add $n',
        danger: false,
        emoji: '📚');
    if (ok) {
      await _run(() async {
        final r = await Services.api.adoptBankWords(allRecorded: true);
        return 'Added ${r.adopted} ${r.adopted == 1 ? 'word' : 'words'} to the lessons'
            '${r.newLessons > 0 ? ' (${r.newLessons} new ${r.newLessons == 1 ? 'lesson' : 'lessons'})' : ''}.';
      });
    }
  }

  Future<void> _remove(BankWord w, bool remove) => _run(() async {
        remove
            ? await Services.api.removeBankWords([w.id])
            : await Services.api.restoreBankWords([w.id]);
        return remove
            ? '${w.pangasinan} was pulled from the list (see "Removed" to put it back).'
            : '${w.pangasinan} is back in the list.';
      });

  Future<void> _setCategory(BankWord w, String category) => _run(() async {
        await Services.api.setBankCategory(w.id, category);
        return null;
      });

  Future<void> _import() async {
    final text = await showDialog<String>(
        context: context, builder: (_) => const _ImportDialog());
    if (text == null || text.trim().isEmpty) return;
    final rows = <Map<String, dynamic>>[];
    for (final line in text.split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) continue;
      final parts = (line.contains('\t') ? line.split('\t') : line.split(','))
          .map((p) => p.trim())
          .toList();
      rows.add({
        'pangasinan': parts.isNotEmpty ? parts[0] : '',
        'english': parts.length > 1 ? parts[1] : '',
        if (parts.length > 2 && parts[2].isNotEmpty) 'category': parts[2],
      });
    }
    await _run(() async {
      final r = await Services.api.importBankWords(rows);
      final errors = r.errors.isEmpty ? '' : '\n${r.errors.take(5).join('\n')}';
      return 'Added ${r.added} to the word bank, ${r.skipped} already there.$errors';
    });
  }

  // ---------------------------------------------------------------- page

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null && _error != null)
      return AdminErrorPage(title: 'Word bank', error: _error!, onRetry: _load);
    if (d == null) return const AdminLoading(title: 'Word bank');
    final visible = _visible;
    final c = d.counts;
    final categories =
        {...d.categories, ...d.words.map((w) => w.category)}.toList()..sort();
    return IgiyaPage(
      children: [
        const TopBar(title: 'Word bank'),
        AdminCard(
          emoji: '📚',
          color: AppColors.purpleLight,
          title: 'Words not in the lessons yet',
          children: [
            Text(
              'Learners do not get these words until you add them. Record each one (or send the Recording Studio link to a '
              'native speaker), then add it to the lessons: it goes into a lesson of its class.',
              style: AppText.body(17,
                  color: AppColors.muted, weight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            LibraryPills(
                key: ValueKey(
                    '${c.inLessons}-${c.bankWaiting}-${c.bankRecorded}'),
                counts: c),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              SmallButton(
                  label: 'Add all recorded to lessons (${c.bankRecorded})',
                  icon: Icons.library_add_rounded,
                  onPressed:
                      c.bankRecorded > 0 && !_busy ? _adoptAllRecorded : null),
              SmallButton(
                  label: 'Import words',
                  icon: Icons.upload_file_rounded,
                  onPressed: _busy ? null : _import),
              SmallButton(
                  label: 'Recording Studio link',
                  icon: Icons.mic_external_on_rounded,
                  color: AppColors.orangeDark,
                  onPressed: () => openRecordingStudio(context)),
            ]),
          ],
        ),
        IgiyaCard(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (f, label) in [
                (_Filter.waiting, 'Needs native voice (${c.bankWaiting})'),
                (_Filter.recorded, 'Recorded (${c.bankRecorded})'),
                (_Filter.adopted, 'Added to lessons (${c.bankAdopted})'),
                (_Filter.removed, 'Removed (${c.bankRemoved})'),
                (_Filter.all, 'All'),
              ])
                ChoiceChip(
                    label: Text(label),
                    selected: _filter == f,
                    onSelected: (_) => setState(() {
                          _filter = f;
                          _shown = 40;
                        })),
            ]),
            const SizedBox(height: 12),
            Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search_rounded),
                          hintText: 'Search a word or meaning'),
                      onChanged: (v) => setState(() {
                        _search = v;
                        _shown = 40;
                      }),
                    ),
                  ),
                  DropdownButton<String?>(
                    value: _category,
                    hint: const Text('Every class'),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('Every class')),
                      for (final cat in categories)
                        DropdownMenuItem<String?>(value: cat, child: Text(cat)),
                    ],
                    onChanged: (v) => setState(() {
                      _category = v;
                      _shown = 40;
                    }),
                  ),
                ]),
          ]),
        ),
        if (visible.isEmpty)
          IgiyaCard(
              child: Text('No words here.',
                  style: AppText.body(18, color: AppColors.muted)))
        else ...[
          for (final w in visible.take(_shown)) _wordCard(w, categories),
          if (visible.length > _shown)
            SmallButton(
                label: 'Show more (${visible.length - _shown} left)',
                icon: Icons.expand_more_rounded,
                onPressed: () => setState(() => _shown += 40)),
        ],
      ],
    );
  }

  Widget _wordCard(BankWord w, List<String> categories) {
    final recording = _recordingId == w.id;
    final hasTake = _takeFor == w.id && _take != null;
    final editable =
        w.status == BankStatus.waiting || w.status == BankStatus.recorded;
    final (statusText, statusBg, statusFg) = switch (w.status) {
      BankStatus.waiting => (
          'Needs native voice recording',
          AppColors.orangeLight,
          AppColors.orangeDark
        ),
      BankStatus.recorded => (
          'Recorded: ready to add',
          AppColors.tealLight,
          AppColors.tealDark
        ),
      BankStatus.adopted => (
          'In the lessons',
          AppColors.greenLight,
          AppColors.greenDark
        ),
      BankStatus.removed => (
          'Removed from the list',
          AppColors.soft,
          AppColors.muted
        ),
    };
    return IgiyaCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.pangasinan, style: AppText.display(28)),
              Text(w.syllables.replaceAll('-', ' · '),
                  style: AppText.body(16,
                      color: AppColors.tealDark, weight: FontWeight.w800)),
              Text(w.english, style: AppText.body(18, weight: FontWeight.w700)),
              if ((w.source ?? '').isNotEmpty)
                Text('Source: ${w.source}',
                    style: AppText.body(14, color: AppColors.muted)),
            ]),
          ),
          Pill(statusText, background: statusBg, color: statusFg, fontSize: 14),
        ]),
        const SizedBox(height: 10),
        Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Class:', style: AppText.body(16, weight: FontWeight.w800)),
              DropdownButton<String>(
                value: categories.contains(w.category) ? w.category : null,
                items: [
                  for (final cat in categories)
                    DropdownMenuItem(value: cat, child: Text(cat))
                ],
                onChanged: editable && !_busy
                    ? (String? v) {
                        if (v != null && v != w.category) _setCategory(w, v);
                      }
                    : null,
              ),
            ]),
        const SizedBox(height: 6),
        Wrap(spacing: 10, runSpacing: 10, children: [
          if (editable) ...[
            SmallButton(
              label: recording
                  ? 'Stop'
                  : (w.hasRecording ? 'Record again' : 'Record'),
              icon: recording ? Icons.stop_rounded : Icons.mic_rounded,
              color: AppColors.pinkDark,
              onPressed: _busy || (_recordingId != null && !recording)
                  ? null
                  : (recording ? _recStop : () => _recStart(w)),
            ),
            if (hasTake) ...[
              SmallButton(
                  label: 'Hear take',
                  icon: Icons.play_arrow_rounded,
                  onPressed: () =>
                      Services.audio.playBytes(_take!.wav, volume: 1.0)),
              SmallButton(
                  label: 'Save recording',
                  icon: Icons.save_rounded,
                  color: AppColors.greenDark,
                  onPressed: _busy ? null : () => _recSave(w)),
            ],
          ],
          if (w.hasRecording)
            SmallButton(
                label: 'Play',
                icon: Icons.volume_up_rounded,
                onPressed: () => Services.audio.playServerAudio(w.audioFile!)),
          if (editable && w.hasRecording)
            SmallButton(
                label: 'Delete recording',
                icon: Icons.delete_outline_rounded,
                color: AppColors.redDark,
                onPressed: _busy ? null : () => _recDelete(w)),
          if (editable)
            SmallButton(
                label: 'Add to lessons',
                icon: Icons.library_add_check_rounded,
                color: AppColors.greenDark,
                onPressed: _busy ? null : () => _adopt(w)),
          if (editable)
            SmallButton(
                label: 'Remove from list',
                icon: Icons.remove_circle_outline_rounded,
                color: AppColors.redDark,
                onPressed: _busy ? null : () => _remove(w, true)),
          if (w.status == BankStatus.removed)
            SmallButton(
                label: 'Put back',
                icon: Icons.undo_rounded,
                onPressed: _busy ? null : () => _remove(w, false)),
        ]),
      ]),
    );
  }
}

/// Paste many lines (from Excel / Google Sheets, or typed with commas).
class _ImportDialog extends StatefulWidget {
  const _ImportDialog();

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdminDialog(
        emoji: '📥',
        color: AppColors.cream,
        title: 'Add words to the word bank',
        actions: [
          cancelButton(context),
          BigButton(
            label: 'Add to word bank',
            onPressed: () => Navigator.pop(context, _ctrl.text),
            height: 58,
            fontSize: 20,
            color: AppColors.teal,
            edge: AppColors.tealDark,
            textColor: Colors.white,
          ),
        ],
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                  'One word per line: Pangasinan, English meaning, class (optional). Paste rows from Excel or Google Sheets, '
                  'or type with commas. Words already in the lessons or the bank are skipped. Use only words from a source you '
                  'can cite or a native speaker checked.',
                  style: AppText.body(16,
                      color: AppColors.muted, weight: FontWeight.w600)),
              const SizedBox(height: 12),
              TextField(
                controller: _ctrl,
                autofocus: true,
                minLines: 6,
                maxLines: 12,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'pangasinan, english meaning, Animals'),
              ),
            ]),
      );
}
