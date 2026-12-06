import 'dart:math';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar_widgets.dart';
import '../widgets/common.dart';
import '../widgets/game_widgets.dart';
import '../widgets/level_widgets.dart';
import '../widgets/responsive.dart';

/// "My avatar": the learner builds their own kid (skin, hair, eyes, mouth, shirt, hat,
/// extras, background, frame). Choices with a 🔒 open with badges, so achievements show
/// on the avatar; choices with a coin price are bought with coins won on the Word Map and in quests
/// (the avatar shop). Saved on the tablet at once and on the server (sent later if offline).
class AvatarScreen extends StatefulWidget {
  const AvatarScreen({super.key});

  @override
  State<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends State<AvatarScreen> {
  final Avatar _saved = Services.session.student?.avatar ?? Avatar.starter;
  late Avatar _avatar = _saved;
  AvatarPart _part = AvatarPart.hair;
  // Badge keys and bought shop items ("shirt:red"); bought items are known offline too.
  Set<String> _earned = {...Services.game.owned};
  bool _badgesKnown = false;
  bool _buying = false;
  bool _saving = false;
  final _random = Random();

  @override
  void initState() {
    super.initState();
    _loadBadges();
  }

  Future<void> _loadBadges() async {
    final student = Services.session.student;
    if (student == null) return;
    try {
      final r = await Services.api.progress(student.id);
      if (!mounted) return;
      setState(() {
        _earned = {for (final b in r.badges) if (b.earned) b.key, ...(r.game?.owned ?? Services.game.owned)};
        _badgesKnown = true;
      });
    } catch (_) {
      // Offline: only the free choices are open; the saved avatar is kept as it is.
    }
  }

  bool _open(AvatarChoice c) => c.isOpen(_earned, _part) || (!_badgesKnown && c.id == _saved.valueOf(_part));

  /// The avatar shop: "Buy Red for 30 coins?"
  Future<void> _buy(AvatarChoice c) async {
    final price = c.unlock!.price;
    final coins = Services.game.coins;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${c.label} · 🪙 $price', style: AppText.display(26)),
        content: Text(
          coins >= price
              ? 'Buy it with your coins? You have 🪙 $coins.'
              : 'You need 🪙 ${price - coins} more coins. Win coins with stars on the Word Map and by finishing quests!',
          style: AppText.body(19, weight: FontWeight.w700),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(coins >= price ? 'Not now' : 'OK')),
          if (coins >= price)
            FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.teal), onPressed: () => Navigator.pop(ctx, true), child: const Text('Buy')),
        ],
      ),
    );
    if (yes != true || _buying || !mounted) return;
    setState(() => _buying = true);
    try {
      final r = await Services.api.buyItem(c.shopKey(_part));
      await Services.game.setOwned(r.owned, r.coins);
      if (!mounted) return;
      Services.audio.right();
      setState(() {
        _earned = {..._earned, ...r.owned};
        _avatar = _avatar.withPart(_part, c.id);
      });
    } on ApiException catch (e) {
      if (mounted) showGiyaDialog(context, emoji: '🪙', title: 'Not yet', message: e.message);
    } on OfflineException catch (e) {
      if (mounted) showGiyaDialog(context, emoji: '📶', title: 'Can’t buy now', message: e.message);
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  void _pick(AvatarChoice c) {
    if (!_open(c) && (c.unlock?.inShop ?? false)) {
      _buy(c);
      return;
    }
    if (!_open(c)) {
      showGiyaDialog(context, emoji: '🔒', title: '${c.label} is locked', message: '${c.unlock?.hint ?? 'Earn more badges'} to use it. You can do it!');
      return;
    }
    AppLook.tap();
    setState(() => _avatar = _avatar.withPart(_part, c.id));
  }

  void _surprise() {
    var a = _avatar;
    for (final p in AvatarPart.values) {
      final open = avatarChoices[p]!.where((c) => c.isOpen(_earned, p)).toList();
      if (open.isNotEmpty) a = a.withPart(p, open[_random.nextInt(open.length)].id);
    }
    AppLook.tap();
    setState(() => _avatar = a);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final avatar = _badgesKnown ? _avatar.onlyOpen(_earned) : _avatar;
    final sent = await Services.api.saveAvatar(avatar);
    if (!mounted) return;
    setState(() => _saving = false);
    Services.audio.right();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(sent ? 'Maong! Your avatar is saved.' : 'Saved on this tablet. It will be sent when the server is back.',
          style: AppText.body(17, color: Colors.white)),
      backgroundColor: AppColors.tealDark,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final name = Services.session.student?.name ?? '';
    final narrow = context.isNarrow;
    final previewSize = context.isWide ? 260.0 : (narrow ? 170.0 : 220.0);
    final changed = _avatar != _saved;

    final preview = IgiyaCard(
      padding: EdgeInsets.all(narrow ? 18 : 28),
      child: Column(
        children: [
          AvatarView(avatar: _avatar, size: previewSize, semanticLabel: 'Your avatar'),
          const SizedBox(height: 12),
          Text(name.isEmpty ? 'My avatar' : name, style: AppText.display(narrow ? 26 : 32), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              SmallPill(icon: Icons.casino_rounded, label: 'Surprise me', onTap: _surprise),
              SmallPill(icon: Icons.undo_rounded, label: 'Undo', onTap: changed ? () => setState(() => _avatar = _saved) : null),
            ],
          ),
          const SizedBox(height: 18),
          BigButton(
            label: _saving ? 'Saving…' : 'Save my avatar',
            icon: Icons.check_rounded,
            onPressed: _saving ? null : _save,
            color: AppColors.teal,
            edge: AppColors.tealDark,
            textColor: Colors.white,
            height: 66,
            fontSize: 24,
          ),
        ],
      ),
    );

    final choices = avatarChoices[_part]!;
    final picker = IgiyaCard(
      padding: EdgeInsets.all(narrow ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in AvatarPart.values)
                ChoiceChip(
                  label: Text('${p.emoji} ${p.label}', style: AppText.body(16, color: p == _part ? Colors.white : AppColors.ink, weight: FontWeight.w800)),
                  selected: p == _part,
                  selectedColor: AppColors.purple,
                  backgroundColor: AppColors.soft,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _part = p),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 14,
            children: [
              for (final c in choices)
                _ChoiceTile(
                  choice: c,
                  preview: _avatar.withPart(_part, c.id),
                  selected: _avatar.valueOf(_part) == c.id,
                  locked: !_open(c),
                  size: narrow ? 74 : 88,
                  onTap: () => _pick(c),
                ),
            ],
          ),
          if (!_badgesKnown) ...[
            const SizedBox(height: 14),
            Text('Can’t check your badges right now, so 🔒 choices stay locked.',
                style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
          ],
        ],
      ),
    );

    return IgiyaPage(
      children: [
        TopBar(
          title: 'My avatar',
          trailing: ListenableBuilder(
            listenable: Services.game,
            builder: (_, __) => StatChip(emoji: '🪙', text: '${Services.game.coins} coins', tooltip: 'Spend coins on new colors'),
          ),
        ),
        const GiyaGuide(boldLead: 'Make it you!', message: 'Pick your hair, clothes and more. Earn badges to open the 🔒 ones.'),
        SplitView(start: preview, end: picker, startFlex: 2, endFlex: 3),
      ],
    );
  }
}

