import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

/// "This tablet": the teacher-only tools that used to be in Settings.
/// Server address, unsent answers and reloading the word list.
/// Students can't see this: it is only inside the Admin Dashboard.
class AdminTabletScreen extends StatefulWidget {
  const AdminTabletScreen({super.key});

  @override
  State<AdminTabletScreen> createState() => _AdminTabletScreenState();
}

class _AdminTabletScreenState extends State<AdminTabletScreen> {
  bool _sending = false;
  bool _reloading = false;
  String? _message;

  Future<void> _sendNow() async {
    setState(() {
      _sending = true;
      _message = null;
    });
    final sent = await Services.api.syncPending();
    final left = Services.session.pendingResults.length;
    if (!mounted) return;
    setState(() {
      _sending = false;
      _message = left == 0 ? 'Sent $sent answers.' : 'Sent $sent. $left still waiting (no connection).';
    });
  }

  Future<void> _reloadWords() async {
    setState(() {
      _reloading = true;
      _message = null;
    });
    try {
      await Services.words.load(force: true);
      _message = Services.words.usingOfflineCopy
          ? 'No connection, so the words saved in the app are used.'
          : 'Got ${Services.words.words.length} words from the server.';
    } catch (e) {
      _message = 'Could not load the words: $e';
    }
    if (mounted) setState(() => _reloading = false);
  }

  @override
  Widget build(BuildContext context) {
    final pending = Services.session.pendingResults.length;
    return IgiyaPage(
      children: [
        const TopBar(title: 'This tablet'),
        // Portrait: one column. Sideways or on a computer: the server on the left, Giya AI and the tools on the right.
        AdminColumns(
          start: const [ServerAddressCard()],
          end: [
            const _AiCard(),
            AdminCard(
              emoji: '🧰',
              color: AppColors.cream,
              title: 'Tools',
              children: [
                _ToolRow(
                  icon: Icons.cloud_upload_rounded,
                  color: AppColors.purple,
                  label: 'Unsent answers',
                  button: SmallButton(
                    label: _sending ? 'Sending…' : 'Send ($pending)',
                    icon: Icons.send_rounded,
                    onPressed: _sending || pending == 0 ? null : _sendNow,
                  ),
                ),
                _ToolRow(
                  icon: Icons.menu_book_rounded,
                  color: AppColors.yellowDark,
                  label: 'Words',
                  button: SmallButton(label: _reloading ? 'Loading…' : 'Reload', icon: Icons.refresh_rounded, onPressed: _reloading ? null : _reloadWords),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 8),
                  Text(_message!, style: AppText.body(17, color: AppColors.tealDark, weight: FontWeight.w800)),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.icon, required this.color, required this.label, required this.button});

  final IconData icon;
  final Color color;
  final String label;
  final Widget button;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            IconCircle(size: 44, background: color, icon: icon),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: AppText.display(24), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 10),
            button,
          ],
        ),
      );
}

/// Is the Meta MMS AI service (Pangasinan voice + speech recognition) running?
class _AiCard extends StatefulWidget {
  const _AiCard();

  @override
  State<_AiCard> createState() => _AiCardState();
}

class _AiCardState extends State<_AiCard> {
  AiStatus? _s;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _s = null);
    final s = await Services.ai.check(force: true);
    if (mounted) setState(() => _s = s);
  }

  Widget _row(String label, String state) {
    final (text, bg, fg) = switch (state) {
      'ready' => ('Ready', AppColors.greenLight, AppColors.greenDark),
      'loading' => ('Loading…', AppColors.cream, AppColors.yellowInk),
      'error' => ('Error', AppColors.redLight, AppColors.redDark),
      _ => ('Off', AppColors.soft, AppColors.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: AppText.body(17, weight: FontWeight.w800))),
        Pill(text, background: bg, color: fg, dot: true, fontSize: 15),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return AdminCard(
      emoji: '🤖',
      color: AppColors.purpleLight,
      title: 'Giya AI (Meta MMS)',
      trailing: SmallButton(label: 'Check', icon: Icons.refresh_rounded, onPressed: s == null ? null : _check),
      children: [
        if (s == null)
          const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(color: AppColors.purple)))
        else ...[
          _row('Pangasinan voice (Listen)', s.tts),
          _row('Speech recognition (Say It! score)', s.asr),
          const SizedBox(height: 8),
          Text(
            !s.running
                ? 'The AI service is not running. Start backend/ai_service/start_ai_service.bat on the XAMPP computer. '
                    'Until then, Listen uses the saved voices (${s.savedVoices}) or the device voice, and Say It! uses the device.'
                : s.testMode
                    ? 'Test mode: beeps instead of a voice. Use start_ai_service.bat for the real Pangasinan models.'
                    : '${s.savedVoices} word voices are saved on the server.',
            style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w600),
          ),
        ],
      ],
    );
  }
}

