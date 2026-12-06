import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/game_service.dart';
import '../services/name_validator.dart';
import '../services/audio_service.dart' show MusicTrack;
import '../services/services.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/owl_guide.dart';
import '../widgets/responsive.dart';
import 'login_screen.dart' show ExperienceOption, LoginScreen;

/// Settings: sounds and screen only. Server and other teacher tools are in the
/// Teacher Dashboard (teacher name + secret key), so students can't see or change them.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettings get _s => Services.settings;

  @override
  void initState() {
    super.initState();
    _s.addListener(_refresh);
  }

  @override
  void dispose() {
    _s.removeListener(_refresh);
    Services.audio.stop();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text, style: AppText.body(17, color: Colors.white))));
  }

  // ---------------------------------------------------------------- sounds

  void _sampleVoice() {
    final words = Services.words.words;
    final sample = words.isNotEmpty
        ? words.first
        : const Word(id: 0, topicId: 0, pangasinan: 'aso', syllables: ['a', 'so'], english: 'dog');
    Services.audio.speak(sample);
  }

  // ---------------------------------------------------------------- me (guest profile)

  /// Changes the nickname or the Pangasinan level (guest.php) and keeps the new token.
  Future<void> _updateMe({String? nickname, String? experience}) async {
    try {
      final r = await Services.api.guest(nickname: nickname, experience: experience);
      await Services.session.signIn(r.student, r.token);
      await Services.session.rememberProfile(r.student.name);
      if (!mounted) return;
      setState(() {});
      _toast(experience != null ? 'Your Word Map now fits your level.' : 'Hello, ${r.student.name}!');
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } on OfflineException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  /// Log out: back to "Who is learning today?" (the stars stay saved; tap the nickname to come back).
  Future<void> _logout() async {
    final name = Services.session.student?.name ?? '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Log out?', style: AppText.display(26)),
        content: Text('Your stars stay saved, $name. Tap your nickname on the first page to come back.',
            style: AppText.body(19, weight: FontWeight.w700)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('Log out')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    Services.heartbeat.stop();
    await Services.session.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Future<void> _changeNickname() async {
    final c = TextEditingController(text: Services.session.student?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Your nickname', style: AppText.display(26)),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Letters only', border: OutlineInputBorder()),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.teal), onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (name == null) return;
    final check = NameValidator.check(name);
    if (!check.ok) {
      _toast(check.message);
      return;
    }
    await _updateMe(nickname: check.name);
  }

  Future<void> _reset() async {
    await _s.reset();
    Services.audio.musicVolumeChanged();
    if (mounted) _toast('Sounds and screen are back to normal.');
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return IgiyaPage(
      children: [
        const TopBar(title: 'Settings'),

        // Side by side when wide, one under the other in portrait.
        AdaptiveGrid(
          minItemWidth: 440,
          maxColumns: 2,
          children: [
            // ---- Me (only for a learner; not on the Welcome page or for teachers)
            if (Services.session.student case final me?)
              _Card(
                emoji: '🦉',
                color: AppColors.cream,
                title: 'Me',
                children: [
                  _Row(
                    icon: Icons.face_rounded,
                    color: AppColors.aqua,
                    label: me.name,
                    trailing: TextButton(onPressed: _changeNickname, child: Text('Change', style: AppText.body(18, color: AppColors.teal, weight: FontWeight.w800))),
                  ),
                  ListenableBuilder(
                    listenable: Services.game,
                    builder: (context, _) => _SwitchRow(
                      icon: Icons.tips_and_updates_rounded,
                      color: AppColors.yellowDark,
                      label: 'Giya’s tips and cheers',
                      value: Services.game.guideOn,
                      onChanged: (v) {
                        Services.game.setGuideOn(v);
                        if (v) OwlGuide.say('I’m back, ${OwlGuide.name}! I’ll show you around again.');
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('How much Pangasinan do you know?', style: AppText.body(19, weight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final e in ExperienceLevel.all) ...[
                    ExperienceOption(
                      level: e,
                      selected: ExperienceLevel.of(me.experience).key == e.key,
                      onTap: () => _updateMe(experience: e.key),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 8),
                  BigButton(
                    label: 'Log out',
                    icon: Icons.logout_rounded,
                    color: AppColors.redLight,
                    edge: AppColors.red,
                    textColor: AppColors.redDark,
                    height: 64,
                    fontSize: 22,
                    onPressed: _logout,
                  ),
                ],
              ),
            // ---- Sounds
            _Card(
              emoji: '🔊',
              color: AppColors.orangeLight,
              title: 'Sounds',
              children: [
                _VolumeRow(
                  icon: Icons.record_voice_over_rounded,
                  color: AppColors.orange,
                  label: 'Voice sound',
                  value: _s.voiceVolume,
                  onChanged: _s.setVoiceVolume,
                  onTry: _sampleVoice,
                ),
                _VolumeRow(
                  icon: Icons.touch_app_rounded,
                  color: AppColors.teal,
                  label: 'Click sound',
                  value: _s.clickVolume,
                  onChanged: _s.setClickVolume,
                  onTry: Services.audio.click,
                ),
                _VolumeRow(
                  icon: Icons.celebration_rounded,
                  color: AppColors.purple,
                  label: 'Game sound',
                  value: _s.gameVolume,
                  onChanged: _s.setGameVolume,
                  onTry: Services.audio.right,
                ),
                _VolumeRow(
                  icon: Icons.music_note_rounded,
                  color: AppColors.green,
                  label: 'Music',
                  value: _s.musicVolume,
                  onChanged: (v) async {
                    await _s.setMusicVolume(v);
                    Services.audio.musicVolumeChanged();
                  },
                  onTry: () => Services.audio.playMusic(MusicTrack.home),
                ),
                _SwitchRow(
                  icon: Icons.slow_motion_video_rounded,
                  color: AppColors.pink,
                  label: 'Slow voice',
                  value: _s.slowVoice,
                  onChanged: (v) {
                    _s.setSlowVoice(v).then((_) => _sampleVoice());
                  },
                ),
              ],
            ),

            // ---- Screen (graphics)
            _Card(
              emoji: '🎨',
              color: AppColors.purpleLight,
              title: 'Screen',
              children: [
                // Light, dark, or the device's own setting: three big picture buttons (easy for young learners).
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const IconCircle(size: 44, background: AppColors.purple, icon: Icons.dark_mode_rounded),
                      const SizedBox(width: 14),
                      Text('Look', style: AppText.display(24)),
                    ],
                  ),
                ),
                Row(
                  children: [
                    for (final t in AppThemeChoice.values) ...[
                      if (t.index > 0) const SizedBox(width: 10),
                      Expanded(child: _ThemeButton(choice: t, selected: _s.theme == t, onTap: () => _s.setTheme(t))),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                _Row(
                  icon: Icons.format_size_rounded,
                  color: AppColors.blue,
                  label: 'Text size',
                  trailing: SegmentedButton<AppTextSize>(
                    showSelectedIcon: false,
                    segments: [
                      for (final t in AppTextSize.values)
                        ButtonSegment(
                          value: t,
                          tooltip: t.label,
                          label: Text('A', style: AppText.display(14 + t.index * 6.0), textScaler: TextScaler.noScaling),
                        ),
                    ],
                    selected: {_s.textSize},
                    onSelectionChanged: (v) {
                      AppLook.tap();
                      _s.setTextSize(v.first);
                    },
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: AppColors.yellow,
                      selectedForegroundColor: AppColors.onBright,
                      side: BorderSide(color: AppColors.line, width: 2),
                    ),
                  ),
                ),
                _SwitchRow(
                  icon: Icons.animation_rounded,
                  color: AppColors.teal,
                  label: 'Animations',
                  value: _s.animations,
                  onChanged: (v) => _s.setAnimations(v),
                ),
                _SwitchRow(
                  icon: Icons.bubble_chart_rounded,
                  color: AppColors.yellowDark,
                  label: 'Decorations',
                  value: _s.decorations,
                  onChanged: (v) => _s.setDecorations(v),
                ),
              ],
            ),
          ],
        ),

        Center(
          child: TextButton.icon(
            onPressed: _reset,
            icon: Icon(Icons.restart_alt_rounded, color: AppColors.muted),
            label: Text('Reset to normal', style: AppText.body(18, color: AppColors.muted, weight: FontWeight.w800)),
          ),
        ),

        Text('iGiya 1.3.6', textAlign: TextAlign.center, style: AppText.body(16, color: AppColors.muted, weight: FontWeight.w600)),
        // Required credit for the drawn word pictures (CC BY-SA 4.0).
        Text('Word pictures: Fluent UI Emoji © Microsoft (MIT license)',
            textAlign: TextAlign.center, style: AppText.body(14, color: AppColors.hint, weight: FontWeight.w600)),
      ],
    );
  }
}

/// White card with an emoji badge and a title.
class _Card extends StatelessWidget {
  const _Card({required this.emoji, required this.color, required this.title, required this.children});

  final String emoji;
  final Color color;
  final String title;
  final List<Widget> children;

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
              IconCircle(size: 56, background: color, emoji: emoji),
              const SizedBox(width: 14),
              Expanded(child: Text(title, style: AppText.display(32))),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// One choice of Settings → Look: a small light or dark page with the sun / moon / tablet on it.
class _ThemeButton extends StatelessWidget {
  const _ThemeButton({required this.choice, required this.selected, required this.onTap});

  final AppThemeChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (Color page, Color text) = switch (choice) {
      AppThemeChoice.light => (const Color(0xFFFBFAFF), const Color(0xFF2D2A4A)),
      AppThemeChoice.dark => (const Color(0xFF15132A), const Color(0xFFF3F0FF)),
      AppThemeChoice.system => (AppColors.soft, AppColors.ink),
    };
    return Semantics(
      button: true,
      selected: selected,
      label: 'Look: ${choice.label}',
      excludeSemantics: true,
      child: Material(
        color: page,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            AppLook.tap();
            onTap();
          },
          child: AnimatedContainer(
            duration: AppLook.duration(150),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: selected ? AppColors.yellow : AppColors.line, width: selected ? 4 : 2),
            ),
            child: Column(
              children: [
                Text(choice.emoji, style: const TextStyle(fontSize: 34)),
                const SizedBox(height: 4),
                FittedBox(child: Text(choice.label, style: AppText.body(16, color: text, weight: FontWeight.w800))),
                if (selected) const Icon(Icons.check_circle_rounded, color: AppColors.yellow, size: 22) else const SizedBox(height: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Icon + label on the left, something on the right.
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.color, required this.label, required this.trailing});

  final IconData icon;
  final Color color;
  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          IconCircle(size: 44, background: color, icon: icon),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: AppText.display(24), overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );
  }
}

/// "Voice sound  ━━━━●──  80%  ▶"
class _VolumeRow extends StatelessWidget {
  const _VolumeRow({required this.icon, required this.color, required this.label, required this.value, required this.onChanged, required this.onTry});

  final IconData icon;
  final Color color;
  final String label;
  final double value;
  final Future<void> Function(double) onChanged;
  final VoidCallback onTry;

  @override
  Widget build(BuildContext context) {
    final off = value <= 0;
    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 10,
        activeTrackColor: color,
        inactiveTrackColor: AppColors.soft,
        thumbColor: color,
        overlayColor: color.withAlpha(40),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13),
      ),
      child: Slider(
        value: value,
        divisions: 10,
        label: off ? 'Off' : '${(value * 100).round()}%',
        semanticFormatterCallback: (v) => v <= 0 ? '$label off' : '$label ${(v * 100).round()} percent',
        onChanged: (v) => onChanged(v),
        onChangeEnd: (v) {
          if (v > 0) onTry();
        },
      ),
    );
    final level = SizedBox(
      width: 56,
      child: Text(off ? 'Off' : '${(value * 100).round()}%',
          textAlign: TextAlign.right, style: AppText.body(17, color: off ? AppColors.muted : AppColors.ink, weight: FontWeight.w800)),
    );
    final mute = IconButton(
      tooltip: off ? 'Turn on' : 'Turn off',
      onPressed: () => onChanged(off ? 0.6 : 0),
      icon: Icon(off ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: off ? AppColors.muted : color),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      // Not much room (phone, or half of a wide screen): the slider goes under the label.
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 460
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    IconCircle(size: 44, background: color, icon: icon),
                    const SizedBox(width: 14),
                    Expanded(child: Text(label, style: AppText.display(24))),
                    level,
                    mute,
                  ]),
                  slider,
                ],
              )
            : Row(
                children: [
                  IconCircle(size: 44, background: color, icon: icon),
                  const SizedBox(width: 14),
                  SizedBox(width: 170, child: Text(label, style: AppText.display(24))),
                  Expanded(child: slider),
                  level,
                  mute,
                ],
              ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.icon, required this.color, required this.label, required this.value, required this.onChanged});

  final IconData icon;
  final Color color;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return _Row(
      icon: icon,
      color: color,
      label: label,
      trailing: Switch(
        value: value,
        activeTrackColor: color,
        onChanged: (v) {
          AppLook.tap();
          onChanged(v);
        },
      ),
    );
  }
}
