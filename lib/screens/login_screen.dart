import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/audio_service.dart' show MusicTrack;
import '../services/game_service.dart';
import '../services/name_validator.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/owl_guide.dart' show WingedOwl;
import '../widgets/responsive.dart';
import 'admin/admin_dashboard_screen.dart';
import 'admin/admin_tablet_screen.dart';
import 'home_screen.dart';
import 'activities_screen.dart';
import 'word_map_screen.dart';
import 'teacher_key_dialog.dart';
import 'settings_screen.dart';

/// Welcome page (no login since v17): a learner picks a nickname and says how much Pangasinan they know,
/// and the app makes a guest profile for them (guest.php). A shared tablet remembers its learners:
/// "Who is learning today?" shows their nicknames, and "New learner" adds one.
/// Teachers hold the iGiya logo for 3 seconds → Teacher Dashboard (teacher name, then secret key) or server setup.
///
/// (Still called LoginScreen, so every place that returns to the start page keeps working.)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialName, this.notice});

  /// Nickname to type in already (e.g. a learner saved by an older app version).
  final String? initialName;

  /// Message shown at the start, e.g. when the teacher unlinked this tablet.
  final String? notice;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum _Step { who, intro, name, level, ready }

class _LoginScreenState extends State<LoginScreen> {
  late final _controller = TextEditingController(text: widget.initialName ?? '');
  late NameCheck _check = NameValidator.check(_controller.text);
  late String? _error = widget.notice;
  String _errorTitle = 'Hello again!';
  bool _busy = false;
  Timer? _holdTimer;
  late _Step _step = Services.session.profiles.isNotEmpty && widget.initialName == null
      ? _Step.who
      : (widget.initialName != null ? _Step.name : _Step.intro);

  /// Giya introduces herself page by page (Next … Let's start) before asking the nickname.
  int _introPage = 0;

  /// The answer to "How much Pangasinan do you know?" (then "I'm ready!" makes the profile).
  String? _levelPick;

  static const _intro = [
    'Hello there! I’m Giya! 🦉',
    'I’m the iGiya owl. My name comes from the Pangasinan word “igiya”: to guide, to show the way.',
    'I’ll be with you on your journey through Pangasinan words and phrases!',
    'Now, let’s begin so I can get to know you better!',
  ];

  /// "Find server" runs at most once per visit of the Welcome page.
  bool _triedFinding = false;

  static const nicknameMax = 20;

  @override
  void initState() {
    super.initState();
    Services.audio.playMusic(MusicTrack.home); // starts with the first tap in a browser
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) => setState(() {
        _check = NameValidator.check(value);
        _error = null;
      });

  void _showError(String title, String message) => setState(() {
        _errorTitle = title;
        _error = message;
      });

  void _goTo(_Step step) => setState(() {
        _step = step;
        _error = null;
      });

  Widget _offlineButton() => TextButton.icon(
        style: TextButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
        icon: const Icon(Icons.wifi_off_rounded, size: 16),
        label: const Text('Continue offline'),
        onPressed: _busy ? null : _openOffline,
      );

