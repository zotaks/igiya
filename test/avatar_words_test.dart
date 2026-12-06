import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/widgets/avatar_widgets.dart';
import 'package:igiya_alpha/widgets/word_widgets.dart';

void main() {
  group('Avatar', () {
    test('saves the same keys the server accepts (AVATAR_KEYS in db.php)', () {
      expect(Avatar.starter.toJson().keys.toSet(),
          {'skin', 'hair', 'hair_color', 'eyes', 'mouth', 'shirt', 'hat', 'item', 'bg', 'frame'});
    });

    test('unknown or missing names fall back to the starting choice', () {
      final a = Avatar.fromJson({'hair': 'curly', 'hat': 'jetpack', 'skin': 's5'});
      expect(a.hair, 'curly');
      expect(a.skin, 's5');
      expect(a.hat, 'none');
      expect(a.shirt, Avatar.starter.shirt);
      expect(Avatar.fromJson(a.toJson()), a);
    });

    test('badge choices are locked until the badge is earned', () {
      final crown = avatarChoices[AvatarPart.hat]!.firstWhere((c) => c.id == 'crown');
      expect(crown.isOpen({}), isFalse);
      expect(crown.isOpen({'quest_legend'}), isTrue);
      final gold = avatarChoices[AvatarPart.frame]!.firstWhere((c) => c.id == 'gold');
      expect(gold.isOpen({'a', 'b', 'c', 'd'}), isFalse);
      expect(gold.isOpen({'a', 'b', 'c', 'd', 'e'}), isTrue);
    });

    test('onlyOpen swaps locked choices for the starting ones', () {
      const a = Avatar(hat: 'crown', hair: 'bun', frame: 'rainbow');
      final b = a.onlyOpen({'quest_legend'});
      expect(b.hat, 'crown');
      expect(b.hair, 'bun');
      expect(b.frame, 'none');
    });

    test('every part has a free first choice', () {
      for (final p in AvatarPart.values) {
        expect(avatarChoices[p]!.first.unlock, isNull, reason: p.label);
      }
    });

    testWidgets('AvatarView and ProfileHeader draw', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            const AvatarView(avatar: Avatar(hair: 'pigtails', hat: 'crown', item: 'glasses', frame: 'gold', bg: 'night'), size: 120),
            ProfileHeader(name: 'Ana', avatar: Avatar.starter, onEditAvatar: () {}),
          ]),
        ),
      ));
      expect(find.text('Hi, Ana!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Words', () {
    const aso = Word(id: 1, topicId: 1, pangasinan: 'aso', syllables: ['a', 'so'], english: 'dog', picture: '🐶', stress: 2);

    test('pronunciation hint shows the stressed syllable in capitals', () {
      expect(aso.pronunciationHint, 'a·SO');
      const plain = Word(id: 2, topicId: 1, pangasinan: 'bato', syllables: ['ba', 'to'], english: 'stone');
      expect(plain.pronunciationHint, 'ba·to');
    });

    test('words without a picture are known', () {
      expect(aso.hasPicture, isTrue);
      const pay = Word(id: 3, topicId: 150, pangasinan: 'bayar', syllables: ['ba', 'yar'], english: 'to pay');
      expect(pay.hasPicture, isFalse);
    });

    test('the voice reads "say it like" and ë as e', () {
      const black = Word(id: 4, topicId: 5, pangasinan: 'andëkët', syllables: ['an', 'dë', 'kët'], english: 'black');
      expect(black.spokenText, 'andeket');
      final w = Word.fromJson({'word_id': 5, 'topic_id': 1, 'pangasinan': 'baley', 'syllables': 'ba-ley', 'english': 'house', 'say_as': 'ba-lay', 'stress': 2});
      expect(w.spokenText, 'ba-lay');
      expect(w.stress, 2);
    });

    testWidgets('a choice shows its small pronunciation line', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: ChoiceTile(state: ChoiceState.idle, onTap: () {}, semanticLabel: 'aso', hint: aso.pronunciationHint, child: const Text('aso')),
          ),
        ),
      ));
      expect(find.text('a·SO'), findsOneWidget);
      expect(find.text('aso'), findsOneWidget);
    });
  });
}
