import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'owl.dart';

/// A friendly pop-up with Giya: "🔒 Medium is locked …" or "🔓 Body is open!".
Future<void> showGiyaDialog(BuildContext context, {required String emoji, required String title, required String message, String button = 'OK!'}) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final narrow = MediaQuery.sizeOf(context).width < 520;
      return Dialog(
        backgroundColor: AppColors.card,
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: SingleChildScrollView(
            child: Padding(
            padding: EdgeInsets.all(narrow ? 22 : 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Owl(size: narrow ? 70 : 90),
                    const SizedBox(width: 10),
                    Text(emoji, style: TextStyle(fontSize: narrow ? 48 : 60)),
                  ],
                ),
                const SizedBox(height: 12),
                Text(title, textAlign: TextAlign.center, style: AppText.display(narrow ? 28 : 34)),
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center, style: AppText.body(narrow ? 18 : 20, color: AppColors.muted, weight: FontWeight.w700)),
                const SizedBox(height: 22),
                BigButton(label: button, onPressed: () => Navigator.of(context).pop(), height: 66, fontSize: 24),
              ],
            ),
          ),
          ),
        ),
      );
    },
  );
}

/// Explains why a quiz level is locked.
Future<void> showLevelLocked(BuildContext context, String levelLabel) {
  final needs = Services.locks.levelNeeds(levelLabel.toLowerCase()) ?? 'the level before';
  return showGiyaDialog(
    context,
    emoji: '🔒',
    title: '$levelLabel is locked',
    message: 'Pass the $needs quiz with ${Services.locks.passRate}% or more to open it. You can do it!',
  );
}

/// Explains why a Learn Words topic is locked.
Future<void> showTopicLocked(BuildContext context, Topic topic) {
  final needs = Services.locks.topicNeeds(topic.id) ?? 'the topic before';
  return showGiyaDialog(
    context,
    emoji: '🔒',
    title: '${topic.name} is locked',
    message: 'Look at most of the word cards in $needs first. Then ${topic.name} opens!',
  );
}

/// Celebrates levels/topics that just opened (if any).
Future<void> celebrateUnlocked(BuildContext context) async {
  final names = Services.locks.takeNewlyUnlocked();
  if (names.isEmpty || !context.mounted) return;
  Services.audio.right();
  // Avoid listing every unlocked lesson: a bulk unlock can include 100+ topics.
  final single = names.length == 1;
  await showGiyaDialog(
    context,
    emoji: '🔓',
    title: single ? 'New level unlocked!' : 'New levels unlocked!',
    message: single
        ? '${names.first} is now available. Enjoy learning!'
        : 'More lessons and quizzes are now available. You can explore them anytime!',
    button: 'Close',
  );
}