  Future<void> _openOffline() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      Services.heartbeat.stop();
      await Services.session.logout();
      WordMap.offlineStars.clear(); // a new offline practice starts with no stars
      await Services.words.practiceOffline(() async {
        if (!mounted) return;
        await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (context) => IgiyaPage(children: [
            const TopBar(title: 'Offline mode'),
            const GiyaGuide(message: 'Practice with the words and recordings on this device. Sign in online to save your progress and let Giya check your voice!'),
            // Offline: the Word Map (practice version: all levels open, no hearts, nothing saved) instead of Learn Words.
            BigButton(
              label: 'Word Map',
              icon: Icons.map_rounded,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WordMapScreen(offlinePractice: true))),
            ),
            BigButton(
              label: 'Activities',
              icon: Icons.extension_rounded,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ActivitiesScreen(offlinePractice: true))),
            ),
          ]),
        ));
      });
    } catch (_) {
      if (mounted) _showError('Offline mode', 'The offline word list could not load. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------------ guest profile

  /// Makes (or gets back) this device's guest profile and opens Home.
  Future<void> _start({String? nickname, String? experience}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await Services.api.guest(nickname: nickname, experience: experience);
      await Services.game.clear(); // the numbers of the learner who used this device before
      await Services.session.signIn(result.student, result.token);
      await Services.session.rememberProfile(result.student.name);
      Services.heartbeat.start();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => HomeScreen(firstVisit: result.isNew)));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (nickname == null) {
        // A saved learner the teacher removed from this tablet: make a new profile.
        await Services.session.forgetProfile(Services.session.deviceId);
        await Services.session.startNewProfile();
        if (!mounted) return;
        _goTo(_Step.name);
        _showError('Let’s start again', 'Type your nickname to make a new profile.');
        return;
      }
      setState(() {
        _step = _Step.name;
        _errorTitle = 'Oops!';
        _error = e.message;
        if (e.invalidCharacters.isNotEmpty) {
          _check = NameCheck(ok: false, name: _controller.text, invalidCharacters: e.invalidCharacters, message: e.message);
        }
      });
    } on OfflineException catch (e) {
      if (!mounted) return;
      // The server address may be wrong (a new tablet, or the computer got a new Wi-Fi address):
      // look for the XAMPP computer on this Wi-Fi once, and try again if it is found.
      if (!_triedFinding) {
        _triedFinding = true;
        _showError('Connecting…', 'Looking for the iGiya server on this Wi-Fi…');
        final found = await Services.api.findServer();
        if (!mounted) return;
        if (found != null) {
          setState(() => _error = null);
          _busy = false;
          await _start(nickname: nickname, experience: experience);
          return;
        }
      }
      _showError('Can’t connect', e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickProfile(String device) async {
    await Services.session.useProfile(device);
    await _start();
  }

  Future<void> _newLearner() async {
    await Services.session.startNewProfile();
    _controller.clear();
    _onChanged('');
    _introPage = 0;
    _levelPick = null;
    _goTo(_Step.intro);
  }

  Future<void> _nameNext() async {
    if (_busy) return;
    _onChanged(_controller.text);
    if (!_check.ok) return;
    final name = _check.name;
    setState(() => _busy = true);
    try {
      // A teacher-only lookup never creates or signs in a learner.
      final label = await Services.api.teacherName(name);
      if (!mounted) return;
      await _authenticateTeacher(label);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_teacher') {
        if (name.length > nicknameMax) {
          _showError('Nickname too long', 'Use $nicknameMax letters at most for a learner nickname.');
        } else {
          _goTo(_Step.level);
        }
      } else if (e.code == 'name_taken') {
        _showError('Pick another nickname', e.message); // names are never doubled
      } else {
        _showError('Can’t continue', e.message);
      }
    } on OfflineException catch (e) {
      if (mounted) _showError('Can’t connect', e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------------ teachers

  /// Hold the logo for 3 seconds: the teachers' corner (Teacher Dashboard, server setup).
  Future<void> _teacherCorner() async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('For teachers', style: AppText.display(26)),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.school_rounded, color: AppColors.teal, size: 32),
                title: Text('Teacher Dashboard', style: AppText.body(20, weight: FontWeight.w800)),
                subtitle: const Text('Teacher name, then secret key'),
                onTap: () => Navigator.pop(ctx, 'teacher'),
              ),
              ListTile(
                leading: Icon(Icons.dns_rounded, color: AppColors.muted, size: 32),
                title: Text('Server setup', style: AppText.body(20, weight: FontWeight.w800)),
                subtitle: const Text('The XAMPP computer’s address'),
                onTap: () => Navigator.pop(ctx, 'server'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (pick == 'teacher') {
      await _teacher();
    } else if (pick == 'server') {
      await showServerSetup(context);
    }
  }

  Future<void> _teacher() async {
    if (_busy) return;
    final name = await showDialog<String>(context: context, builder: (_) => const _TeacherNameDialog());
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      final label = await Services.api.teacherName(name.trim());
      if (!mounted) return;
      await _authenticateTeacher(label);
    } on ApiException catch (e) {
      if (mounted) _showError('Teacher Dashboard', e.message);
    } on OfflineException catch (e) {
      if (mounted) _showError('Can’t connect', e.message);
    }
  }

  Future<void> _authenticateTeacher(String label) async {
    final session = await askTeacherKey(context, label);
    if (session == null || !mounted) return;
    Services.heartbeat.stop();
    await Services.session.setAdmin(session);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AdminDashboardScreen()), (_) => false);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    if (mounted) setState(() => _error = null);
  }

  // ------------------------------------------------------------------ page

  String get _owlSays => switch (_step) {
        _Step.who => 'Maabig ya agew! Who is learning today?',
        _Step.intro => _intro[_introPage],
        _Step.name => 'What should I call you?',
        _Step.level => 'Nice to meet you, ${_check.name}! How much Pangasinan do you know?',
        _Step.ready => 'Great, ${_check.name}! Your adventure is ready. I’ll be right here to help you.',
      };

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    if (_step == _Step.intro || _step == _Step.ready) return _introPageView(narrow);
    // Registered teacher names use the nickname form and secret-key prompt.
    final topRow = Align(
      alignment: Alignment.centerRight,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _offlineButton(),
        const SizedBox(width: 8),
        RoundIconButton(icon: Icons.settings_rounded, tooltip: 'Settings', size: 52, color: AppColors.muted, onPressed: _openSettings),
      ]),
    );
    final logo = GestureDetector(
      onLongPressStart: (_) {
        _holdTimer?.cancel();
        _holdTimer = Timer(const Duration(milliseconds: 3000), () {
          if (mounted) _teacherCorner();
        });
      },
      onLongPressEnd: (_) => _holdTimer?.cancel(),
      onLongPressCancel: () => _holdTimer?.cancel(),
      child: const FittedBox(fit: BoxFit.scaleDown, child: IgiyaLogo()),
    );
    final greeting = Column(
      children: [
        _FlyInOwl(size: narrow ? 96 : 124),
        SizedBox(height: narrow ? 18 : 24),
        SpeechBubble(
          tailOnTop: true,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          child: _TypingText(_owlSays, style: AppText.body(narrow ? 20 : 24)),
        ),
      ],
    );
    final card = IgiyaCard(
      padding: EdgeInsets.all(narrow ? 20 : 32),
      child: AnimatedSwitcher(
        duration: AppLook.duration(250),
        child: KeyedSubtree(key: ValueKey(_step), child: _stepContent(narrow)),
      ),
    );
    if (context.isLandscape) {
      return IgiyaPage(
        fit: true,
        children: [
          topRow,
          SplitView(
            crossAxisAlignment: CrossAxisAlignment.center,
            start: GapColumn(children: [logo, greeting]),
            end: card,
          ),
        ],
      );
    }
    return IgiyaPage(fit: true, children: [topRow, logo, greeting, card]);
  }

  /// Giya introduces herself (and, at the end, says the adventure is ready), like a picture book:
  /// sky, the iGiya logo, Giya waving, her words typing themselves, dots, and one big button.
  Widget _introPageView(bool narrow) {
    final last = _step == _Step.intro && _introPage == _intro.length - 1;
    final ready = _step == _Step.ready;
    final size = MediaQuery.sizeOf(context);
    final owl = (size.shortestSide * (narrow ? 0.32 : 0.26)).clamp(96.0, 200.0);
    void back() {
      if (ready) return _goTo(_Step.level);
      if (_introPage > 0) return setState(() => _introPage--);
      if (Services.session.profiles.isNotEmpty) _goTo(_Step.who);
    }

    void next() {
      if (ready) {
        _start(nickname: _check.name, experience: _levelPick ?? 'new');
      } else if (last) {
        _goTo(_Step.name);
      } else {
        setState(() => _introPage++);
      }
    }

    final canGoBack = ready || _introPage > 0 || Services.session.profiles.isNotEmpty;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppColors.dark
                ? const [Color(0xFF1B2556), Color(0xFF2A2350), Color(0xFF15132A)]   // a night sky
                : const [Color(0xFF7FD0FF), Color(0xFFCFEFFF), Color(0xFFFFF6E5)],
            stops: const [0, 0.45, 0.8],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(narrow ? 16 : 28, 10, narrow ? 16 : 28, narrow ? 16 : 28),
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (canGoBack)
                          RoundIconButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', size: 52, color: AppColors.muted, onPressed: _busy ? null : back)
                        else
                          const SizedBox(width: 52),
                        const Spacer(),
                        _offlineButton(),
                        const SizedBox(width: 8),
                        RoundIconButton(icon: Icons.settings_rounded, tooltip: 'Settings', size: 52, color: AppColors.muted, onPressed: _openSettings),
                      ],
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onLongPressStart: (_) {
                        _holdTimer?.cancel();
                        _holdTimer = Timer(const Duration(milliseconds: 3000), () {
                          if (mounted) _teacherCorner();
                        });
                      },
                      onLongPressEnd: (_) => _holdTimer?.cancel(),
                      onLongPressCancel: () => _holdTimer?.cancel(),
                      child: const FittedBox(fit: BoxFit.scaleDown, child: IgiyaLogo(showTagline: false)),
                    ),
                    const SizedBox(height: 18),
                    _FlyInOwl(key: const ValueKey('intro-owl'), size: owl),
                    SizedBox(height: narrow ? 18 : 26),
                    SpeechBubble(
                      tailOnTop: true,
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
                      child: SizedBox(width: double.infinity, child: _TypingText(_owlSays, style: AppText.body(narrow ? 20 : 24))),
                    ),
                    const SizedBox(height: 14),
                    if (!ready)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < _intro.length; i++)
                            AnimatedContainer(
                              duration: AppLook.duration(200),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: i == _introPage ? 26 : 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: i == _introPage ? AppColors.teal : AppColors.lockedEdge,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                        ],
                      ),
                    if (_error != null) ...[const SizedBox(height: 10), WarningBanner(title: _errorTitle, message: _error!)],
                    const SizedBox(height: 18),
                    BigButton(
                      label: _busy ? 'Please wait…' : (ready ? 'I’m ready!' : (last ? 'Let’s start' : 'Next')),
                      icon: ready ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                      iconRight: !ready,
                      color: AppColors.teal,
                      edge: AppColors.tealDark,
                      textColor: Colors.white,
                      height: narrow ? 72 : 84,
                      fontSize: narrow ? 26 : 30,
                      onPressed: _busy ? null : next,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorBox() {
    if (_check.hasInvalidCharacters && _step == _Step.name) return NameWarningBanner(invalidCharacters: _check.invalidCharacters);
    if (_error != null) return WarningBanner(title: _errorTitle, message: _error!);
    return const SizedBox.shrink();
  }

  Widget _stepContent(bool narrow) {
    switch (_step) {
      case _Step.who:
        final profiles = Services.session.profiles;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Who is learning?', style: AppText.display(30)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, p) in profiles.indexed)
                  _ChoiceChip(
                    label: p.name,
                    color: AppColors.logo[i % AppColors.logo.length],
                    onTap: _busy ? null : () => _pickProfile(p.device),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _errorBox(),
            const SizedBox(height: 12),
            BigButton(
              label: _busy ? 'Please wait…' : 'New learner',
              icon: Icons.person_add_alt_1_rounded,
              color: AppColors.teal,
              edge: AppColors.tealDark,
              textColor: Colors.white,
              height: 76,
              onPressed: _busy ? null : _newLearner,
            ),
          ],
        );
      case _Step.name:
        final bad = _check.hasInvalidCharacters;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your nickname', style: AppText.display(30)),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              onChanged: _onChanged,
              onSubmitted: (_) => _nameNext(),
              maxLength: NameValidator.maxLength,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              autocorrect: false,
              enableSuggestions: false,
              style: AppText.body(narrow ? 22 : 26),
              decoration: InputDecoration(
                counterText: '',
                hintText: 'Type a nickname',
                hintStyle: AppText.body(narrow ? 22 : 26, color: AppColors.hint),
                prefixIcon: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Icon(Icons.face_rounded, color: AppColors.aqua, size: 36)),
                filled: true,
                fillColor: bad ? AppColors.redLight : AppColors.field,
                contentPadding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: bad ? AppColors.red : AppColors.line, width: 3),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: bad ? AppColors.red : AppColors.teal, width: 3),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (bad || _error != null)
              _errorBox()
            else
              Text('Letters only, like Ana or Mico. No password needed!',
                  style: AppText.body(17, color: AppColors.muted, weight: FontWeight.w600)),
            const SizedBox(height: 18),
            Row(
              children: [
                if (Services.session.profiles.isNotEmpty) ...[
                  RoundIconButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', size: 64, color: AppColors.muted, onPressed: () => _goTo(_Step.who)),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: BigButton(
                    label: _busy ? 'Checking…' : 'Next',
                    icon: Icons.arrow_forward_rounded,
                    iconRight: true,
                    height: 80,
                    fontSize: narrow ? 26 : 30,
                    onPressed: !_busy && _check.ok ? _nameNext : null,
                  ),
                ),
              ],
            ),
          ],
        );
      case _Step.level:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('How much Pangasinan do you know?', style: AppText.display(narrow ? 24 : 28)),
            const SizedBox(height: 12),
            for (final e in ExperienceLevel.all) ...[
              ExperienceOption(
                level: e,
                selected: _levelPick == e.key,
                onTap: _busy
                    ? null
                    : () {
                        _levelPick = e.key;
                        _goTo(_Step.ready);
                      },
              ),
              const SizedBox(height: 12),
            ],
            _errorBox(),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _goTo(_Step.name),
                icon: const Icon(Icons.arrow_back_rounded),
                label: Text(_busy ? 'Please wait…' : 'Change nickname', style: AppText.body(17, weight: FontWeight.w800)),
              ),
            ),
          ],
        );
      case _Step.intro:
      case _Step.ready:
        return const SizedBox.shrink();
    }
  }
}

