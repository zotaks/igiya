import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../services/services.dart';
import 'admin_common.dart';

class AdminLessonWordsScreen extends StatefulWidget {
  const AdminLessonWordsScreen({super.key, required this.topics});

  final List<AdminTopic> topics;

  @override
  State<AdminLessonWordsScreen> createState() => _AdminLessonWordsScreenState();
}

class _AdminLessonWordsScreenState extends State<AdminLessonWordsScreen> {
  int? _topicId;
  bool _busy = false;
  bool _ready = false;
  bool _automatic = true;
  String _query = '';
  List<Map<String, dynamic>> _words = [];
  Set<int> _selected = {};

  Future<void> _load(int id) async {
    setState(() {
      _topicId = id;
      _busy = true;
      _ready = false;
      _query = '';
    });
    try {
      final data = await Services.api.adminLessonWords(id);
      if (!mounted) return;
      setState(() {
        _words = (data['words'] as List).cast<Map<String, dynamic>>();
        _selected = (data['word_ids'] as List).cast<int>().toSet();
        _automatic = data['automatic'] == true;
        _ready = true;
      });
    } catch (error) {
      if (mounted) await showAdminError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool automatic = false}) async {
    final id = _topicId!;
    setState(() => _busy = true);
    try {
      await Services.api.saveLessonWords(id, _selected.toList(), automatic: automatic);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        await showAdminError(context, error);
      }
      return;
    }
    if (!mounted) return;
    showAdminMessage(context, automatic ? 'Automatic lesson words restored.' : 'Lesson words published.');
    await _load(id);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _words.where((word) =>
        '${word['pangasinan']} ${word['english']}'.toLowerCase().contains(_query)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Lesson words')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButton<int>(
                    isExpanded: true,
                    value: _topicId,
                    hint: const Text('Choose a lesson'),
                    items: [
                      for (final topic in widget.topics)
                        DropdownMenuItem(value: topic.id, child: Text(topic.name)),
                    ],
                    onChanged: _busy ? null : (id) {
                      if (id != null) _load(id);
                    },
                  ),
                  if (_busy) const LinearProgressIndicator(),
                  if (_ready) ...[
                    TextField(
                      key: ValueKey(_topicId),
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'Search Pangasinan or English',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                      onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
                    ),
                    const SizedBox(height: 8),
                    Text('${_selected.length} selected · ${_automatic ? 'Automatic' : 'Teacher selection'}'),
                  ],
                ],
              ),
            ),
            if (_ready)
              Expanded(
                child: visible.isEmpty
                    ? const Center(child: Text('No matching lesson words.'))
                    : ListView.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final word = visible[index];
                          final id = word['word_id'] as int;
                          return CheckboxListTile(
                            title: Text('${word['pangasinan']}'),
                            subtitle: Text('${word['english']}'),
                            value: _selected.contains(id),
                            onChanged: _busy ? null : (checked) => setState(() {
                              if (checked == true) {
                                _selected.add(id);
                              } else {
                                _selected.remove(id);
                              }
                            }),
                          );
                        },
                      ),
              )
            else
              Expanded(
                child: Center(
                  child: _busy || _topicId == null
                      ? const Text('Choose a lesson to manage its words.')
                      : TextButton(onPressed: () => _load(_topicId!), child: const Text('Try again')),
                ),
              ),
            if (_ready)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  children: [
                    FilledButton(
                      onPressed: _busy || (_selected.isEmpty && _automatic)
                          ? null
                          : () => _save(automatic: _selected.isEmpty),
                      child: Text(_selected.isEmpty ? 'Use default words' : 'Publish selection'),
                    ),
                    if (_selected.isNotEmpty) TextButton(
                      onPressed: _busy || _automatic ? null : () => _save(automatic: true),
                      child: const Text('Restore automatic words'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
