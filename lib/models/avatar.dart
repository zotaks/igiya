/// The learner's own avatar ("build a kid"): Home → tap the avatar.
///
/// Saved on the server (students.avatar) as short names, e.g.
/// {"skin": "s3", "hair": "curly", "hair_color": "black", "eyes": "happy", "mouth": "smile",
///  "shirt": "teal", "hat": "crown", "item": "glasses", "bg": "sky", "frame": "gold"}.
/// Some choices open with badges (see [AvatarUnlock]), so achievements show on the avatar.
/// This file has no Flutter imports: colors are ARGB ints (lib/widgets/avatar_widgets.dart draws it).
library;

/// One part of the avatar the learner can change.
enum AvatarPart {
  skin('skin', 'Skin', '🖐️'),
  hair('hair', 'Hair', '💇'),
  hairColor('hair_color', 'Hair color', '🎨'),
  eyes('eyes', 'Eyes', '👀'),
  mouth('mouth', 'Mouth', '😄'),
  shirt('shirt', 'Shirt', '👕'),
  hat('hat', 'Hat', '🧢'),
  item('item', 'Extra', '🕶️'),
  bg('bg', 'Background', '🖼️'),
  frame('frame', 'Frame', '🏅');

  const AvatarPart(this.key, this.label, this.emoji);

  /// The key saved on the server.
  final String key;
  final String label;
  final String emoji;
}

/// What a learner needs to use a choice: a badge, a number of badges, or coins (the avatar shop).
class AvatarUnlock {
  const AvatarUnlock({this.badge, this.badges = 0, required this.hint, this.price = 0});

  /// Bought with coins in the avatar shop: the price (the same list is on the server, game_lib.php SHOP_ITEMS).
  const AvatarUnlock.shop(int coins) : this(price: coins, hint: 'Buy it for $coins coins');

  /// Coins to buy it (0: not in the shop).
  final int price;
  bool get inShop => price > 0;

  /// Badge key from the server (e.g. 'quest_legend'), or null.
  final String? badge;

  /// How many badges the learner must have earned.
  final int badges;

  /// Shown on a locked choice, e.g. "Earn the Quest legend badge".
  final String hint;

  /// [earned]: badge keys, plus bought shop items as "part:choice" (e.g. "shirt:red").
  bool isOpen(Set<String> earned, {String? item}) {
    if (inShop) return item != null && earned.contains(item);
    return (badge == null || earned.contains(badge)) && earned.where((k) => !k.contains(':')).length >= badges;
  }
}

/// One choice of a part, e.g. hair "curly" or shirt "teal".
class AvatarChoice {
  const AvatarChoice(this.id, this.label, {this.color, this.unlock});

  final String id;
  final String label;

  /// ARGB color for color choices (skin, hair color, shirt, background).
  final int? color;
  final AvatarUnlock? unlock;

  bool isOpen(Set<String> earnedBadges, [AvatarPart? part]) =>
      unlock == null || unlock!.isOpen(earnedBadges, item: part == null ? null : shopKey(part));

  /// The shop item key, e.g. "shirt:red".
  String shopKey(AvatarPart part) => '${part.key}:$id';
}