enum _Conn { unknown, checking, online, offline }

/// Server address with Save / Test / Normal address. Used in "This tablet" and
/// in the hidden server setup on the Start page.
class ServerAddressCard extends StatefulWidget {
  const ServerAddressCard({super.key});

  @override
  State<ServerAddressCard> createState() => _ServerAddressCardState();
}

class _ServerAddressCardState extends State<ServerAddressCard> {
  late final _server = TextEditingController(text: Services.session.apiBase);
  _Conn _conn = _Conn.unknown;

  /// Why the last test failed, in plain words (shown under the address).
  String? _problem;

  /// "Find server" progress text while it looks for the XAMPP computer.
  String? _finding;

  @override
  void initState() {
    super.initState();
    _test();
  }

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() => _conn = _Conn.checking);
    final ok = await Services.api.ping();
    if (!mounted) return;
    setState(() {
      _conn = ok ? _Conn.online : _Conn.offline;
      _problem = ok ? null : Services.api.lastPingProblem;
    });
  }

  /// Looks for the XAMPP computer on this Wi-Fi and saves its address.
  Future<void> _find() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _finding = 'Looking for the XAMPP computer…';
      _conn = _Conn.checking;
    });
    final found = await Services.api.findServer(onProgress: (m) {
      if (mounted) setState(() => _finding = m);
    });
    if (!mounted) return;
    setState(() => _finding = null);
    if (found == null) {
      setState(() {
        _conn = _Conn.offline;
        _problem = 'No iGiya server was found on this Wi-Fi. On the XAMPP computer: start Apache and MySQL, '
            'run backend\\xampp_tools\\setup_network.bat once (it opens the firewall and shows the address to type), '
            'and connect this tablet to the same Wi-Fi.';
      });
      return;
    }
    _server.text = Services.session.apiBase;
    showAdminMessage(context, 'Found the iGiya server: $found');
    await _test();
  }

  Future<void> _save({bool useDefault = false}) async {
    FocusScope.of(context).unfocus();
    await Services.session.setApiBase(useDefault ? '' : _server.text);
    if (!mounted) return; // the controller is disposed with the card
    _server.text = Services.session.apiBase;
    showAdminMessage(context, useDefault ? 'Using the normal server address.' : 'Server saved.');
    await _test();
  }

  @override
  Widget build(BuildContext context) {
    final pill = switch (_conn) {
      _Conn.online => Pill('Connected', background: AppColors.greenLight, color: AppColors.greenDark, dot: true, fontSize: 15),
      _Conn.offline => Pill('No connection', background: AppColors.redLight, color: AppColors.redDark, dot: true, fontSize: 15),
      _Conn.checking => Pill('Checking…', background: AppColors.soft, color: AppColors.muted, fontSize: 15),
      _Conn.unknown => const SizedBox.shrink(),
    };
    return AdminCard(
      emoji: '🖥️',
      color: AppColors.tealLight,
      title: 'Server',
      trailing: pill,
      children: [
        Text('The address of the iGiya API on the XAMPP computer.',
            style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w600)),
        const SizedBox(height: 10),
        TextField(
          controller: _server,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          style: AppText.body(19),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            hintText: 'http://192.168.1.10/igiya/api',
            filled: true,
            fillColor: AppColors.field,
            contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: AppColors.line, width: 3)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: AppColors.teal, width: 3)),
          ),
        ),
        if (_finding != null || _problem != null) ...[
          const SizedBox(height: 10),
          Text(_finding ?? _problem!,
              style: AppText.body(16, color: _finding != null ? AppColors.muted : AppColors.redDark, weight: FontWeight.w700)),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SmallButton(label: 'Save', icon: Icons.check_rounded, onPressed: _save),
            SmallButton(label: 'Test', icon: Icons.wifi_rounded, onPressed: _conn == _Conn.checking ? null : _test),
            SmallButton(label: 'Find server', icon: Icons.travel_explore_rounded, onPressed: _conn == _Conn.checking ? null : _find),
            SmallButton(label: 'Normal address', icon: Icons.restart_alt_rounded, onPressed: () => _save(useDefault: true)),
          ],
        ),
      ],
    );
  }
}

/// Hidden server setup for the Start page (hold the iGiya logo for 3 seconds).
/// Needed when the server can't be reached, because then the teacher's secret key
/// can't be checked. It only changes where the app connects; it shows no data.
Future<void> showServerSetup(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.background,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Teacher setup', style: AppText.display(28)),
              const SizedBox(height: 12),
              const ServerAddressCard(),
              const SizedBox(height: 20),
              cancelButton(ctx, label: 'Done'),
            ],
          ),
        ),
      ),
    ),
  );
}
