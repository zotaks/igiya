import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/admin_models.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/avatar_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/responsive.dart';
import '../login_screen.dart';

// Shared pieces for the Admin Dashboard screens. They use the same look as the
// rest of iGiya: cream page, white rounded cards with a soft bottom edge,
// Fredoka titles, round colored icons and chunky buttons.

/// Shows an error from an admin request. If the admin session has ended
/// (wrong or expired token), goes back to the Start page.
bool _leaving = false;

Future<void> showAdminError(BuildContext context, Object error) async {
  if (!context.mounted) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  if (error is AdminSessionEnded) {
    if (_leaving) return; // another request already went back to the Start page
    _leaving = true;
    await Services.session.logoutAdmin();
    navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    messenger.showSnackBar(_snack(error.message, AppColors.redDark));
    Future.delayed(const Duration(seconds: 2), () => _leaving = false);
    return;
  }
  messenger.showSnackBar(_snack('$error', AppColors.redDark));
}

/// Downloads a CSV report (opens in Excel): the whole class, or one student,
/// or (with [wordList]) every word in iGiya.
/// The link works once and only for 2 minutes, and opens in the browser.
Future<void> downloadReport(BuildContext context, {int? studentId, bool wordList = false}) async {
  try {
    final url = await Services.api.exportUrl(studentId: studentId, wordList: wordList);
    // On the web the file downloads in place (the page stays open); on a tablet it opens the browser.
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication, webOnlyWindowName: kIsWeb ? '_self' : null);
    if (!context.mounted) return;
    showAdminMessage(
        context, ok ? 'The ${wordList ? 'word list' : 'report'} is downloading (CSV, opens in Excel).' : 'Could not open the download.');
  } catch (e) {
    if (context.mounted) await showAdminError(context, e);
  }
}

/// Recording Studio (igiya/record/teacher.html on this server): links for a native speaker who records from far
/// away, and moving recordings between an online copy and this one. It needs a browser (the link must be https://
/// for her phone's microphone: see docs/RECORDING_STUDIO.md).
Future<void> openRecordingStudio(BuildContext context) async {
  final url = '${Services.session.serverRoot}/record/teacher.html';
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication, webOnlyWindowName: kIsWeb ? '_blank' : null);
  if (context.mounted && !ok) showAdminMessage(context, 'Open $url in a browser.');
}

void showAdminMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(_snack(message, AppColors.tealDark));
}

/// The gap IgiyaPage puts between its parts (for columns inside a SplitView).
double adminGap(BuildContext context) => context.isNarrow || context.isShort ? 16 : 24;

/// Two columns side by side on a wide screen (tablet sideways, computer), one stacked
/// column in portrait: [start] above [end].
class AdminColumns extends StatelessWidget {
  const AdminColumns({super.key, required this.start, required this.end, this.startFlex = 1, this.endFlex = 1});

  final List<Widget> start;
  final List<Widget> end;
  final int startFlex;
  final int endFlex;

  @override
  Widget build(BuildContext context) {
    final gap = adminGap(context);
    return SplitView(
      startFlex: startFlex,
      endFlex: endFlex,
      spacing: gap,
      start: GapColumn(gap: gap, children: start),
      end: GapColumn(gap: gap, children: end),
    );
  }
}

SnackBar _snack(String text, Color color) => SnackBar(
      content: Text(text, style: AppText.body(17, color: Colors.white)),
      backgroundColor: color,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    );

/// Rounded white dialog in the iGiya style.
class AdminDialog extends StatelessWidget {
  const AdminDialog({super.key, required this.emoji, required this.color, required this.title, required this.child, required this.actions});

  final String emoji;
  final Color color;
  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return Dialog(
      backgroundColor: AppColors.card,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(narrow ? 20 : 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconCircle(size: 52, background: color, emoji: emoji),
                  const SizedBox(width: 14),
                  Expanded(child: Text(title, style: AppText.display(narrow ? 24 : 28))),
                ],
              ),
              const SizedBox(height: 16),
              child,
              const SizedBox(height: 22),
              Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chunky "Cancel" button for dialogs.
Widget cancelButton(BuildContext context, {String label = 'Cancel', VoidCallback? onPressed}) => BigButton(
      label: label,
      onPressed: onPressed ?? () => Navigator.pop(context),
      height: 58,
      fontSize: 20,
      color: AppColors.soft,
      edge: AppColors.line,
    );

/// Yes/No dialog. Returns true when the admin confirms.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = true,
  String emoji = '⚠️',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AdminDialog(
      emoji: emoji,
      color: danger ? AppColors.redLight : AppColors.tealLight,
      title: title,
      actions: [
        cancelButton(ctx, onPressed: () => Navigator.pop(ctx, false)),
        BigButton(
          label: confirmLabel,
          onPressed: () => Navigator.pop(ctx, true),
          height: 58,
          fontSize: 20,
          color: danger ? AppColors.red : AppColors.teal,
          edge: danger ? AppColors.redDark : AppColors.tealDark,
          textColor: Colors.white,
        ),
      ],
      child: Text(message, style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600)),
    ),
  );
  return ok == true;
}

