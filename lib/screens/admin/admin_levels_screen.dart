import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

/// Levels & quests: the class rules for every learner.
///   * Locked levels on/off: quizzes open Easy → Medium → Hard (pass the level
///     before), Learn Words topics open in order (every card of the topic before seen).
///   * Passing rate: % of a quiz that must be right to pass it.
///   * The daily and weekly quests the app picks from (read only).
/// Saved on the server, so it works on every tablet and students can't change it.
class AdminLevelsScreen extends StatefulWidget {
  const AdminLevelsScreen({super.key});

  @override
  State<AdminLevelsScreen> createState() => _AdminLevelsScreenState();
}

class _AdminLevelsScreenState extends State<AdminLevelsScreen> {
  LevelSettings? _settings;
  Object? _error;
  bool _lock = true;
  int _rate = 70;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await Services.api.adminSettings();
      if (!mounted) return;
      setState(() {
        _settings = s;
        _lock = s.rules.lockLevels;
        _rate = s.rules.passRate;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  bool get _changed => _settings != null && (_lock != _settings!.rules.lockLevels || _rate != _settings!.rules.passRate);

  Future<void> _save() async {
    final s = _settings;
    if (s == null || _saving) return;
    if (_lock && !s.rules.lockLevels) {
      final ok = await confirmAction(
        context,
        title: 'Turn on locked levels?',
        message: 'Learners must pass each quiz level with $_rate% and see every card of a topic to open the next one. '
            'Levels and topics they already played stay open.',
        confirmLabel: 'Turn on',
        danger: false,
        emoji: '🔒',
      );
      if (!ok) return;
    }
    setState(() => _saving = true);
    try {
      final rules = await Services.api.saveAdminSettings(lockLevels: _lock, passRate: _rate);
      if (!mounted) return;
      setState(() {
        _settings = LevelSettings(rules: rules, quizQuestions: s.quizQuestions, dailyQuests: s.dailyQuests, weeklyQuests: s.weeklyQuests);
        _lock = rules.lockLevels;
        _rate = rules.passRate;
      });
      showAdminMessage(context, 'Saved. Tablets get the new rules the next time they connect.');
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    if (s == null) {
      if (_error != null) return AdminErrorPage(title: 'Levels & quests', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Levels & quests');
    }
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return IgiyaPage(
      children: [
        TopBar(
          title: 'Levels & quests',
          trailing: Pill.counter(_lock ? 'Locked · $_rate%' : 'All open', icon: _lock ? Icons.lock_rounded : Icons.lock_open_rounded, iconColor: AppColors.purple),
        ),
        const GiyaGuide(
          boldLead: 'Step by step!',
          message: 'Choose how learners move up. Every tablet follows these rules.',
        ),
        // Portrait: one column. Sideways or on a computer: the rules on the left, the quests on the right.
        AdminColumns(
          start: [
            AdminCard(
              emoji: '🔒',
              color: AppColors.purpleLight,
              title: 'Locked levels',
              trailing: Switch(
                value: _lock,
                activeTrackColor: AppColors.purple,
                onChanged: _saving ? null : (v) => setState(() => _lock = v),
              ),
              children: [
                Text(
                  _lock ? 'On: learners open levels one at a time.' : 'Off: every level and topic is open.',
                  style: AppText.body(19, color: _lock ? AppColors.purpleDark : AppColors.muted, weight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                for (final tip in [
                  'Quizzes: Medium opens after Easy is passed, Hard after Medium.',
                  'Learn Words: each topic opens after every word card in the topic before is seen.',
                  'Activities and quizzes use words from the open topics.',
                  'A level or topic a learner already played stays open.',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Icon(Icons.check_circle_rounded, size: 20, color: _lock ? AppColors.purple : AppColors.hint),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(tip, style: AppText.body(16, color: _lock ? AppColors.ink : AppColors.muted, weight: FontWeight.w600))),
                      ],
                    ),
                  ),
              ],
            ),
            AdminCard(
              emoji: '🏁',
              color: AppColors.greenLight,
              title: 'Passing rate',
              trailing: Text('$_rate%', style: AppText.display(narrow ? 30 : 36, color: AppColors.greenDark)),
              children: [
                Row(
                  children: [
                    RoundIconButton(
                      icon: Icons.remove_rounded,
                      tooltip: 'Lower',
                      size: 46,
                      color: AppColors.greenDark,
                      onPressed: _saving || _rate <= 50 ? null : () => setState(() => _rate = (_rate - 5).clamp(50, 100)),
                    ),
                    Expanded(
                      child: Slider(
                        value: _rate.toDouble(),
                        min: 50,
                        max: 100,
                        divisions: 10,
                        label: '$_rate%',
                        activeColor: AppColors.green,
                        onChanged: _saving ? null : (v) => setState(() => _rate = v.round()),
                      ),
                    ),
                    RoundIconButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Higher',
                      size: 46,
                      color: AppColors.greenDark,
                      onPressed: _saving || _rate >= 100 ? null : () => setState(() => _rate = (_rate + 5).clamp(50, 100)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('To pass a quiz a learner needs:', style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in s.quizQuestions.entries)
                      Pill('${_label(e.key)}: ${_needed(e.value, _rate)} of ${e.value}', background: AppColors.greenLight, color: AppColors.greenDark, fontSize: 15),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Questions left when the time runs out count as wrong. The Weekly quest “Pass 2 quizzes” uses this rate too.',
                    style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600)),
              ],
            ),
            BigButton(
              label: _saving ? 'Saving…' : (_changed ? 'Save' : 'Saved'),
              icon: _changed ? Icons.save_rounded : Icons.check_rounded,
              onPressed: _changed && !_saving ? _save : null,
              color: AppColors.purple,
              edge: AppColors.purpleDark,
              textColor: Colors.white,
              height: 68,
            ),
            if (s.rules.updatedBy != null)
              Text('Last changed by ${s.rules.updatedBy}${s.rules.updatedAt != null ? ', ${shortDateTime(s.rules.updatedAt)}' : ''}.',
                  textAlign: TextAlign.center, style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600)),
          ],
          end: [
            AdminCard(
              emoji: '🎯',
              color: AppColors.orangeLight,
              title: 'Quests',
              children: [
                Text(
                  'Every day the app gives each learner 4 daily quests, and every week (Monday to Sunday) 4 weekly quests, '
                  'all of different kinds, picked from the lists below for each learner, and never the same kinds as the day '
                  '(or week) before. Finishing all of them earns quest badges: '
                  '🎯 Quest starter, 🗓️ Quest hero (7 days), 🏅 Weekly champion, 👑 Quest legend (4 weeks).',
                  style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                _pool('Daily quests (${s.dailyQuests.length})', s.dailyQuests),
                const SizedBox(height: 10),
                _pool('Weekly quests (${s.weeklyQuests.length})', s.weeklyQuests),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _pool(String title, List<QuestIdea> quests) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.body(18, weight: FontWeight.w800)),
          const SizedBox(height: 6),
          for (var i = 0; i < quests.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  SizedBox(width: 32, child: Text(quests[i].emoji, style: const TextStyle(fontSize: 19))),
                  Expanded(child: Text(quests[i].title, style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600))),
                ],
              ),
            ),
        ],
      );

  static String _label(String key) => key.isEmpty ? key : key[0].toUpperCase() + key.substring(1);

  /// Right answers needed out of [questions] at [rate]% (rounded up, like the server).
  static int _needed(int questions, int rate) {
    for (var right = 0; right <= questions; right++) {
      if ((100 * right / questions).round() >= rate) return right;
    }
    return questions;
  }
}

/// Short text for the dashboard menu card, e.g. "Locked · pass 70%".
String rulesSummary(ClassRules? r) => r == null ? 'Locked levels and quests' : (r.lockLevels ? 'Locked levels on · pass ${r.passRate}%' : 'All levels open · pass ${r.passRate}%');