/// Every choice of every part. The first choice of each part is the starting one.
const avatarChoices = <AvatarPart, List<AvatarChoice>>{
  AvatarPart.skin: [
    AvatarChoice('s3', 'Kayumanggi', color: 0xFFE0AC7E),
    AvatarChoice('s1', 'Light', color: 0xFFFBE0C8),
    AvatarChoice('s2', 'Fair', color: 0xFFF2C9A0),
    AvatarChoice('s4', 'Tan', color: 0xFFC68A5A),
    AvatarChoice('s5', 'Brown', color: 0xFF9C6438),
    AvatarChoice('s6', 'Dark', color: 0xFF6E4423),
  ],
  AvatarPart.hair: [
    AvatarChoice('short', 'Short'),
    AvatarChoice('side', 'Side part'),
    AvatarChoice('curly', 'Curly'),
    AvatarChoice('long', 'Long'),
    AvatarChoice('bun', 'Bun'),
    AvatarChoice('pigtails', 'Pigtails'),
    AvatarChoice('spiky', 'Spiky'),
    AvatarChoice('none', 'No hair'),
  ],
  AvatarPart.hairColor: [
    AvatarChoice('black', 'Black', color: 0xFF2B2522),
    AvatarChoice('brown', 'Brown', color: 0xFF5C3A21),
    AvatarChoice('auburn', 'Auburn', color: 0xFF8E3B1F),
    AvatarChoice('blonde', 'Blonde', color: 0xFFD9A94A),
    AvatarChoice('gray', 'Gray', color: 0xFF9A9A9A),
    AvatarChoice('blue', 'Blue', color: 0xFF3B6FE0, unlock: AvatarUnlock(badges: 3, hint: 'Earn 3 badges')),
    AvatarChoice('pink', 'Pink', color: 0xFFE0609A, unlock: AvatarUnlock(badges: 5, hint: 'Earn 5 badges')),
    AvatarChoice('green', 'Green', color: 0xFF2E8B47, unlock: AvatarUnlock.shop(60)),
    AvatarChoice('purple', 'Purple', color: 0xFF7B61FF, unlock: AvatarUnlock.shop(60)),
  ],
  AvatarPart.eyes: [
    AvatarChoice('round', 'Round'),
    AvatarChoice('happy', 'Happy'),
    AvatarChoice('wink', 'Wink'),
    AvatarChoice('sparkle', 'Sparkle', unlock: AvatarUnlock(badge: 'streak3', hint: 'Earn the On fire badge')),
  ],
  AvatarPart.mouth: [
    AvatarChoice('smile', 'Smile'),
    AvatarChoice('grin', 'Big smile'),
    AvatarChoice('wow', 'Wow'),
    AvatarChoice('tongue', 'Silly'),
  ],
  AvatarPart.shirt: [
    AvatarChoice('teal', 'Teal', color: 0xFF138A7E),
    AvatarChoice('yellow', 'Yellow', color: 0xFFFFC93C),
    AvatarChoice('pink', 'Pink', color: 0xFFD94570),
    AvatarChoice('purple', 'Purple', color: 0xFF6A4FE0),
    AvatarChoice('orange', 'Orange', color: 0xFFE06A1B),
    AvatarChoice('green', 'Green', color: 0xFF2E8B47),
    AvatarChoice('blue', 'Blue', color: 0xFF4C8DFF),
    AvatarChoice('star', 'Star shirt', color: 0xFF2D2A4A, unlock: AvatarUnlock(badge: 'quest_day', hint: 'Earn the Quest starter badge')),
    AvatarChoice('red', 'Red', color: 0xFFE5394B, unlock: AvatarUnlock.shop(30)),
    AvatarChoice('black', 'Black', color: 0xFF222222, unlock: AvatarUnlock.shop(50)),
    AvatarChoice('gold', 'Gold', color: 0xFFE0A800, unlock: AvatarUnlock.shop(100)),
  ],
  AvatarPart.hat: [
    AvatarChoice('none', 'No hat'),
    AvatarChoice('cap', 'Cap'),
    AvatarChoice('headband', 'Headband'),
    AvatarChoice('flower', 'Flower'),
    AvatarChoice('grad', 'Graduation cap', unlock: AvatarUnlock(badge: 'level_master', hint: 'Earn the Level master badge')),
    AvatarChoice('crown', 'Crown', unlock: AvatarUnlock(badge: 'quest_legend', hint: 'Earn the Quest legend badge')),
  ],
  AvatarPart.item: [
    AvatarChoice('none', 'Nothing'),
    AvatarChoice('glasses', 'Glasses'),
    AvatarChoice('sunglasses', 'Sunglasses', unlock: AvatarUnlock(badge: 'quest_week', hint: 'Earn the Weekly champion badge')),
    AvatarChoice('medal', 'Medal', unlock: AvatarUnlock(badges: 8, hint: 'Earn 8 badges')),
  ],
  AvatarPart.bg: [
    AvatarChoice('cream', 'Cream', color: 0xFFFDF1CC),
    AvatarChoice('sky', 'Sky', color: 0xFFDDE8FF),
    AvatarChoice('mint', 'Mint', color: 0xFFD5F3EF),
    AvatarChoice('rose', 'Rose', color: 0xFFFFE3EA),
    AvatarChoice('lilac', 'Lilac', color: 0xFFE6E0FF),
    AvatarChoice('sun', 'Sunny', color: 0xFFFFE8A3),
    AvatarChoice('night', 'Night sky', color: 0xFF2D2A4A, unlock: AvatarUnlock(badge: 'quest_hero', hint: 'Earn the Quest hero badge')),
    AvatarChoice('ocean', 'Ocean', color: 0xFF9AD7F5, unlock: AvatarUnlock.shop(40)),
    AvatarChoice('peach', 'Peach', color: 0xFFFFD8C2, unlock: AvatarUnlock.shop(40)),
    AvatarChoice('forest', 'Forest', color: 0xFFB9E4B0, unlock: AvatarUnlock.shop(60)),
    AvatarChoice('galaxy', 'Galaxy', color: 0xFF3B2A6E, unlock: AvatarUnlock.shop(80)),
  ],
  AvatarPart.frame: [
    AvatarChoice('none', 'No frame'),
    AvatarChoice('gold', 'Gold', unlock: AvatarUnlock(badges: 5, hint: 'Earn 5 badges')),
    AvatarChoice('rainbow', 'Rainbow', unlock: AvatarUnlock(badges: 10, hint: 'Earn 10 badges')),
  ],
};

