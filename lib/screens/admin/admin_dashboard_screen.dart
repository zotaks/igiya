import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';


import '../../models/admin_models.dart';
import '../../services/api_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/library_widgets.dart';
import '../../widgets/responsive.dart';
import '../login_screen.dart';
import 'admin_admins_screen.dart';
import 'admin_activity_lessons_screen.dart';
import 'admin_common.dart';
import 'admin_leaderboard_screen.dart';
import 'admin_levels_screen.dart';
import 'admin_security_screen.dart';
import 'admin_student_screen.dart';
import 'admin_students_screen.dart';
import 'admin_syllables_screen.dart';
import 'admin_tablet_screen.dart';
import 'admin_voice_screen.dart';
import 'admin_word_bank_screen.dart';
import 'admin_words_screen.dart';

/// Teacher Dashboard home. Opened by typing a teacher name on the Start page,
/// then the secret key. Same look as the student Home screen: greeting, big menu
/// cards and a stats strip, but for the teacher.
///   Students → monitor every learner; reset progress, unlink tablet, rename, delete
///   Words    → add, edit and delete words
///   Levels & quests → locked levels on/off, quiz pass rate, the quests
///   Voice check → calibrate the microphone, Giya's voice and the voice recognition
///   Admins   → add or remove teachers (name + secret key)
///   This tablet → server address, unsent answers, reload words (teacher only)
///   Security → activity log, close other dashboards
/// Locks itself (back to the Start page) after 10 minutes without a tap.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  static const _refreshEvery = Duration(seconds: 15);
  static const _idleLock = Duration(minutes: 10);

  DashboardOverview? _data;
  Object? _error;
  bool _loading = false;
  int _section = 0;
  Timer? _timer;
  Timer? _idleTimer;
  DateTime _lastTouch = DateTime.now();
  bool _locking = false;

  // Any tap or scroll anywhere in the app counts as "in use".
  void _onPointer(PointerEvent _) => _lastTouch = DateTime.now();

  @override
  void initState() {
    super.initState();
    Services.audio.holdMusic(); // also covers pages opened from the dashboard
    Services.audio.stopMusic();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _idleTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (DateTime.now().difference(_lastTouch) >= _idleLock) _lock();
    });
    _load();
    // Only refresh while this page is on top (a sub-screen does its own refresh).
    _timer = Timer.periodic(_refreshEvery, (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _load(quiet: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _idleTimer?.cancel();
    Services.audio.releaseMusic();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  /// Nobody used the dashboard for a while: close it so a student can't use it.
  Future<void> _lock() async {
    if (_locking || !mounted) return;
    _locking = true;
    _timer?.cancel();
    _idleTimer?.cancel();
    await Services.api.adminLogout();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(notice: 'The Teacher Dashboard locked because nobody used it for 10 minutes.'),
      ),
      (_) => false,
    );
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

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _load(quiet: true);
  }

  Future<void> _close() async {
    final ok = await confirmAction(
      context,
      title: 'Close the dashboard?',
      message: 'The Start page opens again so a student can log in. You can come back with your teacher name and secret key.',
      confirmLabel: 'Close',
      danger: false,
      emoji: '👋',
    );
    if (!ok) return;
    _timer?.cancel();
    _idleTimer?.cancel();
    await Services.api.adminLogout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final d = _data;
    final label = Services.session.admin?.label ?? d?.adminLabel ?? 'Teacher';
    final online = d?.students.where((s) => s.online).toList() ?? const <StudentRow>[];

    return IgiyaPage(
      maxWidth: 1180,
      children: [
        // Header: who is signed in + close button (like Home's "Hi, name!")
        Row(
          children: [
            IconCircle(size: narrow ? 52 : 64, background: AppColors.purpleLight, emoji: '🧑‍🏫'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Teacher Dashboard', style: AppText.display(narrow ? 24 : 32), overflow: TextOverflow.ellipsis),
                  Text('Signed in as $label', style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            RoundIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh',
              size: narrow ? 46 : 52,
              color: AppColors.teal,
              onPressed: _loading ? null : _load,
            ),
            const SizedBox(width: 10),
            RoundIconButton(
              icon: Icons.logout_rounded,
              tooltip: 'Close dashboard',
              size: narrow ? 46 : 52,
              color: AppColors.redDark,
              onPressed: _close,
            ),
          ],
        ),
        if (d == null && _error != null)
          IgiyaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('$_error', style: AppText.body(18, color: AppColors.redDark)),
                const SizedBox(height: 16),
                BigButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: _load, height: 64, fontSize: 22),
              ],
            ),
          )
        else if (d == null)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: AppColors.teal)))
        else ...[
          Wrap(spacing: 12, runSpacing: 12, children: [
            Pill('${d.stats.onlineNow} online', background: AppColors.greenLight, color: AppColors.greenDark),
            Pill('${d.stats.totalStudents} learners'),
            Pill('${d.stats.answersToday} answers today', background: AppColors.cream, color: AppColors.yellowInk),
          ]),
          // Live word counts: in the lessons, with a native voice, and the word bank still needing recordings.
          LibraryPills(key: ValueKey(d.stats.totalWords)),
          if (_section == 2)
          _OnlineCard(students: online, onOpen: (s) => _open(AdminStudentScreen(studentId: s.id, name: s.name))),
        ],
        IgiyaCard(padding: const EdgeInsets.all(16), child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, label) in ['Content', 'Pronunciation', 'Learners & reports', 'Settings'].indexed)
            ChoiceChip(label: Text(label), selected: _section == i,
              onSelected: (_) => setState(() => _section = i)),
        ])),
        AdaptiveGrid(
          minItemWidth: 300,
          maxColumns: 3,
          spacing: 16,
          runSpacing: 16, // room for the cards' bottom edge
          children: [
            if (_section == 2)
            _DashboardTile(
              title: 'Students',
              subtitle: 'See progress · reset · delete',
              icon: const Icon(Icons.groups_rounded, color: AppColors.aqua, size: 60),
              color: AppColors.teal,
              chip: d == null ? null : '${d.stats.totalStudents} ${d.stats.totalStudents == 1 ? 'learner' : 'learners'}',
              onTap: () => _open(const AdminStudentsScreen()),
            ),
            if (_section == 0)
            _DashboardTile(
              title: 'Words',
              subtitle: 'Add, import, check and fix words',
              icon: const Icon(Icons.menu_book_rounded, color: AppColors.blue, size: 60),
              color: AppColors.yellow,
              chip: d == null ? null : '${d.stats.totalWords} words',
              onTap: () => _open(const AdminWordsScreen()),
            ),
            if (_section == 0)
            _DashboardTile(
              title: 'Word bank',
              subtitle: 'Words not in the lessons yet: record, add to lessons or remove',
              icon: const Text('📚', style: TextStyle(fontSize: 56)),
              color: AppColors.purple,
              onTap: () => _open(const AdminWordBankScreen()),
            ),
            if (_section == 0)
            _DashboardTile(
              title: 'Activity lesson words',
              subtitle: 'Choose words per lesson and activity',
              icon: const Icon(Icons.checklist_rounded, color: AppColors.teal, size: 56),
              color: AppColors.teal,
              onTap: () => _open(const AdminActivityLessonsScreen()),
            ),
            if (_section == 0)
            _DashboardTile(
              title: 'Levels & quests',
              subtitle: rulesSummary(d?.rules),
              icon: const Text('🔐', style: TextStyle(fontSize: 56)),
              color: AppColors.hard,
              chip: d == null ? null : '${d.stats.dailyQuestsDone} finished today’s quests',
              onTap: () => _open(const AdminLevelsScreen()),
            ),
            if (_section == 1)
            _DashboardTile(
              title: 'Voice check',
              subtitle: 'Replace recordings and check pronunciation',
              icon: const Icon(Icons.graphic_eq_rounded, color: AppColors.pink, size: 60),
              color: AppColors.blueInk,
              onTap: () => _open(const AdminVoiceScreen()),
            ),
            if (_section == 1)
            _DashboardTile(
              title: 'Syllable voice',
              subtitle: 'Record and review syllable samples',
              icon: const Text('🗣️', style: TextStyle(fontSize: 56)),
              color: AppColors.teal,
              onTap: () => _open(const AdminSyllablesScreen()),
            ),
            if (_section == 1)
            _DashboardTile(
              title: 'Recording Studio',
              subtitle: 'A link for a native speaker far away: her recordings save here',
              icon: const Text('🎙️', style: TextStyle(fontSize: 56)),
              color: AppColors.orange,
              chip: 'Opens in the browser',
              onTap: () => openRecordingStudio(context),
            ),
            if (_section == 3)
            _DashboardTile(
              title: 'Teachers',
              subtitle: 'Names and secret keys',
              icon: const Icon(Icons.admin_panel_settings_rounded, color: AppColors.purple, size: 60),
              color: AppColors.purple,
              onTap: () => _open(const AdminAdminsScreen()),
            ),
            if (_section == 3)
            _DashboardTile(
              title: 'This tablet',
              subtitle: 'Server, unsent answers, words',
              icon: const Icon(Icons.tablet_android_rounded, color: AppColors.pink, size: 60),
              color: AppColors.pink,
              onTap: () => _open(const AdminTabletScreen()),
            ),
            if (_section == 2)
            _DashboardTile(
              title: 'Leaderboard',
              subtitle: 'Daily, weekly and monthly progress',
              icon: const Icon(Icons.leaderboard_rounded, color: AppColors.purple, size: 60),
              color: AppColors.purpleLight,
              onTap: () => _open(const AdminLeaderboardScreen()),
            ),
            if (_section == 2)
            _DashboardTile(
              title: 'Reports',
              subtitle: 'Download class progress for Excel',
              icon: const Icon(Icons.table_chart_rounded, color: AppColors.orange, size: 60),
              color: AppColors.orange,
              chip: 'CSV',
              onTap: () => downloadReport(context),
            ),
            if (_section == 3)
            _DashboardTile(
              title: 'Security',
              subtitle: 'Activity log · close other dashboards',
              icon: const Icon(Icons.shield_rounded, color: AppColors.green, size: 60),
              color: AppColors.green,
              onTap: () => _open(const AdminSecurityScreen()),
            ),
          ],
        ),
        if (d != null && _section == 2) _LatestAnswers(answers: d.recent),
      ],
    );
  }
}

