import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/services/settings_service.dart';
import 'package:igiya_alpha/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:igiya_alpha/screens/quiz_levels_screen.dart';
import 'package:igiya_alpha/widgets/common.dart';
import 'package:igiya_alpha/widgets/word_widgets.dart';

void main() {
  test('Settings are saved and can be reset', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    expect(s.voiceVolume, 1.0);
    expect(s.textSize, AppTextSize.normal);

    await s.setClickVolume(0);
    await s.setTextSize(AppTextSize.big);
    await s.setDecorations(false);
    await s.setAnimations(false);
    expect(s.clickVolume, 0);
    expect(s.textSize, AppTextSize.big);
    expect(AppLook.decorations, isFalse);
    expect(AppLook.duration(80), Duration.zero);

    await s.reset();
    expect(s.clickVolume, 0.5);
    expect(s.musicVolume, 0.35);
    expect(s.textSize, AppTextSize.normal);
    expect(AppLook.decorations, isTrue);
    expect(AppLook.animations, isTrue);
  });

  test('Quiz levels have a time limit', () {
    expect(QuizLevel.easy.timeLabel, '1:30 min');
    expect(QuizLevel.medium.timeLabel, '2 min');
    expect(QuizLevel.hard.timeLabel, '2:30 min');
  });

  testWidgets('Menu card shows its badge and reacts to taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MenuCard(
          title: 'Easy',
          subtitle: 'Look at the picture, pick the word',
          icon: const Icon(Icons.star_rounded),
          color: Colors.green,
          edge: Colors.green.shade900,
          badge: 'Best: 5 / 5',
          onTap: () => taps++,
        ),
      ),
    ));
    expect(find.text('Best: 5 / 5'), findsOneWidget);
    await tester.tap(find.text('Easy'));
    expect(taps, 1);
  });

  testWidgets('Choice tile shows a check mark when right', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChoiceTile(
          semanticLabel: 'dog',
          state: ChoiceState.right,
          onTap: () {},
          child: const Text('aso'),
        ),
      ),
    ));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });
}