/// Dangerous action: the admin must type [mustType] (e.g. the student's name)
/// before the red button works. Returns true when confirmed.
Future<bool> confirmByTyping(
  BuildContext context, {
  required String title,
  required String message,
  required String mustType,
  required String confirmLabel,
  String emoji = '🗑️',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _TypeToConfirmDialog(title: title, message: message, mustType: mustType, confirmLabel: confirmLabel, emoji: emoji),
  );
  return ok == true;
}

class _TypeToConfirmDialog extends StatefulWidget {
  const _TypeToConfirmDialog({required this.title, required this.message, required this.mustType, required this.confirmLabel, required this.emoji});

  final String title;
  final String message;
  final String mustType;
  final String confirmLabel;
  final String emoji;

  @override
  State<_TypeToConfirmDialog> createState() => _TypeToConfirmDialogState();
}

class _TypeToConfirmDialogState extends State<_TypeToConfirmDialog> {
  final _ctrl = TextEditingController();

  String _norm(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  bool get _matches => _norm(_ctrl.text) == _norm(widget.mustType);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AdminDialog(
      emoji: widget.emoji,
      color: AppColors.redLight,
      title: widget.title,
      actions: [
        cancelButton(context, onPressed: () => Navigator.pop(context, false)),
        BigButton(
          label: widget.confirmLabel,
          onPressed: _matches ? () => Navigator.pop(context, true) : null,
          height: 58,
          fontSize: 20,
          color: AppColors.red,
          edge: AppColors.redDark,
          textColor: Colors.white,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message, style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600)),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'To be sure, type '),
              TextSpan(text: widget.mustType, style: TextStyle(color: AppColors.redDark, fontWeight: FontWeight.w800)),
              const TextSpan(text: ':'),
            ]),
            style: AppText.body(17, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          AdminField(controller: _ctrl, label: 'Type it here', autofocus: true, capitalize: false, onChanged: (_) => setState(() {})),
        ],
      ),
    );
  }
}

/// One-field text dialog. Returns the text, or null when cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? helper,
  String confirmLabel = 'Save',
  String emoji = '✏️',
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _AskTextDialog(
        title: title,
        label: label,
        initial: initial,
        helper: helper,
        confirmLabel: confirmLabel,
        emoji: emoji,
      ),
    );

/// Owns its text controller, so it is disposed only after the closing
/// animation (disposing it right after showDialog returns breaks the TextField).
class _AskTextDialog extends StatefulWidget {
  const _AskTextDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.helper,
    required this.confirmLabel,
    required this.emoji,
  });

  final String title;
  final String label;
  final String initial;
  final String? helper;
  final String confirmLabel;
  final String emoji;

  @override
  State<_AskTextDialog> createState() => _AskTextDialogState();
}

class _AskTextDialogState extends State<_AskTextDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdminDialog(
        emoji: widget.emoji,
        color: AppColors.cream,
        title: widget.title,
        actions: [
          cancelButton(context),
          BigButton(
            label: widget.confirmLabel,
            onPressed: () => Navigator.pop(context, _ctrl.text),
            height: 58,
            fontSize: 20,
            color: AppColors.teal,
            edge: AppColors.tealDark,
            textColor: Colors.white,
          ),
        ],
        child: AdminField(
          controller: _ctrl,
          label: widget.label,
          helper: widget.helper,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      );
}

/// Text box in the iGiya style (cream field, rounded, thick border).
class AdminField extends StatelessWidget {
  const AdminField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.autofocus = false,
    this.obscure = false,
    this.onSubmitted,
    this.onChanged,
    this.prefixIcon,
    this.suffix,
    this.capitalize = true,
  });

  final TextEditingController? controller;
  final String label;
  final String? helper;
  final bool autofocus;
  final bool obscure;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final IconData? prefixIcon;
  final Widget? suffix;
  final bool capitalize;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: c, width: 3));
    return TextField(
      controller: controller,
      autofocus: autofocus,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: !obscure,
      textCapitalization: capitalize ? TextCapitalization.words : TextCapitalization.none,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      style: AppText.body(20),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppText.body(17, color: AppColors.muted, weight: FontWeight.w600),
        helperText: helper,
        helperMaxLines: 3,
        helperStyle: AppText.body(14, color: AppColors.muted, weight: FontWeight.w600),
        filled: true,
        fillColor: AppColors.field,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, color: AppColors.aqua, size: 28),
        suffixIcon: suffix,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        enabledBorder: border(AppColors.line),
        focusedBorder: border(AppColors.teal),
        border: border(AppColors.line),
      ),
    );
  }
}

