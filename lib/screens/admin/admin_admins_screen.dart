import 'package:flutter/material.dart';

import '../../models/admin_models.dart';
import '../../services/api_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

/// Who can open the dashboard. Each teacher has a teacher name (typed on the
/// Start page) and a secret key (asked next). Only a hash of the key is saved.
class AdminAdminsScreen extends StatefulWidget {
  const AdminAdminsScreen({super.key});

  @override
  State<AdminAdminsScreen> createState() => _AdminAdminsScreenState();
}

class _AdminAdminsScreenState extends State<AdminAdminsScreen> {
  List<AdminAccount>? _admins;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Services.api.admins();
      if (!mounted) return;
      setState(() {
        _admins = list;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  Future<void> _add() async {
    final added = await showDialog<bool>(context: context, builder: (_) => const _AddAdminDialog());
    if (added == true) {
      if (mounted) showAdminMessage(context, 'Teacher added. They type their teacher name on the Start page, then their secret key.');
      await _load();
    }
  }

  Future<void> _remove(AdminAccount a) async {
    final ok = await confirmAction(
      context,
      title: 'Remove ${a.label}?',
      message: 'Their teacher name and secret key will stop working, and their open dashboard will close.',
      confirmLabel: 'Remove',
      emoji: '🚫',
    );
    if (!ok || a.id == null) return;
    try {
      await Services.api.removeAdmin(a.id!);
      if (mounted) showAdminMessage(context, '${a.label} was removed.');
      await _load();
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    }
  }

  Future<void> _changeKey() async {
    final changed = await showDialog<bool>(context: context, builder: (_) => const _KeyDialog());
    if (changed == true && mounted) showAdminMessage(context, 'Your secret key was changed.');
  }

  @override
  Widget build(BuildContext context) {
    final admins = _admins;
    if (admins == null) {
      if (_error != null) return AdminErrorPage(title: 'Teachers', error: _error!, onRetry: _load);
      return const AdminLoading(title: 'Teachers');
    }
    final me = Services.session.admin?.label;
    return IgiyaPage(
      children: [
        TopBar(title: 'Teachers', trailing: Pill.counter('${admins.length}', icon: Icons.admin_panel_settings_rounded, iconColor: AppColors.purple)),
        const GiyaGuide(
          boldLead: 'Two steps!',
          message: 'A teacher types their teacher name on the Start page, then their secret key, and this dashboard opens.',
        ),
        // Portrait: one column. Sideways or on a computer: the tips on the left, the teachers on the right.
        AdminColumns(
          start: [
            AdminCard(
              emoji: '🔐',
              color: AppColors.purpleLight,
              title: 'Keep it secret',
              children: [
                for (final tip in const [
                  'Each teacher has their own name and secret key. Never share the key with students.',
                  'Use a key of at least 6 characters with letters, numbers and a symbol, like Giya@2026.',
                  '5 wrong keys lock that tablet out for 15 minutes. Close the dashboard when you’re done.',
                  'The main teacher’s name and key are set in config.php on the server.',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check_circle_rounded, color: AppColors.purple, size: 22)),
                        const SizedBox(width: 10),
                        Expanded(child: Text(tip, style: AppText.body(17, color: AppColors.ink, weight: FontWeight.w600))),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          end: [
            AdminCard(
              emoji: '🧑‍🏫',
              color: AppColors.tealLight,
              title: 'Teachers',
              children: [
                for (final a in admins)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        IconCircle(
                          size: 48,
                          background: a.builtIn ? AppColors.purple : AppColors.teal,
                          icon: a.builtIn ? Icons.shield_rounded : Icons.person_rounded,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.label + (a.label == me ? '  (you)' : ''), style: AppText.display(22), overflow: TextOverflow.ellipsis),
                              Text(a.builtIn ? 'Main teacher · set in config.php' : 'Added ${shortDateTime(a.created)}',
                                  style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600)),
                            ],
                          ),
                        ),
                        if (!a.builtIn && a.label != me)
                          RoundIconButton(icon: Icons.person_remove_rounded, tooltip: 'Remove', size: 46, color: AppColors.red, onPressed: () => _remove(a)),
                      ],
                    ),
                  ),
              ],
            ),
            if (!admins.any((a) => a.builtIn && a.label == me))
              BigButton(
                label: 'Change my secret key',
                icon: Icons.key_rounded,
                onPressed: _changeKey,
                height: 64,
                fontSize: 24,
              ),
            BigButton(
              label: 'Add a teacher',
              icon: Icons.person_add_rounded,
              onPressed: _add,
              color: AppColors.purple,
              edge: AppColors.purpleDark,
              textColor: Colors.white,
              height: 68,
            ),
          ],
        ),
      ],
    );
  }
}

