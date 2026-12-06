import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/admin_models.dart';
import '../../models/models.dart' show Word;
import '../../services/api_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/responsive.dart';
import '../../widgets/word_widgets.dart';
import 'admin_common.dart';
import 'admin_lesson_words_screen.dart';

/// Word manager for the whole word list (1,000+ words in lessons such as "Animals 2"):
/// search, filter by category and lesson, add, edit, delete, import many words at once,
/// download the list for Excel, and fix how Giya's voice says a word ("Say it like" + stress).
/// Words from the open dictionaries are marked "Check" for a Pangasinan speaker.
/// Changes reach the students' app the next time it loads the words.
class AdminWordsScreen extends StatefulWidget {
  const AdminWordsScreen({super.key});

  @override
  State<AdminWordsScreen> createState() => _AdminWordsScreenState();
}

class _AdminWordsScreenState extends State<AdminWordsScreen> {
  /// Word cards shown at a time (never all 1,000+ at once).
  static const _pageSize = 50;

  WordList? _data;
  Object? _error;
  String? _category; // null = every category
  int? _topicId; // null = every lesson of the category
  bool _reviewOnly = false;
  bool _missingPictureOnly = false;
  String _search = '';
  int _page = 0;
  final _filtersKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Services.api.adminWords();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        // A lesson or category that is gone (e.g. its last word was deleted) is no longer a filter.
        if (_topicId != null && !d.topics.any((t) => t.id == _topicId)) _topicId = null;
        if (_category != null && !d.topics.any((t) => t.category == _category)) _category = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  /// Changes a filter and goes back to the first page.
  void _filter(VoidCallback change) => setState(() {
        change();
        _page = 0;
      });