/// "Using iGiya right now" with a chip per learner.
class _OnlineCard extends StatelessWidget {
  const _OnlineCard({required this.students, required this.onOpen});

  final List<StudentRow> students;
  final ValueChanged<StudentRow> onOpen;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      emoji: '📶',
      color: AppColors.greenLight,
      title: 'Using iGiya now',
      trailing: Pill('${students.length}', background: AppColors.greenLight, color: AppColors.greenDark, fontSize: 16),
      children: [
        if (students.isEmpty)
          Text('No one has the app open right now.', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600))
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final s in students)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      AppLook.tap();
                      onOpen(s);
                    },
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(5, 5, 16, 5),
                      decoration: BoxDecoration(color: AppColors.greenLight, borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StudentAvatar(name: s.name, online: true, avatar: s.avatar, size: 34),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(s.name,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body(17, color: AppColors.greenDark, weight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The 20 latest answers from every learner.
class _LatestAnswers extends StatelessWidget {
  const _LatestAnswers({required this.answers});

  final List<AnswerRow> answers;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      emoji: '📝',
      color: AppColors.cream,
      title: 'Latest answers',
      children: [
        if (answers.isEmpty)
          Text('No answers saved yet.', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600))
        else
          for (final a in answers.take(10)) AnswerLine(answer: a, showStudent: true),
      ],
    );
  }
}

/// Calm, consistent navigation for teacher tools; destinations retain their names.
class _DashboardTile extends StatelessWidget {
  const _DashboardTile({required this.title, required this.subtitle, required this.icon,
    required this.color, required this.onTap, this.chip});
  final String title;
  final String subtitle;
  final Widget icon;
  final Color color;
  final VoidCallback onTap;
  final String? chip;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.card,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: AppColors.line)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Container(width: 44, height: 44, padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: color.withAlpha(24), borderRadius: BorderRadius.circular(12)),
            child: FittedBox(child: icon)),
          const Spacer(), Icon(Icons.arrow_forward_rounded, color: AppColors.muted, size: 22),
        ]),
        const SizedBox(height: 16),
        Text(title, style: AppText.display(23)),
        const SizedBox(height: 8),
        Text(subtitle, style: AppText.body(16, color: AppColors.muted)),
        if (chip != null) ...[const SizedBox(height: 12), Text(chip!, style: AppText.body(14, color: AppColors.tealDark))],
      ]),
    )),
  );
}