/// One answer to "How much Pangasinan do you know?" (also used in Settings).
class ExperienceOption extends StatelessWidget {
  const ExperienceOption({super.key, required this.level, required this.onTap, this.selected = false});

  final ExperienceLevel level;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.tealLight : AppColors.field,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap == null
            ? null
            : () {
                AppLook.tap();
                onTap!();
              },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: selected ? AppColors.teal : AppColors.line, width: 3),
          ),
          child: Row(
            children: [
              Text(level.emoji, style: const TextStyle(fontSize: 40)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(level.title, style: AppText.body(21, weight: FontWeight.w800)),
                    Text(level.subtitle, style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w600)),
                  ],
                ),
              ),
              Icon(selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded, color: AppColors.teal, size: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({required this.label, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap == null
            ? null
            : () {
                AppLook.tap();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.card,
                child: Text(label.characters.first.toUpperCase(), style: AppText.display(20, color: color)),
              ),
              const SizedBox(width: 10),
              Text(label, style: AppText.body(22, color: Colors.white, weight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Giya flies in from the side with flapping wings, then hovers (still when animations are off).
class _FlyInOwl extends StatefulWidget {
  const _FlyInOwl({super.key, required this.size});

  final double size;

  @override
  State<_FlyInOwl> createState() => _FlyInOwlState();
}

class _FlyInOwlState extends State<_FlyInOwl> with TickerProviderStateMixin {
  late final _fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final _hover = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final _wings = AnimationController(vsync: this, duration: const Duration(milliseconds: 170));

  @override
  void initState() {
    super.initState();
    if (!AppLook.animations) {
      _fly.value = 1;
      return;
    }
    _wings.repeat(reverse: true);
    _fly.forward().whenComplete(() {
      if (!mounted) return;
      _hover.repeat(reverse: true);
      _wings.duration = const Duration(milliseconds: 420);
      _wings.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _fly.dispose();
    _hover.dispose();
    _wings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_fly, _hover, _wings]),
        builder: (_, __) {
          final t = Curves.easeOutCubic.transform(_fly.value);
          final x = -420 * (1 - t);
          final wave = math.sin(_fly.value * math.pi * 3) * 28 * (1 - t);
          final bob = _hover.isAnimating ? -8 * Curves.easeInOut.transform(_hover.value) : 0.0;
          return Transform.translate(
            offset: Offset(x, wave + bob),
            child: WingedOwl(
              size: widget.size,
              flap: AppLook.animations ? (_wings.value - 0.5) * (_fly.isAnimating ? 1.0 : 0.6) : 0,
              tilt: _fly.isAnimating ? 0.12 : 0,
            ),
          );
        },
      );
}

/// Giya's words type themselves, letter by letter (all at once when animations are off).
class _TypingText extends StatefulWidget {
  const _TypingText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  State<_TypingText> createState() => _TypingTextState();
}

class _TypingTextState extends State<_TypingText> {
  Timer? _timer;
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    _type(delay: const Duration(milliseconds: 1300)); // after she has flown in
  }

  @override
  void didUpdateWidget(covariant _TypingText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _type();
  }

  void _type({Duration delay = Duration.zero}) {
    _timer?.cancel();
    if (!AppLook.animations) {
      _shown = widget.text.length;
      Services.audio.owl(); // Giya's soft "hoo-hoo" with each message
      return;
    }
    _shown = 0;
    _timer = Timer(delay, () {
      Services.audio.owl(); // Giya's soft "hoo-hoo" with each message
      _timer = Timer.periodic(const Duration(milliseconds: 35), (t) {
        if (!mounted) return t.cancel();
        setState(() => _shown = math.min(_shown + 1, widget.text.length));
        if (_shown >= widget.text.length) t.cancel();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typing = _shown < widget.text.length;
    // The whole text keeps its room, so the bubble doesn't grow while it types.
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Opacity(opacity: 0, child: Text(widget.text, textAlign: TextAlign.center, style: widget.style)),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: widget.text.substring(0, math.min(_shown, widget.text.length))),
                if (typing) const TextSpan(text: '▍', style: TextStyle(color: AppColors.teal)),
              ]),
              textAlign: TextAlign.center,
              style: widget.style,
            ),
          ],
        ),
      ),
    );
  }
}

