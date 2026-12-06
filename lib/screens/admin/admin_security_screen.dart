import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

/// Security: open dashboards, wrong secret key warnings, the activity log of
/// everything admins changed, and "close all other dashboards".
class AdminSecurityScreen extends StatefulWidget {
  const AdminSecurityScreen({super.key});

  @override
  State<AdminSecurityScreen> createState() => _AdminSecurityScreenState();
}

class _AdminSecurityScreenState extends State<AdminSecurityScreen> {
  SecurityReport? _data;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Services.api.activityLog();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  Future<void> _signOutOthers() async {
    final ok = await confirmAction(
      context,
      title: 'Close other dashboards?',
      message: 'Every other open Teacher Dashboard (on other tablets and computers) closes. '
          'They need their teacher name and secret key again. Yours stays open.',
      confirmLabel: 'Close them',
      emoji: '🔒',
    );
    if (!ok) return;
    try {
      final n = await Services.api.signOutOthers();
      if (mounted) showAdminMessage(context, '$n other ${n == 1 ? 'dashboard' : 'dashboards'} closed.');
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      if (_error != null) return AdminErrorPage(title: 'Security', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Security');
    }
    return IgiyaPage(
      children: [
        TopBar(
          title: 'Security',
          trailing: RoundIconButton(icon: Icons.refresh_rounded, tooltip: 'Refresh', size: 52, color: AppColors.teal, onPressed: _load),
        ),
        TileGrid(
          columns: 3,
          children: [
            StatTile(emoji: '🔓', background: AppColors.tealLight, label: 'Open dashboards', value: '${d.openDashboards}'),
            StatTile(
              emoji: '⚠️',
              background: AppColors.redLight,
              label: 'Wrong secret keys (15 min)',
              value: '${d.devicesWithWrongKeys}',
              suffix: d.devicesWithWrongKeys == 1 ? ' device' : ' devices',
            ),
            StatTile(emoji: '📋', background: AppColors.cream, label: 'Changes logged', value: '${d.log.length}'),
          ],
        ),
        // Portrait: one column. Sideways or on a computer: the safety tips on the left, the log on the right.
        AdminColumns(
          start: [
            AdminCard(
              emoji: '🔐',
              color: AppColors.purpleLight,
              title: 'How iGiya stays safe',
              children: [
                for (final tip in [
                  'The dashboard closes by itself after ${d.idleMinutes} minutes without use, and the app locks it after 10 minutes without a tap.',
                  'A teacher name always asks for a secret key, and 5 wrong keys lock that device out for 15 minutes.',
                  'Each name works on one tablet only, and progress needs that tablet’s secret login code.',
                  'The server address and teacher tools are only here, not in the students’ Settings.',
                  'Deleting a student needs their name typed first, and every change is written in the log below.',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check_circle_rounded, color: AppColors.purple, size: 22)),
                        const SizedBox(width: 10),
                        Expanded(child: Text(tip, style: AppText.body(17, weight: FontWeight.w600))),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                BigButton(
                  label: 'Close other dashboards',
                  icon: Icons.lock_rounded,
                  onPressed: _signOutOthers,
                  color: AppColors.purple,
                  edge: AppColors.purpleDark,
                  textColor: Colors.white,
                  height: 62,
                  fontSize: 22,
                ),
              ],
            ),
          ],
          end: [
            AdminCard(
              emoji: '📋',
              color: AppColors.cream,
              title: 'Activity log',
              children: [
                if (d.log.isEmpty)
                  Text('Nothing yet.', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600))
                else
                  for (final e in d.log.take(60))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(e.label, style: AppText.body(17, weight: FontWeight.w800))),
                              Text(shortDateTime(e.at), style: AppText.body(13, color: AppColors.muted, weight: FontWeight.w600)),
                            ],
                          ),
                          Text(
                            [e.admin, if (e.details != null && e.details!.isNotEmpty) e.details!, if (e.ip != null) 'from ${e.ip}'].join('  ·  '),
                            style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600),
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
}
