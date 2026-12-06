import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/admin_models.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

enum _Period { daily, weekly, monthly }

class AdminLeaderboardScreen extends StatefulWidget {
  const AdminLeaderboardScreen({super.key, this.showClassExport = false});

  final bool showClassExport;

  @override
  State<AdminLeaderboardScreen> createState() => _AdminLeaderboardScreenState();
}

class _AdminLeaderboardScreenState extends State<AdminLeaderboardScreen> {
  _Period _period = _Period.weekly;
  ProgressLeaderboard? _board;
  Object? _error;
  bool _exporting = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _load(_period);
  }

  Future<void> _load(_Period period) async {
    final version = ++_loadVersion;
    setState(() {
      _period = period;
      _board = null;
      _error = null;
    });
    try {
      final board = await Services.api.adminProgressLeaderboard(period.name);
      if (mounted && _loadVersion == version) setState(() => _board = board);
    } catch (e) {
      if (!mounted || _loadVersion != version) return;
      setState(() => _error = e);
      await showAdminError(context, e);
    }
  }

  Future<void> _export({bool csv = false}) async {
    if (_exporting) return;
    final period = _period;
    setState(() => _exporting = true);
    try {
      final url = await Services.api.progressReportUrl(period.name, csv: csv);
      final opened = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication, webOnlyWindowName: '_self');
      if (mounted) {
        showAdminMessage(context, opened
            ? (csv ? 'Open the CSV in Excel or Google Sheets.' : 'Open the downloaded report and print it or save it as PDF.')
            : 'Could not open the report download.');
      }
    } catch (e) {
      if (mounted) await showAdminError(context, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    return IgiyaPage(
      children: [
        const TopBar(title: 'Learner leaderboard and reports'),
        DropdownButton<_Period>(
          value: _period,
          isExpanded: true,
          items: [
            for (final period in _Period.values)
              DropdownMenuItem(value: period, child: Text(switch (period) {
                _Period.daily => 'Daily',
                _Period.weekly => 'Weekly',
                _Period.monthly => 'Monthly',
              })),
          ],
          onChanged: (period) { if (period != null) _load(period); },
        ),
        if (widget.showClassExport)
          OutlinedButton.icon(
            onPressed: () => downloadReport(context),
            icon: const Icon(Icons.table_chart_outlined),
            label: const Text('Download all-time class CSV'),
          ),
        if (_error != null)
          IgiyaCard(
            child: Column(
              children: [
                Text('Could not load progress. $_error'),
                TextButton(onPressed: () => _load(_period), child: const Text('Try again')),
              ],
            ),
          )
        else if (board == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          Row(
            children: [
              Expanded(child: Text(board.start == board.end ? board.start : '${board.start} to ${board.end}')),
              IconButton(
                tooltip: 'Refresh',
                onPressed: () => _load(_period),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          BigButton(
            label: _exporting ? 'Opening…' : 'Download printable report',
            icon: Icons.print_outlined,
            onPressed: _exporting ? null : () => _export(),
            height: 64,
            fontSize: 20,
          ),
          OutlinedButton.icon(
            onPressed: _exporting ? null : () => _export(csv: true),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Download CSV'),
          ),
          if (board.rows.isEmpty)
            const IgiyaCard(child: Text('No learner activity recorded for this period.'))
          else
            IgiyaCard(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Rank'), numeric: true),
                    DataColumn(label: Text('Learner')),
                    DataColumn(label: Text('XP'), numeric: true),
                    DataColumn(label: Text('Answers'), numeric: true),
                    DataColumn(label: Text('Correct'), numeric: true),
                    DataColumn(label: Text('Words viewed'), numeric: true),
                    DataColumn(label: Text('Days active'), numeric: true),
                  ],
                  rows: [
                    for (final row in board.rows)
                      DataRow(cells: [
                        DataCell(Text('${row.rank}')),
                        DataCell(Text(row.name)),
                        DataCell(Text('${row.xp}', style: AppText.body(16, weight: FontWeight.w800))),
                        DataCell(Text('${row.answers}')),
                        DataCell(Text('${row.correct}')),
                        DataCell(Text('${row.wordsViewed}')),
                        DataCell(Text('${row.daysActive}')),
                      ]),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