class _TeacherNameDialog extends StatefulWidget {
  const _TeacherNameDialog();

  @override
  State<_TeacherNameDialog> createState() => _TeacherNameDialogState();
}

class _TeacherNameDialogState extends State<_TeacherNameDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Teacher Dashboard', style: AppText.display(26)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Type your teacher name. The app asks for your secret key next.', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w600)),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (v) => Navigator.pop(context, v),
            decoration: const InputDecoration(hintText: 'Teacher name', border: OutlineInputBorder()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
          onPressed: () => Navigator.pop(context, _c.text),
          child: const Text('Next'),
        ),
      ],
    );
  }
}

/// Red banner shown when the name has numbers or symbols.
class NameWarningBanner extends StatelessWidget {
  const NameWarningBanner({super.key, required this.invalidCharacters});

  final List<String> invalidCharacters;

  @override
  Widget build(BuildContext context) => WarningBanner(
        title: 'Letters only, please!',
        message: 'Your name can’t have numbers or symbols. Remove: ${invalidCharacters.join('  ')}',
      );
}

class WarningBanner extends StatelessWidget {
  const WarningBanner({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.redLight,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.red, width: 3),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_rounded, color: AppColors.red, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.display(24, color: AppColors.redDark)),
                  const SizedBox(height: 4),
                  Text(message, style: AppText.body(18, color: AppColors.redDark)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