/// A small rounded button with an icon (Surprise me, Undo).
class SmallPill extends StatelessWidget {
  const SmallPill({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: enabled ? AppColors.purpleLight : AppColors.soft,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: enabled ? AppColors.purpleDark : AppColors.hint),
              const SizedBox(width: 8),
              Text(label, style: AppText.body(16, color: enabled ? AppColors.purpleDark : AppColors.hint, weight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One choice: a small preview of the avatar with that choice, its name, and a lock if needed.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.choice, required this.preview, required this.selected, required this.locked, required this.size, required this.onTap});

  final AvatarChoice choice;
  final Avatar preview;
  final bool selected;
  final bool locked;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${choice.label}${locked ? ', locked: ${choice.unlock?.hint ?? ''}' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: size + 24,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected ? AppColors.purpleLight : AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? AppColors.purple : AppColors.line, width: 3),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(opacity: locked ? 0.35 : 1, child: AvatarView(avatar: preview, size: size)),
                  if (choice.color != null)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(color: Color(choice.color!), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                      ),
                    ),
                  if (locked && (choice.unlock?.inShop ?? false))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.yellow, borderRadius: BorderRadius.circular(999)),
                      child: Text('🪙 ${choice.unlock!.price}', style: AppText.body(14, weight: FontWeight.w900)),
                    )
                  else if (locked)
                    IconCircle(size: 34, background: AppColors.muted, icon: Icons.lock_rounded),
                ],
              ),
              const SizedBox(height: 6),
              Text(choice.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: AppText.body(13, color: locked ? AppColors.muted : AppColors.ink, weight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}
