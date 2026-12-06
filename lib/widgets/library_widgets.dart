import 'package:flutter/material.dart';

import '../models/word_bank_models.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import 'common.dart';

String formatCount(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// Live lesson and ready-to-add counts shared by the Teacher Dashboard and Word bank.
/// Recording coverage summaries are hidden; recording tools and counts remain available elsewhere.
class LibraryPills extends StatefulWidget {
  const LibraryPills({super.key, this.counts});

  /// Already known (e.g. from the overview); else they are fetched.
  final LibraryCounts? counts;

  @override
  State<LibraryPills> createState() => _LibraryPillsState();
}

class _LibraryPillsState extends State<LibraryPills> {
  late final Future<LibraryCounts?> _future = widget.counts != null
      ? Future.value(widget.counts)
      : Services.api.libraryCounts().then<LibraryCounts?>((c) => c).catchError((_) => null);

  @override
  Widget build(BuildContext context) => FutureBuilder<LibraryCounts?>(
        future: _future,
        builder: (context, snap) {
          final c = widget.counts ?? snap.data;
          if (c == null) return const SizedBox.shrink();
          return Wrap(spacing: 12, runSpacing: 12, children: [
            Pill('${formatCount(c.inLessons)} words in lessons', background: AppColors.purpleLight, color: AppColors.purpleDark),
            if (c.bankRecorded > 0)
              Pill('${formatCount(c.bankRecorded)} recorded, ready to add', background: AppColors.tealLight, color: AppColors.tealDark),
          ]);
        },
      );
}

/// Learners (My Progress): how many words iGiya has now and how many more are coming once a native speaker
/// records them. Hidden when the server can't be reached (offline practice).
class LibraryCard extends StatefulWidget {
  const LibraryCard({super.key});

  @override
  State<LibraryCard> createState() => _LibraryCardState();
}

class _LibraryCardState extends State<LibraryCard> {
  late final Future<LibraryCounts?> _future =
      Services.api.libraryCounts().then<LibraryCounts?>((c) => c).catchError((_) => null);

  @override
  Widget build(BuildContext context) => FutureBuilder<LibraryCounts?>(
        future: _future,
        builder: (context, snap) {
          final c = snap.data;
          if (c == null) return const SizedBox.shrink();
          final coming = c.bankPending;
          return IgiyaCard(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const Text('📚', style: TextStyle(fontSize: 44)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${formatCount(c.inLessons)} words to learn', style: AppText.display(26)),
                      Text(
                        coming > 0
                            ? '${formatCount(coming)} more ${coming == 1 ? 'word is' : 'words are'} coming soon: '
                                'they are waiting for a native speaker to record ${coming == 1 ? 'it' : 'them'}.'
                            : '${formatCount(c.withNativeVoice)} of them are said by a native speaker.',
                        style: AppText.body(17, color: AppColors.muted, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}