/// White card with a round emoji icon and a big title (same as Settings).
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.emoji, required this.color, required this.title, required this.children, this.trailing});

  final String emoji;
  final Color color;
  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return IgiyaCard(
      padding: EdgeInsets.all(narrow ? 18 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconCircle(size: narrow ? 46 : 56, background: color, emoji: emoji),
              const SizedBox(width: 14),
              Expanded(child: Text(title, style: AppText.display(narrow ? 24 : 30))),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// Small white stadium button with an icon (same as Settings).
class SmallButton extends StatelessWidget {
  const SmallButton({super.key, required this.label, required this.icon, required this.onPressed, Color? color}) : _color = color;

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? _color;
  Color get color => _color ?? AppColors.tealDark;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed == null
          ? null
          : () {
              AppLook.tap();
              onPressed!();
            },
      icon: Icon(icon, size: 20),
      label: Text(label, style: AppText.body(16, weight: FontWeight.w800)),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        backgroundColor: AppColors.card,
        side: BorderSide(color: AppColors.line, width: 2),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}

/// Stat tile: emoji circle, label and a big number (like My Progress).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.emoji, required this.background, required this.label, required this.value, this.suffix = '', this.highlight});

  final String emoji;
  final Color background;
  final String label;
  final String value;
  final String suffix;

  /// When set, the tile is filled with this color (e.g. green for "online now").
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final on = highlight != null;
    return IgiyaCard(
      padding: const EdgeInsets.all(16),
      color: highlight ?? AppColors.card,
      edge: on ? AppColors.greenDark : AppColors.line,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconCircle(size: 42, background: on ? Colors.white : background, emoji: emoji),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    maxLines: 2,
                    style: AppText.body(15, color: on ? Colors.white : AppColors.muted, weight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: value, style: AppText.display(36, color: on ? Colors.white : AppColors.ink)),
              TextSpan(text: suffix, style: AppText.display(22, color: on ? Colors.white : AppColors.muted)),
            ])),
          ),
        ],
      ),
    );
  }
}

/// Lays out tiles in equal columns that wrap (no fixed heights, so big text never overflows).
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.columns = 3, this.narrowColumns = 2, this.spacing = 18});

  final List<Widget> children;
  final int columns;
  final int narrowColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth < 480 ? narrowColumns : columns;
      // Rounded down so rounding errors never push the last tile to a new row.
      final w = ((c.maxWidth - spacing * (n - 1)) / n).floorToDouble();
      return Wrap(
        spacing: spacing,
        runSpacing: spacing + 6, // room for the cards' bottom edge
        children: [for (final child in children) SizedBox(width: w, child: child)],
      );
    });
  }
}

/// Green dot = online now, grey = not.
class OnlineDot extends StatelessWidget {
  const OnlineDot({super.key, required this.online, this.size = 14});

  final bool online;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: online ? 'online now' : 'offline',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: online ? const Color(0xFF2ECC71) : const Color(0xFFC9C3B4),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
      );
}

/// The learner's own avatar (or a round letter until they make one) with an online dot.
class StudentAvatar extends StatelessWidget {
  const StudentAvatar({super.key, required this.name, required this.online, this.size = 56, this.avatar, this.showDot = true});

  final String name;
  final bool online;
  final double size;
  final Avatar? avatar;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    final a = avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (a != null)
          AvatarView(avatar: a, size: size, semanticLabel: '$name’s avatar')
        else
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.tealLight, shape: BoxShape.circle),
            child: Text(letter, style: AppText.display(size * 0.46, color: AppColors.tealDark)),
          ),
        if (showDot) Positioned(right: -1, bottom: -1, child: OnlineDot(online: online, size: size * 0.32)),
      ],
    );
  }
}

/// Loading / error states in the iGiya style.
class AdminLoading extends StatelessWidget {
  const AdminLoading({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => IgiyaPage(children: [
        TopBar(title: title),
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: AppColors.teal))),
      ]);
}

class AdminErrorPage extends StatelessWidget {
  const AdminErrorPage({super.key, required this.title, required this.error, required this.onRetry});

  final String title;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => IgiyaPage(children: [
        TopBar(title: title),
        IgiyaCard(child: Text('$error', style: AppText.body(19, color: AppColors.redDark))),
        BigButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry),
      ]);
}

/// One saved answer: ✓/✗, word, activity, time.
class AnswerLine extends StatelessWidget {
  const AnswerLine({super.key, required this.answer, this.showStudent = false});

  final AnswerRow answer;
  final bool showStudent;

  @override
  Widget build(BuildContext context) {
    final a = answer;
    final graded = a.activity != Activity.learnWords;
    final what = activityNames[a.activity] ?? a.activity;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          IconCircle(
            size: 34,
            background: !graded ? AppColors.soft : (a.isCorrect ? AppColors.green : AppColors.orange),
            icon: !graded ? Icons.visibility_rounded : (a.isCorrect ? Icons.check_rounded : Icons.close_rounded),
            iconColor: !graded ? AppColors.muted : Colors.white,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                if (showStudent && a.studentName != null)
                  TextSpan(text: '${a.studentName} · ', style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: a.word, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.tealDark)),
                if (!showStudent && a.english != null) TextSpan(text: ' (${a.english})'),
                TextSpan(text: '  ·  $what${a.difficulty != null ? ' ${a.difficulty}' : ''}'),
                if (!showStudent && a.answerGiven != null && a.answerGiven!.isNotEmpty) TextSpan(text: '  ·  “${a.answerGiven}”'),
              ]),
              style: AppText.body(16, color: AppColors.ink, weight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Text(shortDateTime(a.at), style: AppText.body(13, color: AppColors.muted, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