class Avatar {
  const Avatar({
    this.skin = 's3',
    this.hair = 'short',
    this.hairColor = 'black',
    this.eyes = 'round',
    this.mouth = 'smile',
    this.shirt = 'teal',
    this.hat = 'none',
    this.item = 'none',
    this.bg = 'cream',
    this.frame = 'none',
  });

  final String skin;
  final String hair;
  final String hairColor;
  final String eyes;
  final String mouth;
  final String shirt;
  final String hat;
  final String item;
  final String bg;
  final String frame;

  /// The avatar every learner starts with.
  static const starter = Avatar();

  String valueOf(AvatarPart part) => switch (part) {
        AvatarPart.skin => skin,
        AvatarPart.hair => hair,
        AvatarPart.hairColor => hairColor,
        AvatarPart.eyes => eyes,
        AvatarPart.mouth => mouth,
        AvatarPart.shirt => shirt,
        AvatarPart.hat => hat,
        AvatarPart.item => item,
        AvatarPart.bg => bg,
        AvatarPart.frame => frame,
      };

  /// The same avatar with one part changed.
  Avatar withPart(AvatarPart part, String value) => Avatar(
        skin: part == AvatarPart.skin ? value : skin,
        hair: part == AvatarPart.hair ? value : hair,
        hairColor: part == AvatarPart.hairColor ? value : hairColor,
        eyes: part == AvatarPart.eyes ? value : eyes,
        mouth: part == AvatarPart.mouth ? value : mouth,
        shirt: part == AvatarPart.shirt ? value : shirt,
        hat: part == AvatarPart.hat ? value : hat,
        item: part == AvatarPart.item ? value : item,
        bg: part == AvatarPart.bg ? value : bg,
        frame: part == AvatarPart.frame ? value : frame,
      );

  /// The chosen [AvatarChoice] of a part (the first one if the saved name is unknown).
  AvatarChoice choiceOf(AvatarPart part) {
    final list = avatarChoices[part]!;
    final id = valueOf(part);
    return list.firstWhere((c) => c.id == id, orElse: () => list.first);
  }

  /// Unknown or misspelled names fall back to the starting choice, so an older or newer
  /// app never shows a broken avatar.
  factory Avatar.fromJson(Map<String, dynamic> j) {
    String pick(AvatarPart part) {
      final v = '${j[part.key] ?? ''}';
      final list = avatarChoices[part]!;
      return list.any((c) => c.id == v) ? v : list.first.id;
    }

    return Avatar(
      skin: pick(AvatarPart.skin),
      hair: pick(AvatarPart.hair),
      hairColor: pick(AvatarPart.hairColor),
      eyes: pick(AvatarPart.eyes),
      mouth: pick(AvatarPart.mouth),
      shirt: pick(AvatarPart.shirt),
      hat: pick(AvatarPart.hat),
      item: pick(AvatarPart.item),
      bg: pick(AvatarPart.bg),
      frame: pick(AvatarPart.frame),
    );
  }

  Map<String, dynamic> toJson() => {for (final p in AvatarPart.values) p.key: valueOf(p)};

  /// Locked choices this avatar uses (e.g. after a teacher reset the learner's progress)
  /// are swapped for the starting choice.
  Avatar onlyOpen(Set<String> earnedBadges) {
    var a = this;
    for (final p in AvatarPart.values) {
      if (!a.choiceOf(p).isOpen(earnedBadges, p)) a = a.withPart(p, avatarChoices[p]!.first.id);
    }
    return a;
  }

  @override
  bool operator ==(Object other) => other is Avatar && AvatarPart.values.every((p) => other.valueOf(p) == valueOf(p));

  @override
  int get hashCode => Object.hashAll(AvatarPart.values.map(valueOf));
}
