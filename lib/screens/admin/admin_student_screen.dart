import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/badge_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/responsive.dart';
import '../quiz_levels_screen.dart';
import 'admin_common.dart';

/// One learner's full progress (same layout as the student's My Progress),
/// plus the admin powers: reset progress, unlink tablet, rename, delete.
class AdminStudentScreen extends StatefulWidget {
  const AdminStudentScreen({super.key, required this.studentId, required this.name});

  final int studentId;
  final String name;

  @override
  State<AdminStudentScreen> createState() => _AdminStudentScreenState();
}

class _AdminStudentScreenState extends State<AdminStudentScreen> {
  StudentDetail? _data;
  Object? _error;
  late String _name = widget.name;
  bool _busy = false;
  bool _showAllAnswers = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Services.api.adminStudent(widget.studentId);
      if (!mounted) return;
      setState(() {
        _data = d;
        _name = d.report.studentName;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      if (e is AdminSessionEnded) await showAdminError(context, e);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final ok = await confirmAction(
      context,
      title: 'Reset $_name’s progress?',
      message: 'This deletes every saved answer: words learned, activity scores, quiz scores and stars go back to zero. '
          '$_name can still log in and start again. This can’t be undone.',
      confirmLabel: 'Reset',
      emoji: '🔄',
    );
    if (!ok) return;
    await _run(() async {
      final n = await Services.api.resetProgress(widget.studentId);
      if (!mounted) return;
      showAdminMessage(context, 'Progress reset. $n answers deleted.');
      await _load();
    });
  }

  Future<void> _grantAll() async {
    final ok = await confirmAction(context,
      title: 'Unlock all lessons for $_name?',
      message: 'This grants access but does not change quiz scores or mark learning activities complete.',
      confirmLabel: 'Unlock all', danger: false, emoji: '🔓');
    if (!ok) return;
    await _run(() async {
      await Services.api.setLearnerUnlock(widget.studentId, true);
      if (!mounted) return;
      showAdminMessage(context, 'All lessons unlocked. Learner access refreshes with progress sync.');
      await _load();
    });
  }

  Future<void> _revokeAll() async {
    final ok = await confirmAction(context,
      title: 'Restore normal lesson locks?',
      message: 'Existing scores and completed answers are kept.',
      confirmLabel: 'Restore locks', danger: false, emoji: '🔒');
    if (!ok) return;
    await _run(() async {
      await Services.api.setLearnerUnlock(widget.studentId, false);
      if (!mounted) return;
      showAdminMessage(context, 'Normal lesson locks restored.');
      await _load();
    });
  }

  Future<void> _unlink() async {
    final ok = await confirmAction(
      context,
      title: 'Unlink the tablet?',
      message: 'The tablet $_name uses is logged out. Their progress is kept, and the next tablet '
          'that types this name becomes theirs. Use this for a lost, broken or new tablet.',
      confirmLabel: 'Unlink',
      danger: false,
      emoji: '📱',
    );
    if (!ok) return;
    await _run(() async {
      await Services.api.unlinkTablet(widget.studentId);
      if (!mounted) return;
      showAdminMessage(context, '$_name was unlinked from the tablet.');
      await _load();
    });
  }

  Future<void> _rename() async {
    final name = await askText(
      context,
      title: 'Rename student',
      label: 'New name',
      initial: _name,
      helper: 'Letters and spaces only. The student types this new name next time.',
    );
    if (name == null || name.trim().isEmpty || name.trim() == _name) return;
    await _run(() async {
      final saved = await Services.api.renameStudent(widget.studentId, name);
      if (!mounted) return;
      setState(() => _name = saved);
      showAdminMessage(context, 'Renamed to $saved.');
      await _load();
    });
  }

  Future<void> _delete() async {
    final ok = await confirmByTyping(
      context,
      mustType: _name,
      title: 'Delete $_name?',
      message: 'This removes $_name and all their saved answers from iGiya. If they type their name again, '
          'they start as a new student. This can’t be undone.',
      confirmLabel: 'Delete',
      emoji: '🗑️',
    );
    if (!ok) return;
    await _run(() async {
      await Services.api.deleteStudent(widget.studentId);
      if (!mounted) return;
      showAdminMessage(context, '$_name was deleted.');
      Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      if (_error != null) return AdminErrorPage(title: _name, error: _error!, onRetry: _load);
      return AdminLoading(title: _name);
    }
    final r = d.report;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final answers = _showAllAnswers ? d.answers : d.answers.take(10).toList();

    return IgiyaPage(
      children: [
        TopBar(
          title: _name,
          trailing: d.online
              ? Pill('Online', background: AppColors.greenLight, color: AppColors.greenDark, dot: true, fontSize: 16)
              : Pill('Offline', background: AppColors.soft, color: AppColors.muted, dot: true, fontSize: 16),
        ),

        // Portrait: one column. Sideways or on a computer: progress on the left, answers and tools on the right.
        AdminColumns(
          start: [
            // Who / when
            IgiyaCard(
              padding: EdgeInsets.all(narrow ? 18 : 24),
              child: Row(
                children: [
                  StudentAvatar(name: _name, online: d.online, avatar: r.avatar, size: narrow ? 64 : 88),
                  SizedBox(width: narrow ? 14 : 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _info(Icons.access_time_rounded, d.online ? 'Using iGiya right now' : 'Last seen ${shortDateTime(d.lastSeen)}'),
                        _info(Icons.login_rounded, 'Last login ${shortDateTime(d.lastLogin)}'),
                        _info(Icons.cake_rounded, 'Joined ${shortDateTime(d.joined)}'),
                        _info(Icons.tablet_android_rounded,
                            d.tabletLinked ? 'Linked to a tablet since ${shortDateTime(d.tabletLinkedAt)}' : 'Not linked to a tablet'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Numbers (like My Progress)
            AdaptiveGrid(
              minItemWidth: 150,
              maxColumns: 3,
              spacing: 18,
              runSpacing: 24, // room for the cards' bottom edge
              children: [
                StatTile(emoji: '📖', background: AppColors.cream, label: 'Words learned', value: '${r.wordsLearned}', suffix: ' / ${r.totalWords}'),
                StatTile(emoji: '⭐', background: AppColors.orangeLight, label: 'Stars', value: '${r.stars}'),
                StatTile(emoji: '🔥', background: AppColors.pinkLight, label: 'Days played', value: '${r.daysPlayed}'),
                StatTile(emoji: '❓', background: AppColors.purpleLight, label: 'Quizzes taken', value: '${d.quizzesTaken}'),
                StatTile(
                  emoji: '🎤',
                  background: AppColors.pinkLight,
                  label: 'Pronunciation (AI)',
                  value: r.pronunciationAvg == null ? '—' : '${r.pronunciationAvg}',
                  suffix: r.pronunciationAvg == null ? '' : '%',
                ),
                StatTile(emoji: '🏅', background: AppColors.cream, label: 'Badges', value: '${r.badgesEarned}', suffix: ' / ${r.badges.length}'),
              ],
            ),
            AdminCard(
              emoji: '🎯',
              color: AppColors.tealLight,
              title: 'Activities and quizzes',
              children: [
                _scoreRow(Icons.headphones_rounded, AppColors.teal, 'Listen & Find', r.activity(Activity.listenFind)),
                _scoreRow(Icons.mic_rounded, AppColors.pink, 'Say It!', r.activity(Activity.sayIt)),
                _scoreRow(Icons.extension_rounded, AppColors.yellowDark, 'Build the Word', r.activity(Activity.buildWord)),
                _scoreRow(Icons.style_rounded, AppColors.purple, 'Memory Match', r.activity(Activity.memoryMatch)),
                _scoreRow(Icons.pets_rounded, AppColors.orangeDark, 'Animal Sounds', r.activity(Activity.animalSounds)),
                _scoreRow(Icons.thumbs_up_down_rounded, AppColors.greenDark, 'Yes or No', r.activity(Activity.yesNo)),
                Divider(height: 22, color: AppColors.line, thickness: 2),
                for (final level in QuizLevel.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Pill(level.label, background: level.color.withAlpha(40), color: level.dark, fontSize: 16),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _levelText(r, level),
                            style: AppText.body(18,
                                weight: FontWeight.w800,
                                color: r.level(level.key).passed && r.rules.lockLevels
                                    ? AppColors.greenDark
                                    : (r.level(level.key).tries == 0 ? AppColors.muted : AppColors.ink)),
                          ),
                        ),
                        if (r.level(level.key).tries > 0)
                          Text('${r.level(level.key).tries} ${r.level(level.key).tries == 1 ? 'try' : 'tries'}',
                              style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
            if (r.quests != null) _QuestSummary(board: r.quests!),
            if (r.review.any((w) => !w.isNew) || r.badges.isNotEmpty)
              AdminCard(
                emoji: '✨',
                color: AppColors.purpleLight,
                title: 'Smart Review & badges',
                children: [
                  if (r.review.any((w) => !w.isNew)) ...[
                    Text('Needs practice (picked by Smart Review):', style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final w in r.review.where((w) => !w.isNew))
                          Pill('${w.pangasinan} · ${w.reason.toLowerCase()}', background: AppColors.purpleLight, color: AppColors.purpleDark, fontSize: 15),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (r.badges.isNotEmpty) BadgeGrid(badges: r.badges, compact: true),
                ],
              ),
          ],
          end: [
            BigButton(
              label: 'Download report',
              icon: Icons.download_rounded,
              onPressed: () => downloadReport(context, studentId: widget.studentId),
              color: Colors.white,
              edge: AppColors.line,
              height: 62,
              fontSize: 22,
            ),
            AdminCard(
              emoji: '🛠️',
              color: AppColors.orangeLight,
              title: 'Manage this student',
              children: [
                Text('Changes happen right away.', style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w600)),
                const SizedBox(height: 16),
                BigButton(
                  label: 'Unlock everything',
                  icon: Icons.lock_open_rounded,
                  onPressed: _busy ? null : _grantAll,
                  color: AppColors.green, textColor: Colors.white,
                  height: 64, fontSize: narrow ? 19 : 23,
                ),
                const SizedBox(height: 12),
                BigButton(
                  label: 'Restore normal locks',
                  icon: Icons.lock_outline_rounded,
                  onPressed: _busy ? null : _revokeAll,
                  height: 60, fontSize: narrow ? 18 : 21,
                ),
                const SizedBox(height: 18),
                BigButton(
                  label: 'Reset progress',
                  icon: Icons.restart_alt_rounded,
                  onPressed: _busy ? null : _reset,
                  color: AppColors.orange,
                  edge: AppColors.orangeDark,
                  textColor: Colors.white,
                  height: 68,
                  fontSize: narrow ? 22 : 26,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: BigButton(
                        label: 'Rename',
                        icon: Icons.edit_rounded,
                        onPressed: _busy ? null : _rename,
                        height: 64,
                        fontSize: narrow ? 20 : 24,
                      ),
                    ),
                    if (d.tabletLinked) ...[
                      const SizedBox(width: 14),
                      Expanded(
                        child: BigButton(
                          label: narrow ? 'Unlink' : 'Unlink tablet',
                          icon: Icons.tablet_android_rounded,
                          onPressed: _busy ? null : _unlink,
                          color: AppColors.teal,
                          edge: AppColors.tealDark,
                          textColor: Colors.white,
                          height: 64,
                          fontSize: narrow ? 20 : 24,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                BigButton(
                  label: 'Delete student',
                  icon: Icons.delete_rounded,
                  onPressed: _busy ? null : _delete,
                  color: AppColors.red,
                  edge: AppColors.redDark,
                  textColor: Colors.white,
                  height: 68,
                  fontSize: narrow ? 22 : 26,
                ),
              ],
            ),
            AdminCard(
              emoji: '📝',
              color: AppColors.cream,
              title: 'Saved answers',
              trailing: Pill('${d.answers.length}', background: AppColors.soft, color: AppColors.muted, fontSize: 16),
              children: [
                if (d.answers.isEmpty)
                  Text('No answers saved yet.', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600))
                else ...[
                  for (final a in answers) AnswerLine(answer: a),
                  if (d.answers.length > 10) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SmallButton(
                        label: _showAllAnswers ? 'Show fewer' : 'Show all ${d.answers.length}',
                        icon: _showAllAnswers ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        onPressed: () => setState(() => _showAllAnswers = !_showAllAnswers),
                      ),
                    ),
                  ],
                ],
              ],
            ),
            AdminCard(
              emoji: '📚',
              color: AppColors.cream,
              title: 'Words by topic',
              children: [
                if (r.rules.lockLevels)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Locked levels are on: ✓ = every word card seen (opens the next topic), 🔒 = not open yet.',
                        style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
                  ),
                for (var i = 0; i < r.topics.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        SizedBox(
                          width: narrow ? 96 : 160,
                          child: Text(
                            '${r.rules.lockLevels && !r.topics[i].unlocked ? '🔒 ' : (r.topics[i].finished ? '✓ ' : '')}${r.topics[i].name}',
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(18,
                                weight: FontWeight.w800, color: r.rules.lockLevels && !r.topics[i].unlocked ? AppColors.muted : AppColors.ink),
                          ),
                        ),
                        Expanded(
                          child: ProgressTrack(
                            value: r.topics[i].total == 0 ? 0 : r.topics[i].learned / r.topics[i].total,
                            color: AppColors.topicBars[i % AppColors.topicBars.length],
                            height: 14,
                            semanticsLabel: '${r.topics[i].name}: ${r.topics[i].learned} of ${r.topics[i].total} words',
                          ),
                        ),
                        SizedBox(
                          width: 56,
                          child: Text('${r.topics[i].learned}/${r.topics[i].total}',
                              textAlign: TextAlign.right, style: AppText.body(17, color: AppColors.muted, weight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _info(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700))),
          ],
        ),
      );

  Widget _scoreRow(IconData icon, Color color, String label, ActivityProgress a) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            IconCircle(size: 40, background: color, icon: icon),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: AppText.display(22))),
            Text('${a.correct} right', style: AppText.body(18, weight: FontWeight.w800)),
            Text('  of ${a.tries}', style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
          ],
        ),
      );
}

/// "Best 4 of 5 · 80% ✓ passed", "🔒 Locked: needs Easy", "Not tried yet".
String _levelText(ProgressReport r, QuizLevel level) {
  final l = r.level(level.key);
  if (l.tries == 0) {
    return r.rules.lockLevels && !l.unlocked ? '🔒 Locked: needs ${l.needs ?? 'the level before'}' : 'Not tried yet';
  }
  final pct = l.bestPercent == null ? '' : ' · ${l.bestPercent}%';
  final passed = r.rules.lockLevels && l.passed ? '  ✓ passed' : '';
  return 'Best ${l.bestCorrect} of ${level.questions}$pct$passed';
}

/// Today's and this week's quests of one student.
class _QuestSummary extends StatelessWidget {
  const _QuestSummary({required this.board});

  final QuestBoard board;

  @override
  Widget build(BuildContext context) {
    final b = board;
    Widget setView(String title, QuestSet set) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: AppText.body(18, weight: FontWeight.w800))),
                  Pill(set.done ? 'All done ✓' : '${set.doneCount} / ${set.quests.length}',
                      background: set.done ? AppColors.greenLight : AppColors.soft, color: set.done ? AppColors.greenDark : AppColors.muted, fontSize: 15),
                ],
              ),
              const SizedBox(height: 6),
              for (final q in set.quests)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(width: 34, child: Text(q.emoji, style: const TextStyle(fontSize: 20))),
                      Expanded(
                        child: Text(q.title,
                            style: AppText.body(16, color: q.done ? AppColors.greenDark : AppColors.ink, weight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(q.done ? '✓' : '${q.progress}/${q.goal}', style: AppText.body(16, color: q.done ? AppColors.greenDark : AppColors.muted, weight: FontWeight.w800)),
                    ],
                  ),
                ),
            ],
          ),
        );
    return AdminCard(
      emoji: '🗓️',
      color: AppColors.orangeLight,
      title: 'Quests',
      trailing: b.streak > 0 ? Pill('🔥 ${b.streak} ${b.streak == 1 ? 'day' : 'days'}', background: AppColors.orangeLight, color: AppColors.orangeDark, fontSize: 15) : null,
      children: [
        setView('Today', b.daily),
        setView('This week', b.weekly),
        Text('Finished all quests on ${b.dailySets} ${b.dailySets == 1 ? 'day' : 'days'} and in ${b.weeklySets} ${b.weeklySets == 1 ? 'week' : 'weeks'}.',
            style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
      ],
    );
  }
}