  void _goToPage(int page) {
    setState(() => _page = page);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _filtersKey.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, duration: AppLook.duration(300));
    });
  }

  Future<void> _edit([AdminWord? word]) async {
    final data = _data;
    if (data == null || data.topics.isEmpty) return;
    final inCategory = data.topics.where((t) => t.category == _category);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _WordDialog(
        topics: data.topics,
        word: word,
        defaultTopicId: _topicId ?? (inCategory.isNotEmpty ? inCategory.first.id : data.topics.first.id),
      ),
    );
    if (saved == true) {
      if (mounted) showAdminMessage(context, word == null ? 'Word added.' : 'Word saved.');
      await _load();
    }
  }

  Future<void> _delete(AdminWord w) async {
    final ok = await confirmAction(
      context,
      title: 'Delete “${w.pangasinan}”?',
      message: w.timesAnswered == 0
          ? 'The word is removed from the app.'
          : 'The word is removed from the app, and ${w.timesAnswered} saved answers for it are deleted too, '
              'so some students’ scores will go down. This can’t be undone.',
      confirmLabel: 'Delete',
      emoji: '🗑️',
    );
    if (!ok) return;
    try {
      await Services.api.deleteWord(w.id);
      if (mounted) showAdminMessage(context, '“${w.pangasinan}” was deleted.');
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  Future<void> _import() async {
    final added = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => const _ImportDialog());
    if (added == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      if (_error != null) return AdminErrorPage(title: 'Words', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Words');
    }
    final seen = <String>{};
    final categories = [for (final t in data.topics) if (seen.add(t.category)) t.category];
    final lessons = data.topics.where((t) => t.category == _category).toList();
    final toCheck = data.words.where((w) => w.needsReview).length;
    final withoutPicture = data.words.where((w) => !_previewWord(w).hasPicture).length;

    final q = _search.trim().toLowerCase();
    final words = data.words.where((w) {
      if (_category != null && w.category != _category) return false;
      if (_topicId != null && w.topicId != _topicId) return false;
      if (_reviewOnly && !w.needsReview) return false;
      if (_missingPictureOnly && _previewWord(w).hasPicture) return false;
      if (q.isNotEmpty &&
          !w.pangasinan.toLowerCase().contains(q) &&
          !w.english.toLowerCase().contains(q) &&
          !(w.sayAs?.toLowerCase().contains(q) ?? false)) {
        return false;
      }
      return true;
    }).toList();
    final pages = (words.length + _pageSize - 1) ~/ _pageSize;
    final page = pages == 0 ? 0 : _page.clamp(0, pages - 1);
    final shown = words.skip(page * _pageSize).take(_pageSize).toList();
    final small = context.isNarrow || context.isShort;

    return IgiyaPage(
      children: [
        const TopBar(
          title: 'Words',
          trailing: Pill.counter('5,099 words available', icon: Icons.menu_book_rounded, iconColor: AppColors.blue),
        ),
        AdaptiveGrid(
          minItemWidth: 230,
          maxColumns: 3,
          spacing: 16,
          runSpacing: 18,
          children: [
            BigButton(
              label: 'Add a word',
              icon: Icons.add_rounded,
              onPressed: () => _edit(),
              color: AppColors.teal,
              edge: AppColors.tealDark,
              textColor: Colors.white,
              height: 64,
              fontSize: 20,
            ),
            BigButton(
              label: 'Lesson words',
              icon: Icons.checklist_rounded,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => AdminLessonWordsScreen(topics: data.topics),
              )),
              height: 64,
              fontSize: 20,
            ),
            BigButton(label: 'Import words', icon: Icons.playlist_add_rounded, onPressed: _import, height: 64, fontSize: 20),
            BigButton(
              label: 'Download list',
              icon: Icons.download_rounded,
              onPressed: () => downloadReport(context, wordList: true),
              color: Colors.white,
              edge: AppColors.line,
              height: 64,
              fontSize: 20,
            ),
          ],
        ),
        IgiyaCard(
          key: _filtersKey,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminField(
                controller: null,
                label: 'Search Pangasinan or English',
                prefixIcon: Icons.search_rounded,
                capitalize: false,
                onChanged: (v) => _filter(() => _search = v),
              ),
              const SizedBox(height: 14),
              _label('Category'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chip('All', _category == null, () {
                    _category = null;
                    _topicId = null;
                  }),
                  for (final c in categories)
                    _chip(c, _category == c, () {
                      _category = c;
                      _topicId = null;
                    }),
                ],
              ),
              if (lessons.length > 1) ...[
                const SizedBox(height: 12),
                _label('Lesson'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip('All lessons', _topicId == null, () => _topicId = null),
                    for (final t in lessons) _chip('${t.lesson}', _topicId == t.id, () => _topicId = t.id),
                  ],
                ),
              ],
              if (toCheck > 0) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _chip('⚠️ Needs a check ($toCheck)', _reviewOnly, () => _reviewOnly = !_reviewOnly, color: AppColors.orangeLight),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: _chip('No picture clue ($withoutPicture)', _missingPictureOnly,
                    () => _missingPictureOnly = !_missingPictureOnly),
              ),
              const SizedBox(height: 10),
              Text(
                'Words marked “⚠️ Check” come from open dictionaries (Benton 1971, ABVD). Have a Pangasinan-speaking '
                'teacher check them, and every new word, before class.',
                style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
        if (words.isEmpty)
          IgiyaCard(child: Text('No words found.', textAlign: TextAlign.center, style: AppText.body(19, color: AppColors.muted)))
        else ...[
          _pager(page, pages, words.length),
          // One column in portrait; 2–3 columns when the tablet is sideways or on a computer.
          AdaptiveGrid(
            minItemWidth: 440,
            maxColumns: 3,
            spacing: 16,
            runSpacing: small ? 16 : 20,
            children: [for (final w in shown) _WordCard(word: w, onEdit: () => _edit(w), onDelete: () => _delete(w))],
          ),
          if (pages > 1) _pager(page, pages, words.length),
        ],
      ],
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w800)),
      );

  /// Shows the current range and lets the teacher switch pages.
  Widget _pager(int page, int pages, int total) {
    final from = page * _pageSize + 1;
    final to = (page + 1) * _pageSize < total ? (page + 1) * _pageSize : total;
    return Row(
      children: [
        if (pages > 1)
          RoundIconButton(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Previous words',
            size: 46,
            color: AppColors.tealDark,
            onPressed: page > 0 ? () => _goToPage(page - 1) : null,
          ),
        Expanded(
          child: Text(
            total == 0 ? 'No matching words' : 'Words $from–$to',
            textAlign: TextAlign.center,
            style: AppText.body(17, color: AppColors.muted, weight: FontWeight.w800),
          ),
        ),
        if (pages > 1)
          RoundIconButton(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next words',
            size: 46,
            color: AppColors.tealDark,
            onPressed: page < pages - 1 ? () => _goToPage(page + 1) : null,
          ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback select, {Color? color}) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            AppLook.tap();
            _filter(select);
          },
          child: Pill(label, background: selected ? (color ?? AppColors.yellow) : AppColors.soft, color: selected ? AppColors.onBright : AppColors.ink, fontSize: 16),
        ),
      );
}

