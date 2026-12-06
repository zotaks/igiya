import 'package:flutter/material.dart';

import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/owl.dart';
import '../widgets/responsive.dart';
import 'animal_sounds_screen.dart';
import 'build_word_screen.dart';
import 'listen_find_screen.dart';
import 'loading_view.dart';
import 'memory_match_screen.dart';
import 'say_it_screen.dart';
import 'smart_review_screen.dart';
import 'yes_no_screen.dart';

class ActivitiesScreen extends StatelessWidget {
  const ActivitiesScreen({super.key, this.offlinePractice = false});

  final bool offlinePractice;

  @override
  Widget build(BuildContext context) {
    void open(Widget s) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => s));
    return WordsLoader(
      builder: (context) => IgiyaPage(
      fit: true,
        children: [
          const TopBar(title: 'Activities'),
          GiyaGuide(message: offlinePractice ? 'Listen, match pictures, and build words.' : 'Listen → recognise → build → speak. Review what you missed!'),
          // One column on a phone, two upright on a tablet, three sideways.
          AdaptiveGrid(
            minItemWidth: 330,
            maxColumns: 3,
            spacing: 24,
            runSpacing: 28,
            children: [
              MenuCard(
                title: 'Listen & Find',
                subtitle: 'Hear a word, tap the picture',
                icon: const Icon(Icons.headphones_rounded, color: AppColors.aqua, size: 60),
                color: AppColors.teal,
                edge: AppColors.tealDark,
                onTap: () => open(const ListenFindScreen()),
              ),
              MenuCard(
                title: 'Yes or No',
                subtitle: 'Is it the right word?',
                icon: const Text('👍', style: TextStyle(fontSize: 56)),
                color: AppColors.green,
                edge: AppColors.greenDark,
                badge: 'New',
                badgeColor: AppColors.yellow,
                badgeTextColor: AppColors.onBright,
                onTap: () => open(const YesNoScreen()),
              ),
              MenuCard(
                title: 'Memory Match',
                subtitle: 'Find each picture and its word',
                icon: const Text('🃏', style: TextStyle(fontSize: 56)),
                color: AppColors.purple,
                edge: AppColors.purpleDark,
                badge: 'New',
                badgeColor: AppColors.yellow,
                badgeTextColor: AppColors.onBright,
                onTap: () => open(const MemoryMatchScreen()),
              ),
              MenuCard(
                title: 'Build the Word',
                subtitle: 'Put the syllables in order',
                icon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _chip('ba', AppColors.orangeLight, AppColors.medium),
                    const SizedBox(width: 4),
                    _chip('to', AppColors.blueLight, AppColors.blueInk),
                  ],
                ),
                color: AppColors.yellow,
                edge: AppColors.yellowDark,
                textColor: AppColors.onBright,
                arrowColor: AppColors.yellowArrow,
                onTap: () => open(const BuildWordScreen()),
              ),
              if (!offlinePractice) MenuCard(
                title: 'Say It!',
                subtitle: 'Read the word out loud',
                icon: const Icon(Icons.mic_rounded, color: AppColors.pink, size: 60),
                color: AppColors.pink,
                edge: AppColors.pinkDark,
                onTap: () => open(const SayItScreen()),
              ),
              MenuCard(
                title: 'Animal Sounds',
                subtitle: 'Hear it, find it, then name it',
                icon: const Text('🐓', style: TextStyle(fontSize: 56)),
                color: AppColors.orange,
                edge: AppColors.orangeDark,
                badge: 'New',
                badgeColor: AppColors.yellow,
                badgeTextColor: AppColors.onBright,
                onTap: () => open(const AnimalSoundsScreen()),
              ),
              if (!offlinePractice) MenuCard(
                title: 'Smart Review',
                subtitle: 'Find the missing syllable',
                icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.purple, size: 60),
                color: AppColors.purple,
                edge: AppColors.purpleDark,
                badge: 'AI',
                badgeColor: AppColors.yellow,
                badgeTextColor: AppColors.onBright,
                onTap: () => open(const SmartReviewScreen()),
              ),

            ],
          ),
          if (!offlinePractice) Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(color: AppColors.tealLight, borderRadius: BorderRadius.circular(28)),
            child: Row(
              children: [
                const Text('💡', style: TextStyle(fontSize: 36)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Say It! and Smart Review need the iGiya server. The other games also work offline.',
                    style: AppText.body(19, color: AppColors.tealDark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(t, style: AppText.display(30, color: fg)),
      );
}

/// Shown after the rounds of a game: Giya, confetti, stars and the score.
class RoundsDoneView extends StatelessWidget {
  const RoundsDoneView({super.key, required this.title, required this.score, required this.total, required this.onPlayAgain});

  final String title;
  final int score;
  final int total;
  final VoidCallback onPlayAgain;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final name = Services.session.student?.name.split(' ').first ?? '';
    final great = score >= total - 1;
    return IgiyaPage(
      fit: true,
      children: [
        TopBar(title: title),
        SizedBox(
          height: narrow ? 150 : 190,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (AppLook.decorations) ..._confetti(),
              Owl(size: narrow ? 130 : 170),
            ],
          ),
        ),
        IgiyaCard(
          padding: EdgeInsets.symmetric(horizontal: 28, vertical: narrow ? 28 : 40),
          child: Column(
            children: [
              FittedBox(child: Text(great ? 'Maong!' : 'Good try!', style: AppText.display(narrow ? 64 : 88))),
              const SizedBox(height: 8),
              Text(
                great ? 'Great job${name.isEmpty ? '' : ', $name'}!' : 'Keep practicing${name.isEmpty ? '' : ', $name'}!',
                style: AppText.body(24, color: AppColors.tealDark, weight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              StarRow(filled: score, total: total, size: narrow ? 48 : 64),
              const SizedBox(height: 16),
              Text('You got $score of $total right.', style: AppText.body(narrow ? 22 : 28, color: AppColors.muted, weight: FontWeight.w800)),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(child: BigButton(label: 'Activities', color: Colors.white, edge: AppColors.line, onPressed: () => Navigator.of(context).pop())),
            const SizedBox(width: 20),
            Expanded(child: BigButton(label: 'Play again', icon: Icons.replay_rounded, onPressed: onPlayAgain)),
          ],
        ),
      ],
    );
  }

  List<Widget> _confetti() {
    const pieces = [
      (Color(0xFFFF8A3D), -0.42, -0.6, 0.3),
      (Color(0xFF22B8A7), 0.4, -0.75, -0.5),
      (Color(0xFFFF6F91), -0.32, 0.55, 0.8),
      (Color(0xFF7B61FF), 0.36, 0.45, -0.2),
      (Color(0xFF4CC46A), -0.22, -0.9, -0.7),
      (Color(0xFFFFC93C), 0.25, 0.85, 0.4),
      (Color(0xFF4C8DFF), -0.5, 0.05, 0.6),
      (Color(0xFFFF6F91), 0.5, -0.1, -0.9),
    ];
    return [
      for (final (color, x, y, turn) in pieces)
        Align(
          alignment: Alignment(x, y),
          child: Transform.rotate(
            angle: turn,
            child: Container(width: 14, height: 24, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5))),
          ),
        ),
    ];
  }
}
