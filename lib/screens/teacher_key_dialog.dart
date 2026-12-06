import 'package:flutter/material.dart';

import '../models/admin_models.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'admin/admin_common.dart';

/// Step 2 of the teacher login. Shown when a teacher name is typed on the
/// Start page: asks for the secret key and checks it with the server.
/// Returns the dashboard session when the key is right, or null when cancelled.
Future<AdminSession?> askTeacherKey(BuildContext context, String teacherName) {
  return showDialog<AdminSession>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _TeacherKeyDialog(teacherName: teacherName),
  );
}

class _TeacherKeyDialog extends StatefulWidget {
  const _TeacherKeyDialog({required this.teacherName});

  final String teacherName;

  @override
  State<_TeacherKeyDialog> createState() => _TeacherKeyDialogState();
}

class _TeacherKeyDialogState extends State<_TeacherKeyDialog> {
  final _key = TextEditingController();
  bool _hide = true;
  bool _checking = false;
  bool _locked = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_checking || _locked) return;
    final key = _key.text;
    if (key.isEmpty) {
      setState(() => _error = 'Type your secret key.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final session = await Services.api.verifyTeacher(widget.teacherName, key);
      if (mounted) Navigator.pop(context, session);
    } on ApiException catch (e) {
      if (!mounted) return;
      _key.clear(); // never leave a wrong key on screen
      setState(() {
        _error = e.message;
        // Only the 15-minute lock-out disables "Open"; a 429 'too_many' is a 1-minute wait.
        _locked = e.code == 'locked';
      });
    } on OfflineException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminDialog(
      emoji: '🔑',
      color: AppColors.purpleLight,
      title: 'Teacher check',
      actions: [
        cancelButton(context, onPressed: _checking ? () {} : () => Navigator.pop(context)),
        BigButton(
          label: _checking ? 'Checking…' : 'Open',
          icon: Icons.lock_open_rounded,
          onPressed: _checking || _locked ? null : _verify,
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
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Hello, '),
              TextSpan(text: widget.teacherName, style: TextStyle(color: AppColors.purpleDark, fontWeight: FontWeight.w800)),
              const TextSpan(text: '! Type your secret key to open the Teacher Dashboard.'),
            ]),
            style: AppText.body(18, color: AppColors.ink, weight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          AdminField(
            controller: _key,
            label: 'Secret key',
            obscure: _hide,
            capitalize: false,
            autofocus: true,
            prefixIcon: Icons.key_rounded,
            onSubmitted: (_) => _verify(),
            suffix: IconButton(
              tooltip: _hide ? 'Show' : 'Hide',
              icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: AppColors.muted),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.redLight, borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  Icon(_locked ? Icons.lock_clock_rounded : Icons.warning_rounded, color: AppColors.red),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_error!, style: AppText.body(16, color: AppColors.redDark))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