Word _previewWord(AdminWord word) => Word(
      id: word.id,
      topicId: word.topicId,
      pangasinan: word.pangasinan,
      english: word.english,
      syllables: word.syllableList,
      imageFile: word.imageFile,
      picture: word.picture,
      colorHex: word.colorHex,
    );

class _WordCard extends StatelessWidget {
  const _WordCard({required this.word, required this.onEdit, required this.onDelete});

  final AdminWord word;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final w = word;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final source = (w.source ?? '').replaceAll(' (CC BY 4.0)', '');
    return IgiyaCard(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 14 : 22, vertical: 14),
      child: Row(
        children: [
          WordPicture(word: _previewWord(w), size: narrow ? 52 : 64, hideAnswer: true),
          SizedBox(width: narrow ? 12 : 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w.pangasinan, style: AppText.display(narrow ? 24 : 28, color: AppColors.tealDark), overflow: TextOverflow.ellipsis),
                Text('${w.stressed}  ·  ${w.english}',
                    style: AppText.body(16, weight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (w.sayAs != null)
                  Text('🗣️ Say it like “${w.sayAs}”',
                      style: AppText.body(15, color: AppColors.tealDark, weight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                Text.rich(
                  TextSpan(children: [
                    if (w.needsReview)
                      TextSpan(text: '⚠️ Check · ', style: TextStyle(color: AppColors.orangeDark, fontWeight: FontWeight.w800)),
                    TextSpan(
                        text: [w.topic, if (source.isNotEmpty) source, if (w.timesAnswered > 0) 'answered ${w.timesAnswered}×'].join(' · ')),
                  ]),
                  style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          RoundIconButton(icon: Icons.edit_rounded, tooltip: 'Edit', size: 46, color: AppColors.tealDark, onPressed: onEdit),
          const SizedBox(width: 10),
          RoundIconButton(icon: Icons.delete_rounded, tooltip: 'Delete', size: 46, color: AppColors.red, onPressed: onDelete),
        ],
      ),
    );
  }
}

/// Add / edit form for one word, with "Say it like" and the stressed syllable (edit only).
class _WordDialog extends StatefulWidget {
  const _WordDialog({required this.topics, required this.defaultTopicId, this.word});

  final List<AdminTopic> topics;
  final int defaultTopicId;
  final AdminWord? word;

  @override
  State<_WordDialog> createState() => _WordDialogState();
}

class _WordDialogState extends State<_WordDialog> {
  late int _topicId = widget.word?.topicId ?? widget.defaultTopicId;
  late final _word = TextEditingController(text: widget.word?.pangasinan ?? '');
  late final _syllables = TextEditingController(text: widget.word?.syllables ?? '');
  late final _english = TextEditingController(text: widget.word?.english ?? '');
  late final _picture = TextEditingController(text: widget.word?.picture ?? '');
  late final _examplePag = TextEditingController(text: widget.word?.examplePag ?? '');
  late final _exampleEn = TextEditingController(text: widget.word?.exampleEn ?? '');
  late final _color = TextEditingController(text: widget.word?.colorHex ?? '');
  late final _sayAs = TextEditingController(text: widget.word?.sayAs ?? '');
  late int? _stress = widget.word?.stress;
  Uint8List? _newImage;
  int? _createdWordId;
  bool _pickingImage = false;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_word, _syllables, _english, _picture, _color, _sayAs, _examplePag, _exampleEn]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The syllables as they will be saved ("ba-to"; the whole word when the field is empty).
  String get _syllableText => (_syllables.text.trim().isEmpty ? _word.text : _syllables.text).trim().toLowerCase();

  List<String> get _syllableList => _syllableText.split('-').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  /// The chosen stress, or null when it no longer fits the syllables.
  int? get _effectiveStress {
    final s = _stress;
    return s != null && s >= 1 && s <= _syllableList.length ? s : null;
  }

  AdminTopic? get _topic => widget.topics.where((t) => t.id == _topicId).firstOrNull;

  Future<void> _pickImage() async {
    setState(() => _pickingImage = true);
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      if (await file.length() > 2 * 1024 * 1024) {
        throw const FormatException('Choose an image up to 2 MB.');
      }
      final bytes = await file.readAsBytes();
      final isJpeg = bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;
      const pngHeader = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
      final isPng = bytes.length >= pngHeader.length &&
          List.generate(pngHeader.length, (i) => i).every((i) => bytes[i] == pngHeader[i]);
      if (!isJpeg && !isPng) throw const FormatException('Choose a JPG or PNG picture.');
      final image = await decodeImageFromList(bytes);
      final tooLarge = image.width > 4096 || image.height > 4096;
      image.dispose();
      if (tooLarge) throw const FormatException('Choose an image up to 4096 pixels on each side.');
      if (mounted) {
        setState(() {
          _newImage = bytes;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  Future<void> _save() async {
    if (_pickingImage) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final wordId = await Services.api.saveWord(
        id: widget.word?.id ?? _createdWordId,
        topicId: _topicId,
        pangasinan: _word.text,
        syllables: _syllables.text.isEmpty ? _word.text : _syllables.text,
        english: _english.text,
        picture: _picture.text,
        colorHex: _color.text,
        examplePag: _examplePag.text,
        exampleEn: _exampleEn.text,
      );
      if (widget.word == null) _createdWordId = wordId;
      final newImage = _newImage;
      if (newImage != null) {
        await Services.api.saveWordImage(wordId, newImage);
        _newImage = null;
        await Services.words.load(force: true);
      }
      final w = widget.word;
      if (w != null) {
        final sayAs = _sayAs.text.trim();
        final stress = _effectiveStress;
        if (sayAs.toLowerCase() != (w.sayAs ?? '').toLowerCase() || stress != w.stress) {
          // After saveWord, so the server checks the stress against the new syllables.
          await Services.api.savePronunciation(w.id, sayAs: sayAs, stress: stress);
          Services.audio.clearVoiceCache();
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (e is AdminSessionEnded) {
        await showAdminError(context, e); // goes back to the Start page (closes this dialog too)
        return;
      }
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => setState(onTap),
          child: Pill(label,
              background: selected ? AppColors.teal : AppColors.soft, color: selected ? Colors.white : AppColors.ink, fontSize: 15),
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final categories = [for (final t in widget.topics) if (seen.add(t.category)) t.category];
    final category = _topic?.category;
    final lessons = widget.topics.where((t) => t.category == category).toList();
    final syllables = _syllableList;
    final stress = _effectiveStress;
    final currentWord = widget.word;
    return AdminDialog(
      emoji: widget.word == null ? '➕' : '✏️',
      color: AppColors.cream,
      title: widget.word == null ? 'Add a word' : 'Edit “${widget.word!.pangasinan}”',
      actions: [
        cancelButton(context, onPressed: _saving ? () {} : () => Navigator.pop(context, false)),
        BigButton(
          label: _saving ? 'Saving…' : 'Save',
          onPressed: _saving || _pickingImage ? null : _save,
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
          _label('Category'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in categories)
                _choice(c, c == category, () {
                  if (c != category) _topicId = widget.topics.firstWhere((t) => t.category == c).id;
                }),
            ],
          ),
          if (lessons.length > 1) ...[
            const SizedBox(height: 12),
            _label('Lesson'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final t in lessons) _choice('${t.lesson}', t.id == _topicId, () => _topicId = t.id)],
            ),
          ],
          const SizedBox(height: 14),
          AdminField(
            controller: _word,
            label: 'Pangasinan word',
            helper: 'e.g. bato',
            capitalize: false,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AdminField(
            controller: _syllables,
            label: 'Syllables',
            helper: 'Put "-" between syllables, e.g. ba-to',
            capitalize: false,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AdminField(controller: _english, label: 'English meaning', helper: 'e.g. stone', capitalize: false),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: AdminField(controller: _picture, label: 'Fallback clue', helper: 'Used when no photo is set', capitalize: false)),
              const SizedBox(width: 12),
              Expanded(child: AdminField(controller: _color, label: 'Color', helper: 'Colors topic, e.g. #E5394B', capitalize: false)),
            ],
          ),
          const SizedBox(height: 12),
          _label('Word picture'),
          if (_newImage != null)
            Image.memory(_newImage!, height: 100, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Text('This image could not be previewed.'))
          else if (currentWord != null)
            Align(alignment: Alignment.centerLeft, child: WordPicture(word: _previewWord(currentWord), size: 100)),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _saving || _pickingImage ? null : _pickImage,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_pickingImage ? 'Choosing image…' :
                    (currentWord == null || !_previewWord(currentWord).hasPicture ? 'Choose picture' : 'Replace picture')),
              ),
              if (_newImage != null)
                TextButton(
                  onPressed: _saving || _pickingImage ? null : () => setState(() => _newImage = null),
                  child: const Text('Discard selected picture'),
                ),
            ],
          ),
          const Text('JPG or PNG, up to 2 MB. The picture is uploaded when you save.'),
          const SizedBox(height: 18),
          Text('✍️ Example sentence (shown under the word card)', style: AppText.body(18, weight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Write a short, correct sentence a child can read, in Pangasinan and in English. Ask a Pangasinan speaker to check it.',
              style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          AdminField(controller: _examplePag, label: 'In Pangasinan', helper: 'e.g. makakainom ak lay danom', capitalize: false),
          const SizedBox(height: 12),
          AdminField(controller: _exampleEn, label: 'In English', helper: 'e.g. I want to drink water', capitalize: false),
          const SizedBox(height: 18),
          Text('🗣️ How Giya says it', style: AppText.body(18, weight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (widget.word == null)
            Text('Add the word first, then edit it to set “Say it like” and the stressed syllable.',
                style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600))
          else ...[
            AdminField(
              controller: _sayAs,
              label: 'Say it like',
              helper: 'Only if Giya’s voice reads the spelling wrong: write the word the way it sounds. '
                  'Leave empty to read it as written.',
              capitalize: false,
            ),
            const SizedBox(height: 12),
            _label('Stressed syllable'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _choice('Not set', stress == null, () => _stress = null),
                for (var i = 0; i < syllables.length; i++)
                  _choice('${i + 1}: ${i + 1 == stress ? syllables[i].toUpperCase() : syllables[i]}', i + 1 == stress, () => _stress = i + 1),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Said: ${stressedSyllables(_syllableText, stress)}',
              style: AppText.body(17, color: AppColors.tealDark, weight: FontWeight.w800),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: AppText.body(16, color: AppColors.redDark)),
          ],
        ],
      ),
    );
  }
}

/// Words → Import: paste rows copied from Excel / Google Sheets (or CSV lines).
/// They are checked here, then sent 1000 at a time. Returns true when words were added.
class _ImportDialog extends StatefulWidget {
  const _ImportDialog();

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  static const _chunk = 1000;
  static const _max = 6000;

  final _text = TextEditingController();
  WordImportRows _rows = WordImportRows.empty;
  bool _busy = false;
  int _sent = 0;
  WordImportResult? _result;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed(String text) => setState(() {
        _rows = WordImportRows.parse(text);
        _result = null;
        _error = null;
      });

  bool get _ready => _rows.rows.isNotEmpty && _rows.rows.length <= _max && !_busy;

  Future<void> _import() async {
    final rows = _rows;
    if (!_ready) return;
    setState(() {
      _busy = true;
      _sent = 0;
      _result = null;
      _error = null;
    });
    var added = 0;
    var skipped = 0;
    var lessons = 0;
    final errors = <String>[...rows.problems];
    String? error;
    try {
      for (var start = 0; start < rows.rows.length; start += _chunk) {
        final end = start + _chunk < rows.rows.length ? start + _chunk : rows.rows.length;
        final r = await Services.api.importWords(rows.rows.sublist(start, end));
        added += r.added;
        skipped += r.skipped;
        lessons += r.lessons;
        errors.addAll(r.errors.map((e) => rows.fixLineNumber(e, start)));
        if (!mounted) return;
        setState(() => _sent = end);
      }
    } catch (e) {
      if (!mounted) return;
      if (e is AdminSessionEnded) {
        await showAdminError(context, e); // goes back to the Start page (closes this dialog too)
        return;
      }
      error = _sent == 0 ? '$e' : 'Stopped after $_sent words: $e';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _result = _sent == 0 && error != null ? null : WordImportResult(added: added, skipped: skipped, lessons: lessons, errors: errors);
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = _rows.rows.length;
    final result = _result;
    OutlineInputBorder border(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c, width: 3));
    final muted = AppText.body(15, color: AppColors.muted, weight: FontWeight.w600);
    return PopScope(
      canPop: !_busy && result == null,
      child: AdminDialog(
        emoji: '📥',
        color: AppColors.yellow,
        title: 'Import words',
        actions: result != null
            ? [cancelButton(context, label: 'Done', onPressed: () => Navigator.pop(context, result.added > 0))]
            : [
                cancelButton(context, onPressed: _busy ? () {} : () => Navigator.pop(context, false)),
                BigButton(
                  label: _busy ? 'Importing…' : (n == 0 ? 'Import' : 'Import $n'),
                  onPressed: _ready ? _import : null,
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
            Text('Copy the rows from Excel or Google Sheets and paste them here, or type CSV lines. One word per row.',
                style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('Columns: pangasinan, english, category, syllables, stress, say_as, picture. Only the first two are needed. '
                'The first row may name the columns. Words already in iGiya are skipped; new lessons are made for each category.',
                style: muted),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              enabled: !_busy && result == null,
              minLines: 6,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _changed,
              style: AppText.body(15),
              decoration: InputDecoration(
                hintText: 'pangasinan, english, category\naso, dog, Animals\nbato, stone, Nature',
                hintStyle: AppText.body(15, color: AppColors.hint),
                filled: true,
                fillColor: AppColors.field,
                contentPadding: const EdgeInsets.all(16),
                enabledBorder: border(AppColors.line),
                disabledBorder: border(AppColors.line),
                focusedBorder: border(AppColors.teal),
                border: border(AppColors.line),
              ),
            ),
            const SizedBox(height: 10),
            if (n > 0)
              Text('$n ${n == 1 ? 'word' : 'words'} ready${_rows.hasHeader ? ' (the first row names the columns)' : ''}',
                  style: AppText.body(17, color: AppColors.tealDark, weight: FontWeight.w800)),
            if (n > _max)
              Text('At most $_max words at a time: import the list in parts.', style: AppText.body(16, color: AppColors.redDark, weight: FontWeight.w700)),
            if (n > 0 && result == null && !_busy)
              for (final r in _rows.rows.take(3))
                Text('${r['pangasinan']} · ${r['english']}${r['category'] != null ? ' · ${r['category']}' : ''}',
                    style: muted, overflow: TextOverflow.ellipsis),
            if (_rows.problems.isNotEmpty && result == null) ...[
              const SizedBox(height: 6),
              Text('${_rows.problems.length} ${_rows.problems.length == 1 ? 'row is' : 'rows are'} left out:',
                  style: AppText.body(15, color: AppColors.feedbackOrangeInk, weight: FontWeight.w800)),
              for (final p in _rows.problems.take(3)) Text(p, style: muted),
            ],
            if (_busy) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: n == 0 ? null : _sent / n, color: AppColors.teal, backgroundColor: AppColors.soft, minHeight: 8),
              const SizedBox(height: 6),
              Text('Importing… $_sent of $n', style: muted),
            ],
            if (result != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.greenLight, borderRadius: BorderRadius.circular(18)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('✅ ${result.added} added', style: AppText.body(18, color: AppColors.greenDark, weight: FontWeight.w800)),
                    Text('${result.skipped} already in iGiya · ${result.lessons} new ${result.lessons == 1 ? 'lesson' : 'lessons'}',
                        style: AppText.body(16, color: AppColors.greenDark, weight: FontWeight.w700)),
                  ],
                ),
              ),
              if (result.errors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('${result.errors.length} not added:', style: AppText.body(15, color: AppColors.redDark, weight: FontWeight.w800)),
                for (final e in result.errors.take(8)) Text(e, style: muted),
                if (result.errors.length > 8) Text('…and ${result.errors.length - 8} more.', style: muted),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: AppText.body(16, color: AppColors.redDark)),
            ],
            const SizedBox(height: 12),
            Text('A CSV file can also be imported on the XAMPP computer at:', style: muted),
            SelectableText('http://localhost/igiya/tools/import_words.php',
                style: AppText.body(15, color: AppColors.tealDark, weight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}
