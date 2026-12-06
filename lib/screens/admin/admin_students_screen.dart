import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../services/api_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/responsive.dart';
import 'admin_common.dart';
import 'admin_student_screen.dart';

enum _Filter { all, online, today }

enum _Sort { recent, name, words, stars }

/// Every registered learner: who is online, words learned, stars.
/// Tap a learner to see their full progress and to reset, unlink, rename or delete.
/// Refreshes by itself every 15 seconds.
class AdminStudentsScreen extends StatefulWidget {
  const AdminStudentsScreen({super.key});

  @override
  State<AdminStudentsScreen> createState() => _AdminStudentsScreenState();
}

class _AdminStudentsScreenState extends State<AdminStudentsScreen> {
  DashboardOverview? _data;
  Object? _error;
  bool _loading = false;
  Timer? _timer;
  String _search = '';
  _Filter _filter = _Filter.all;
  _Sort _sort = _Sort.recent;

  @override
  void initState() {
    super.initState();
    _load();
    // Only refresh while this page is on top (not under a student's page or a dialog).
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _load(quiet: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_loading || !mounted) return;
    setState(() => _loading = true);
    try {
      final d = await Services.api.adminOverview();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (!quiet || _data == null) setState(() => _error = e);
      if (!quiet || e is AdminSessionEnded) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(StudentRow s) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminStudentScreen(studentId: s.id, name: s.name)));
    _load(quiet: true);
  }

  List<StudentRow> _visible(DashboardOverview d) {
    final q = _search.trim().toLowerCase();
    final now = DateTime.now();
    final sinceMidnight = now.difference(DateTime(now.year, now.month, now.day)).inSeconds;
    final list = d.students.where((s) {
      if (q.isNotEmpty && !s.name.toLowerCase().contains(q)) return false;
      if (_filter == _Filter.online && !s.online) return false;
      if (_filter == _Filter.today && (s.secondsSinceSeen == null || s.secondsSinceSeen! > sinceMidnight)) return false;
      return true;
    }).toList();
    switch (_sort) {
      case _Sort.recent:
        list.sort((a, b) => (a.secondsSinceSeen ?? 1 << 30).compareTo(b.secondsSinceSeen ?? 1 << 30));
      case _Sort.name:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case _Sort.words:
        list.sort((a, b) => b.wordsLearned.compareTo(a.wordsLearned));
      case _Sort.stars:
        list.sort((a, b) => b.stars.compareTo(a.stars));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      if (_error != null) return AdminErrorPage(title: 'Students', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Students');
    }
    final visible = _visible(d);
    final online = d.students.where((s) => s.online).length;
    return IgiyaPage(
      children: [
        TopBar(
          title: 'Students',
          trailing: Pill.counter('$online online', icon: Icons.sensors_rounded, iconColor: online > 0 ? AppColors.green : AppColors.muted),
        ),
        IgiyaCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminField(
                controller: null,
                label: 'Search a name',
                prefixIcon: Icons.search_rounded,
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _chip('All (${d.students.length})', _filter == _Filter.all, () => _filter = _Filter.all),
                  _chip('Online now ($online)', _filter == _Filter.online, () => _filter = _Filter.online),
                  _chip('Active today', _filter == _Filter.today, () => _filter = _Filter.today),
                  const SizedBox(width: 6),
                  _sortMenu(),
                ],
              ),
            ],
          ),
        ),
        if (visible.isEmpty)
          IgiyaCard(
            child: Text(
              d.students.isEmpty ? 'No students yet. They appear here after they type their name on the Start page.' : 'No student matches.',
              textAlign: TextAlign.center,
              style: AppText.body(19, color: AppColors.muted, weight: FontWeight.w600),
            ),
          )
        else
          // One column in portrait; 2–3 columns when the tablet is sideways or on a computer.
          AdaptiveGrid(
            minItemWidth: 420,
            maxColumns: 3,
            spacing: 18,
            runSpacing: context.isNarrow || context.isShort ? 16 : 24,
            children: [for (final s in visible) _StudentCard(student: s, onTap: () => _open(s))],
          ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback select) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          AppLook.tap();
          setState(select);
        },
        child: Pill(
          label,
          background: selected ? AppColors.teal : AppColors.soft,
          color: selected ? Colors.white : AppColors.ink,
          fontSize: 16,
        ),
      ),
    );
  }

  Widget _sortMenu() {
    const names = {_Sort.recent: 'Recently active', _Sort.name: 'Name A–Z', _Sort.words: 'Most words', _Sort.stars: 'Most stars'};
    return PopupMenuButton<_Sort>(
      tooltip: 'Sort',
      initialValue: _sort,
      onSelected: (v) => setState(() => _sort = v),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      itemBuilder: (_) => [
        for (final e in names.entries) PopupMenuItem(value: e.key, child: Text(e.value, style: AppText.body(17))),
      ],
      child: Pill('Sort: ${names[_sort]}', background: AppColors.card, color: AppColors.tealDark, icon: Icons.swap_vert_rounded, fontSize: 16),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.student, required this.onTap});

  final StudentRow student;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Semantics(
      button: true,
      label: '${s.name}, ${seenAgo(s.secondsSinceSeen, online: s.online)}, ${s.wordsLearned} of ${s.totalWords} words, ${s.stars} stars',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          AppLook.tap();
          onTap();
        },
        child: IgiyaCard(
          padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 24, vertical: narrow ? 16 : 20),
          child: Row(
            children: [
              StudentAvatar(name: s.name, online: s.online, avatar: s.avatar, size: narrow ? 50 : 60),
              SizedBox(width: narrow ? 12 : 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, style: AppText.display(narrow ? 22 : 26), overflow: TextOverflow.ellipsis),
                    Text(
                      '${seenAgo(s.secondsSinceSeen, online: s.online)}'
                      '${s.answersToday > 0 ? ' · ${s.answersToday} answers today' : ''}'
                      '${s.tabletLinked ? '' : ' · no tablet'}'
                      '${switch (s.experience) { 'new' => ' · 🌱 new to Pangasinan', 'some' => ' · 🌿 knows some', 'fluent' => ' · 🌳 speaks it', _ => '' }}',
                      style: AppText.body(15, color: s.online ? AppColors.greenDark : AppColors.muted, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ProgressTrack(
                            value: s.totalWords == 0 ? 0 : s.wordsLearned / s.totalWords,
                            color: AppColors.teal,
                            height: 12,
                            semanticsLabel: '${s.wordsLearned} of ${s.totalWords} words learned',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text('${s.wordsLearned}/${s.totalWords} words', style: AppText.body(14, color: AppColors.muted, weight: FontWeight.w800)),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: narrow ? 10 : 18),
              Column(
                children: [
                  Text('⭐', style: TextStyle(fontSize: narrow ? 22 : 26)),
                  Text('${s.stars}', style: AppText.display(narrow ? 20 : 24)),
                ],
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 32),
            ],
          ),
        ),
      ),
    );
  }
}
