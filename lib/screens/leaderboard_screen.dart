import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar_widgets.dart';
import '../widgets/common.dart';
import '../widgets/owl_guide.dart';
import '../widgets/owl_loader.dart';

/// Class ranking by XP for the selected period, with the learner's own place.
/// Only nicknames and avatars are shown.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  Leaderboard? _board;
  String? _error;
  int _visibleRanks = 25;
  String _period = 'weekly';
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
    OwlGuide.once(context, 'leaderboard',
        'Every right answer gives you XP, ${OwlGuide.name}. Choose a period to see who earned XP.');
  }

  Future<void> _load([String? period]) async {
    final request = ++_request;
    setState(() {
      _period = period ?? _period;
      _board = null;
      _error = null;
      _visibleRanks = 25;
    });
    final selected = _period;
    try {
      await Services.api.syncPending();
      final b = await Services.api.leaderboard(period: selected);
      if (mounted && request == _request) setState(() => _board = b);
    } on ApiException catch (e) {
      if (mounted && request == _request) setState(() => _error = e.message);
    } on OfflineException catch (e) {
      if (mounted && request == _request) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _board;
    return IgiyaPage(
      children: [
        const TopBar(title: 'Leaderboard'),
        DropdownButton<String>(
          value: _period,
          isExpanded: true,
          items: const [
            DropdownMenuItem(value: 'daily', child: Text('Daily')),
            DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
            DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
          ],
          onChanged: (value) { if (value != null) _load(value); },
        ),
        if (_error != null)
          GiyaGuide(message: 'I can’t load the leaderboard right now. $_error')
        else if (b == null)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: OwlLoader()))
        else if (b.top.isEmpty)
          const GiyaGuide(message: 'Nobody has XP in this period yet. Answer a question and be the first!')
        else ...[
          if (b.top.length >= 3) _Podium(top: b.top.take(3).toList()),
          for (final row in b.top.take(_visibleRanks).skip(b.top.length >= 3 ? 3 : 0)) _Row(row: row),
          if (_visibleRanks < b.top.length)
            OutlinedButton.icon(
              onPressed: () => setState(() => _visibleRanks += 25),
              icon: const Icon(Icons.expand_more_rounded),
              label: Text('Show more ranks (${b.top.length - _visibleRanks} remaining)'),
            ),
          if (b.me != null && !b.top.take(_visibleRanks).any((r) => r.me)) ...[
            Center(child: Text('· · ·', style: AppText.display(28, color: AppColors.muted))),
            _Row(row: b.me!),
          ],
          if (b.me == null) const GiyaGuide(message: 'Answer a question in this period to join the board!'),
          Text('${b.players} ${b.players == 1 ? 'learner' : 'learners'} played in this period',
              textAlign: TextAlign.center, style: AppText.body(17, color: AppColors.muted, weight: FontWeight.w700)),
        ],
      ],
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.top});

  final List<LeaderboardRow> top;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    Widget place(LeaderboardRow r, double height, Color color) => Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(Icons.emoji_events_rounded, color: color, size: narrow ? 30 : 38),
              AvatarView(avatar: r.avatar ?? Avatar.starter, size: narrow ? 56 : 76, semanticLabel: r.name),
              const SizedBox(height: 6),
              Text(r.me ? '${r.name} (you)' : r.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(narrow ? 16 : 19, weight: FontWeight.w900)),
              Text('${r.xp} XP', style: AppText.body(narrow ? 14 : 16, color: AppColors.muted, weight: FontWeight.w800)),
              const SizedBox(height: 6),
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  border: r.me ? Border.all(color: AppColors.teal, width: 4) : null,
                ),
                alignment: Alignment.center,
                child: Text('${r.rank}', style: AppText.display(narrow ? 30 : 40, color: Colors.white)),
              ),
            ],
          ),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        place(top[1], narrow ? 70 : 90, const Color(0xFF9AA5B8)),
        const SizedBox(width: 10),
        place(top[0], narrow ? 100 : 130, AppColors.yellowDark),
        const SizedBox(width: 10),
        place(top[2], narrow ? 50 : 66, const Color(0xFFC07A45)),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row});

  final LeaderboardRow row;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: row.me ? AppColors.tealLight : AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: row.me ? AppColors.teal : AppColors.line, width: 3),
      ),
      child: Row(
        children: [
          SizedBox(width: 44, child: Text('${row.rank}', style: AppText.display(26, color: AppColors.muted))),
          AvatarView(avatar: row.avatar ?? Avatar.starter, size: 48, semanticLabel: row.name),
          const SizedBox(width: 14),
          Expanded(child: Text(row.me ? '${row.name} (you)' : row.name, style: AppText.body(20, weight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
          Text('${row.xp} XP', style: AppText.body(18, color: AppColors.purple, weight: FontWeight.w900)),
        ],
      ),
    );
  }
}
