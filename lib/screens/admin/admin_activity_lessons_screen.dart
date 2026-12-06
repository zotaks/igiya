import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/responsive.dart';

/// One teacher workflow: Category -> Lesson -> Activity -> Words -> Publish.
/// An empty published selection restores the default words for this activity.
class AdminActivityLessonsScreen extends StatefulWidget {
  const AdminActivityLessonsScreen({super.key});

  @override
  State<AdminActivityLessonsScreen> createState() =>
      _AdminActivityLessonsScreenState();
}

class _AdminActivityLessonsScreenState
    extends State<AdminActivityLessonsScreen> {
  static const Map<String, String> _activities = {
    'learn_words': 'Learn Words',
    'listen_find': 'Listen & Find',
    'say_it': 'Say It!',
    'build_word': 'Build the Word',
    'quiz_easy': 'Quiz Easy',
    'quiz_medium': 'Quiz Medium',
    'quiz_hard': 'Quiz Hard',
    'memory_match': 'Memory Match',
    'animal_sounds': 'Animal Sounds',
    'yes_no': 'Yes or No',
    'map': 'Word Map',
  };

  static const Map<String, IconData> _activityIcons = {
    'learn_words': Icons.menu_book_rounded,
    'listen_find': Icons.headphones_rounded,
    'say_it': Icons.mic_rounded,
    'build_word': Icons.extension_rounded,
    'quiz_easy': Icons.quiz_rounded,
    'quiz_medium': Icons.quiz_rounded,
    'quiz_hard': Icons.quiz_rounded,
    'memory_match': Icons.style_rounded,
    'animal_sounds': Icons.pets_rounded,
    'yes_no': Icons.thumbs_up_down_rounded,
    'map': Icons.map_rounded,
  };

  WordList? _catalog;
  int _step = 0;
  String? _category;
  int? _topicId;
  String? _activity;
  Set<int> _selected = <int>{};
  String _search = '';
  String? _error;
  bool _loadingCatalog = true;
  bool _busy = false;
  bool _dirty = false;
  bool _selectionLoaded = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  List<AdminTopic> get _allTopics =>
      _catalog?.topics ?? <AdminTopic>[];

  List<AdminTopic> get _categoryTopics => _allTopics
      .where((topic) => topic.category == _category)
      .toList()
    ..sort((a, b) {
      final lesson = a.lesson.compareTo(b.lesson);
      return lesson != 0 ? lesson : a.name.compareTo(b.name);
    });

  List<AdminWord> get _lessonWords =>
      (_catalog?.words ?? <AdminWord>[])
          .where((word) => word.topicId == _topicId)
          .toList()
        ..sort((a, b) =>
            a.pangasinan.toLowerCase().compareTo(b.pangasinan.toLowerCase()));

  Future<void> _loadCatalog() async {
    if (_busy) return;
    setState(() {
      _loadingCatalog = true;
      _error = null;
    });
    try {
      final catalog = await Services.api.adminWords();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _step = 0;
        _category = null;
        _topicId = null;
        _activity = null;
        _selected = <int>{};
        _dirty = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the words: $e');
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave without publishing?'),
        content: const Text(
          'The selected words have not been published. Your changes will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard changes'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _goBack() async {
    if (_busy || _loadingCatalog) return;
    if (_step == 0) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    if (_step == 3 && !await _confirmDiscard()) return;
    if (!mounted) return;
    setState(() {
      _step--;
      _error = null;
      _dirty = false;
      _selected = <int>{};
      _search = '';
      if (_step < 3) _activity = null;
      if (_step < 2) _topicId = null;
      if (_step < 1) _category = null;
    });
  }

  void _chooseCategory(String category) {
    if (_busy) return;
    setState(() {
      _category = category;
      _topicId = null;
      _activity = null;
      _step = 1;
      _error = null;
    });
  }

  void _chooseLesson(int id) {
    if (_busy) return;
    setState(() {
      _topicId = id;
      _activity = null;
      _step = 2;
      _error = null;
    });
  }

  Future<void> _chooseActivity(String activity) async {
    if (_busy || _topicId == null) return;
    final request = ++_request;
    final topicId = _topicId!;
    setState(() {
      _activity = activity;
      _step = 3;
      _busy = true;
      _error = null;
      _selected = <int>{};
      _dirty = false;
      _selectionLoaded = false;
      _search = '';
    });
    try {
      final result =
          await Services.api.lessonActivitySelection(activity, topicId);
      if (!mounted || request != _request) return;
      final allowed = _lessonWords.map((w) => w.id).toSet();
      final selected = <int>{};
      final saved = result['word_ids'];
      if (saved is List) {
        for (final item in saved) {
          final id = int.tryParse(item.toString());
          if (id != null && allowed.contains(id)) selected.add(id);
        }
      }
      setState(() {
        _selected = selected;
        _dirty = false;
        _selectionLoaded = true;
      });
    } catch (e) {
      if (mounted && request == _request) {
        setState(() =>
            _error = 'Could not load saved choices. Retry before publishing: $e');
      }
    } finally {
      if (mounted && request == _request) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _publish({bool restoreDefaults = false}) async {
    final topicId = _topicId;
    final activity = _activity;
    if (topicId == null || activity == null || _busy || !_selectionLoaded) return;
    final ids = restoreDefaults ? <int>[] : (_selected.toList()..sort());
    setState(() => _busy = true);
    try {
      await Services.api.publishLessonActivity(activity, topicId, ids);
      if (!mounted) return;
      setState(() {
        _selected = ids.toSet();
        _dirty = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ids.isEmpty
            ? 'Default words restored for this lesson and activity.'
            : '${ids.length} words published for ${_activities[activity]}.'),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not publish: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _menuButton({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color edge,
    required VoidCallback onTap,
  }) {
    return MenuCard(
      title: title,
      subtitle: subtitle,
      icon: Icon(icon, color: AppColors.tealDark, size: 50),
      color: color,
      edge: edge,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = _allTopics.map((t) => t.category).toSet().toList()
      ..sort();
    final topic = _allTopics.where((t) => t.id == _topicId).firstOrNull;
    final lessonWords = _lessonWords;
    final query = _search.trim().toLowerCase();
    final visible = lessonWords
        .where((w) =>
            ('${w.pangasinan} ${w.english}').toLowerCase().contains(query))
        .toList();

    final headings = <String>['Choose a category', 'Choose a lesson',
      'Choose an activity', 'Choose words'];
    final hint = <String>[
      'Tap the category you want to manage.',
      'Tap the lesson you want to edit.',
      'Choose what learners will practise in this lesson.',
      'Tick the words and press Publish. No selection uses default words.',
    ];

    return PopScope(
      canPop: _step == 0 && !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Assign Lesson Words'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Back',
            onPressed: _busy ? null : _goBack,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Refresh words',
              onPressed: _busy || _loadingCatalog || _dirty
                  ? null
                  : _loadCatalog,
            ),
          ],
        ),
        body: SafeArea(
          child: _loadingCatalog
              ? const Center(child: CircularProgressIndicator())
              : _catalog == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error ?? 'No word list available.'),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _loadCatalog,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(headings[_step],
                            style: AppText.display(27)),
                        const SizedBox(height: 6),
                        Text(hint[_step],
                            style: AppText.body(16, color: AppColors.muted)),
                        if (_category != null) ...[
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            Chip(label: Text(_category!)),
                            if (topic != null) Chip(label: Text(topic.name)),
                            if (_activity != null)
                              Chip(label: Text(_activities[_activity]!)),
                          ]),
                        ],
                        const SizedBox(height: 20),
                        if (_error != null) ...[
                          Text(_error!,
                              style: const TextStyle(color: Colors.red)),
                          const SizedBox(height: 12),
                          if (_step == 3)
                            OutlinedButton.icon(
                              onPressed: _busy || _activity == null
                                  ? null
                                  : () => _chooseActivity(_activity!),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry loading selection'),
                            ),
                        ],
                        if (_busy) const LinearProgressIndicator(),
                        if (_step == 0)
                          _buildCategoryButtons(categories)
                        else if (_step == 1)
                          _buildLessonButtons()
                        else if (_step == 2)
                          _buildActivityButtons()
                        else
                          _buildWordPicker(visible, lessonWords),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildCategoryButtons(List<String> categories) {
    if (categories.isEmpty) return const Text('No categories available.');
    final colors = [AppColors.teal, AppColors.purple, AppColors.blueInk,
      AppColors.orange, AppColors.green, AppColors.pink];
    final edges = [AppColors.tealDark, AppColors.purpleDark, AppColors.blueInk,
      AppColors.orangeDark, AppColors.greenDark, AppColors.pinkDark];
    return AdaptiveGrid(
      minItemWidth: 260,
      maxColumns: 3,
      spacing: 16,
      runSpacing: 18,
      children: [
        for (var i = 0; i < categories.length; i++)
          _menuButton(
            title: categories[i],
            subtitle: '${_allTopics.where((t) => t.category == categories[i]).length} lessons',
            icon: Icons.folder_rounded,
            color: colors[i % colors.length],
            edge: edges[i % edges.length],
            onTap: () => _chooseCategory(categories[i]),
          ),
      ],
    );
  }

  Widget _buildLessonButtons() {
    final topics = _categoryTopics;
    if (topics.isEmpty) return const Text('No lessons in this category.');
    return AdaptiveGrid(
      minItemWidth: 260,
      maxColumns: 3,
      spacing: 16,
      runSpacing: 18,
      children: [
        for (final t in topics)
          _menuButton(
            title: t.name,
            subtitle: 'Lesson ${t.lesson} · ${(_catalog?.words ?? <AdminWord>[]).where((w) => w.topicId == t.id).length} words',
            icon: Icons.menu_book_rounded,
            color: AppColors.teal,
            edge: AppColors.tealDark,
            onTap: () => _chooseLesson(t.id),
          ),
      ],
    );
  }

  Widget _buildActivityButtons() {
    return AdaptiveGrid(
      minItemWidth: 260,
      maxColumns: 3,
      spacing: 16,
      runSpacing: 18,
      children: [
        for (final entry in _activities.entries)
          _menuButton(
            title: entry.value,
            subtitle: 'Choose words for ${entry.value}',
            icon: _activityIcons[entry.key]!,
            color: switch (entry.key) {
              'say_it' => AppColors.pink,
              'memory_match' => AppColors.purple,
              'build_word' => AppColors.orange,
              'animal_sounds' => AppColors.orange,
              'yes_no' => AppColors.green,
              _ => AppColors.teal,
            },
            edge: switch (entry.key) {
              'say_it' => AppColors.pinkDark,
              'memory_match' => AppColors.purpleDark,
              'build_word' => AppColors.orangeDark,
              'animal_sounds' => AppColors.orangeDark,
              'yes_no' => AppColors.greenDark,
              _ => AppColors.tealDark,
            },
            onTap: () => _chooseActivity(entry.key),
          ),
      ],
    );
  }

  Widget _buildWordPicker(List<AdminWord> visible, List<AdminWord> all) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          enabled: !_busy,
          decoration: const InputDecoration(
            labelText: 'Search Pangasinan or English',
            prefixIcon: Icon(Icons.search_rounded),
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Chip(label: Text('${_selected.length} selected')),
          Chip(label: Text('${visible.length} shown')),
          Chip(label: Text('${all.length} words in lesson')),
        ]),
        if (_dirty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Changes not published yet.',
                style: TextStyle(color: Colors.deepOrange)),
          ),
        Row(children: [
          TextButton.icon(
            onPressed: _busy || !_selectionLoaded
                ? null
                : () => setState(() {
                    _selected.addAll(visible.map((w) => w.id));
                    _dirty = true;
                  }),
            icon: const Icon(Icons.select_all_rounded),
            label: const Text('Select shown'),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _busy || !_selectionLoaded
                ? null
                : () => setState(() {
                    _selected.clear();
                    _dirty = true;
                  }),
            icon: const Icon(Icons.clear_all),
            label: const Text('Clear'),
          ),
        ]),
        if (all.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('This lesson has no words yet. Add words in the Words manager.'),
          )
        else if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No words match your search.'),
          )
        else
          for (final word in visible)
            Card(
              margin: const EdgeInsets.symmetric(vertical: 3),
              child: CheckboxListTile(
                value: _selected.contains(word.id),
                title: Text(word.pangasinan),
                subtitle: Text(word.english),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: _busy || !_selectionLoaded
                    ? null
                    : (checked) => setState(() {
                        if (checked == true) {
                          _selected.add(word.id);
                        } else {
                          _selected.remove(word.id);
                        }
                        _dirty = true;
                      }),
              ),
            ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy || !_selectionLoaded || _topicId == null
              ? null
              : () => _publish(),
          icon: const Icon(Icons.publish_rounded),
          label: const Text('Publish Selected Words'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54)),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy || !_selectionLoaded || _topicId == null
              ? null
              : () => _publish(restoreDefaults: true),
          icon: const Icon(Icons.restore_rounded),
          label: const Text('Restore Default Words'),
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50)),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