class _AddAdminDialog extends StatefulWidget {
  const _AddAdminDialog();

  @override
  State<_AddAdminDialog> createState() => _AddAdminDialogState();
}

class _AddAdminDialogState extends State<_AddAdminDialog> {
  final _label = TextEditingController();
  final _key = TextEditingController();
  final _again = TextEditingController();
  bool _hide = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _key.dispose();
    _again.dispose();
    super.dispose();
  }

  /// Same rules as the server.
  String? _check() {
    final name = _label.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.length < 2) return 'Type the teacher name (at least 2 letters).';
    if (name.length > 40) return 'The teacher name can have 40 letters at most.';
    if (RegExp(r'[^\p{L} ]', unicode: true).hasMatch(name)) return 'The teacher name can only have letters and spaces (it’s typed on the Start page).';
    return passkeyProblem(_key.text, _again.text);
  }

  Future<void> _save() async {
    final problem = _check();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Services.api.addAdmin(_label.text.trim(), _key.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (e is AdminSessionEnded) {
        await showAdminError(context, e);
        return;
      }
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminDialog(
      emoji: '➕',
      color: AppColors.purpleLight,
      title: 'Add a teacher',
      actions: [
        cancelButton(context, onPressed: _saving ? () {} : () => Navigator.pop(context, false)),
        BigButton(
          label: _saving ? 'Saving…' : 'Add',
          onPressed: _saving ? null : _save,
          height: 58,
          fontSize: 20,
          color: AppColors.purple,
          edge: AppColors.purpleDark,
          textColor: Colors.white,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminField(controller: _label, label: 'Teacher name', helper: 'Typed on the Start page. Letters and spaces, e.g. Teacher Ana'),
          const SizedBox(height: 12),
          ..._keyFields(_key, _again, _hide, () => setState(() => _hide = !_hide), _save),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: AppText.body(16, color: AppColors.redDark)),
          ],
        ],
      ),
    );
  }
}

/// Change the signed-in teacher's own secret key.
class _KeyDialog extends StatefulWidget {
  const _KeyDialog();

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  final _key = TextEditingController();
  final _again = TextEditingController();
  bool _hide = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final problem = passkeyProblem(_key.text, _again.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Services.api.changePasskey(_key.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (e is AdminSessionEnded) {
        await showAdminError(context, e);
        return;
      }
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminDialog(
      emoji: '🔑',
      color: AppColors.cream,
      title: 'Change my secret key',
      actions: [
        cancelButton(context, onPressed: _saving ? () {} : () => Navigator.pop(context, false)),
        BigButton(
          label: _saving ? 'Saving…' : 'Save',
          onPressed: _saving ? null : _save,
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
          ..._keyFields(_key, _again, _hide, () => setState(() => _hide = !_hide), _save),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: AppText.body(16, color: AppColors.redDark)),
          ],
        ],
      ),
    );
  }
}

/// Same rules as the server: 6 to 64 characters, typed twice the same.
String? passkeyProblem(String key, String again) {
  if (key.length < 6) return 'The secret key needs at least 6 characters.';
  if (key.length > 64) return 'The secret key can have 64 characters at most.';
  if (key != again) return 'The two secret keys don’t match.';
  return null;
}

List<Widget> _keyFields(TextEditingController key, TextEditingController again, bool hide, VoidCallback toggle, VoidCallback submit) => [
      AdminField(
        controller: key,
        label: 'Secret key',
        helper: 'At least 6 characters: letters, numbers and a symbol, e.g. Giya@2026',
        obscure: hide,
        capitalize: false,
        prefixIcon: Icons.key_rounded,
        suffix: IconButton(
          tooltip: hide ? 'Show' : 'Hide',
          icon: Icon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: AppColors.muted),
          onPressed: toggle,
        ),
      ),
      const SizedBox(height: 12),
      AdminField(controller: again, label: 'Type the secret key again', obscure: hide, capitalize: false, onSubmitted: (_) => submit()),
    ];
