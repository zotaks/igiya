import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/models/models.dart';
import 'package:igiya_alpha/screens/word_map_screen.dart';
import 'package:igiya_alpha/services/audio_service.dart' show MusicTrack;
import 'package:igiya_alpha/services/game_service.dart';

void main() {
  group('Experience level (How much Pangasinan do you know?)', () {
    test('new learners start at level 1 with 3 choices and hints', () {
      final e = ExperienceLevel.of('new');
      expect(e.choices, 3);
      expect(e.hints, isTrue);
    });
    test('fluent speakers get more choices without hints', () {
      final e = ExperienceLevel.of('fluent');
      expect(e.choices, 4);
      expect(e.hints, isFalse);
    });
    test('unknown or missing level counts as new', () {
      expect(ExperienceLevel.of(null).key, 'new');
      expect(ExperienceLevel.of('expert').key, 'new');
    });
  });

  test('Word Map unlocks only after consecutive passes', () {
    expect(WordMap.openUpTo({}), 1);
    expect(WordMap.openUpTo({1: 0, 3: 3}), 1);
    expect(WordMap.openUpTo({1: 2, 3: 3}), 2);
    expect(WordMap.openUpTo({1: 3, 2: 2, 3: 1}), 4);
  });

  group('Avatar shop', () {
    test('a shop color opens only when bought', () {
      final red = avatarChoices[AvatarPart.shirt]!.firstWhere((c) => c.id == 'red');
      expect(red.unlock!.inShop, isTrue);
      expect(red.unlock!.price, 30);
      expect(red.shopKey(AvatarPart.shirt), 'shirt:red');
      expect(red.isOpen({}, AvatarPart.shirt), isFalse);
      expect(red.isOpen({'shirt:red'}, AvatarPart.shirt), isTrue);
    });
    test('bought items do not count as badges', () {
      final gold = avatarChoices[AvatarPart.frame]!.firstWhere((c) => c.id == 'gold');
      expect(gold.isOpen({'shirt:red', 'bg:ocean', 'bg:peach', 'shirt:gold', 'a'}), isFalse);
    });
    test('prices match the server list (game_lib.php SHOP_ITEMS)', () {
      const server = {
        'shirt:red': 30, 'shirt:black': 50, 'shirt:gold': 100,
        'hair_color:green': 60, 'hair_color:purple': 60,
        'bg:ocean': 40, 'bg:peach': 40, 'bg:forest': 60, 'bg:galaxy': 80,
      };
      final app = {
        for (final p in AvatarPart.values)
          for (final c in avatarChoices[p]!)
            if (c.unlock?.inShop ?? false) c.shopKey(p): c.unlock!.price,
      };
      expect(app, server);
    });
  });

  test('game summary from progress.php', () {
    final g = GameSummary.fromJson({
      'experience': 'some',
      'xp': 65,
      'xp_week': 65,
      'coins': 15,
      'owned': ['shirt:red'],
      'streak': {'current': 3, 'best': 5, 'today': true},
      'map': {'1': 3, '2': 1},
    });
    expect(g.streak, 3);
    expect(g.bestStreak, 5);
    expect(g.playedToday, isTrue);
    expect(g.mapStars, {1: 3, 2: 1});
    expect(g.owned, ['shirt:red']);
  });

  test('background music files are in the app and loop-friendly WAV', () {
    for (final t in MusicTrack.values) {
      final f = File('assets/${t.asset}');
      expect(f.existsSync(), isTrue, reason: t.asset);
      final head = f.readAsBytesSync().sublist(0, 12);
      expect(String.fromCharCodes(head.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(head.sublist(8, 12)), 'WAVE');
    }
  });
}
