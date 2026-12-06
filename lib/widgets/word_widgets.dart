import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../models/models.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import 'common.dart';

Color _hex(String hex) {
  final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0xCCCCCC;
  return Color(0xFF000000 | v);
}

/// 3D pictures for the emoji of the words (assets/images/pictures, from Microsoft's Fluent UI Emoji, MIT license):
/// the same clear, lifelike picture on every tablet, where a tablet's own emoji can look different or show as an
/// empty box. A family emoji is shown as its people side by side ("father": a man and a girl).
class PictureArt {
  PictureArt._();

  static Map<String, List<String>> _files = const {};

  /// Loads assets/data/picture_art.json (emoji → drawing). Call once at start.
  static Future<void> load() async {
    try {
      final raw = jsonDecode(await rootBundle.loadString('assets/data/picture_art.json')) as Map;
      _files = {for (final e in raw.entries) '${e.key}': [for (final f in e.value as List) '$f']};
    } catch (_) {
      _files = const {}; // the tablet's own emoji are used
    }
  }

  /// The drawings for [emoji] ("🧒🧒" → two), or null when one of them has no drawing.
  static List<String>? filesFor(String emoji) {
    if (_files.isEmpty) return null;
    final out = <String>[];
    for (final c in emoji.characters) {
      final f = _files[c];
      if (f == null) return null;
      out.addAll(f);
    }
    return out.isEmpty ? null : out;
  }
}

/// The picture for a word: your own image (assets/images), a color swatch,
/// a numeral, or an emoji. A word without a picture shows the word itself.
/// With [speakOnTap], tapping the picture says the word (its Pangasinan voice).
/// With [animalSoundOnTap] too, an animal word with a real recording (dog, rooster …) plays
/// the real animal sound instead (Learn Words); others still say the word.
class WordPicture extends StatelessWidget {
  const WordPicture({super.key, required this.word, this.size = 260, this.speakOnTap = false, this.animalSoundOnTap = false, this.hideAnswer = false});

  final Word word;
  final double size;
  final bool speakOnTap;
  final bool animalSoundOnTap;
  final bool hideAnswer;

  Future<void> _tap() async {
    if (animalSoundOnTap && await Services.audio.playAnimalSound(word)) return;
    await Services.audio.speak(word);
  }

  String? _semanticEmoji() {
    final e = word.english.toLowerCase();
    const choices = <String, String>{
      'dog': '🐕', 'cat': '🐈', 'chicken': '🐔', 'rooster': '🐓', 'bird': '🐦', 'fish': '🐟',
      'pig': '🐖', 'cow': '🐄', 'carabao': '🐃', 'buffalo': '🐃', 'goat': '🐐', 'horse': '🐎',
      'duck': '🦆', 'rat': '🐀', 'mouse': '🐁', 'snake': '🐍', 'frog': '🐸', 'crab': '🦀',
      'ant': '🐜', 'bee': '🐝', 'butterfly': '🦋', 'spider': '🕷️', 'egg': '🥚',
      'rice': '🌾', 'corn': '🌽', 'sugarcane': '🎋', 'cotton': '☁️', 'grass': '🌱', 'tree': '🌳',
      'flower': '🌸', 'leaf': '🍃', 'root': '🌱', 'coconut': '🥥', 'banana': '🍌', 'mango': '🥭',
      'apple': '🍎', 'orange': '🍊', 'watermelon': '🍉', 'grape': '🍇', 'pineapple': '🍍',
      'bread': '🍞', 'meat': '🥩', 'food': '🍲', 'water': '💧', 'milk': '🥛', 'coffee': '☕',
      'house': '🏠', 'roof': '🏠', 'door': '🚪', 'window': '🪟', 'table': '🪑', 'chair': '🪑',
      'bed': '🛏️', 'basket': '🧺', 'fence': '🚧', 'road': '🛣️', 'bridge': '🌉', 'school': '🏫',
      'church': '⛪', 'market': '🏪', 'hospital': '🏥', 'car': '🚗', 'bus': '🚌', 'boat': '🚤',
      'ship': '🚢', 'bicycle': '🚲', 'motorcycle': '🏍️', 'airplane': '✈️',
      'sun': '☀️', 'moon': '🌙', 'star': '⭐', 'cloud': '☁️', 'rain': '🌧️', 'wind': '💨',
      'fire': '🔥', 'smoke': '💨', 'river': '🏞️', 'sea': '🌊', 'mountain': '⛰️', 'sand': '🏖️',
      'soil': '🟫', 'stone': '🪨', 'wood': '🪵',
      'head': '🙂', 'hair': '💇', 'eye': '👁️', 'ear': '👂', 'nose': '👃', 'mouth': '👄',
      'tooth': '🦷', 'teeth': '🦷', 'tongue': '👅', 'hand': '✋', 'finger': '☝️', 'foot': '🦶',
      'feet': '🦶', 'leg': '🦵', 'arm': '💪', 'heart': '❤️', 'bone': '🦴', 'face': '🙂',
      'man': '👨', 'woman': '👩', 'boy': '👦', 'girl': '👧', 'child': '🧒', 'baby': '👶',
      'mother': '👩', 'father': '👨', 'grandmother': '👵', 'grandfather': '👴', 'family': '👨‍👩‍👧‍👦',
      'teacher': '🧑‍🏫', 'student': '🧑‍🎓', 'farmer': '🧑‍🌾', 'doctor': '🧑‍⚕️',
      'book': '📖', 'paper': '📄', 'pencil': '✏️', 'pen': '🖊️', 'letter': '✉️', 'phone': '📱',
      'clock': '🕐', 'time': '🕐', 'money': '💰', 'coin': '🪙', 'key': '🔑', 'lock': '🔒',
      'shirt': '👕', 'dress': '👗', 'pants': '👖', 'shoe': '👟', 'hat': '🧢', 'umbrella': '☂️',
      'happy': '😊', 'sad': '😢', 'angry': '😠', 'laugh': '😂', 'cry': '😭', 'sleep': '😴',
      'run': '🏃', 'walk': '🚶', 'swim': '🏊', 'eat': '🍽️', 'drink': '🥤', 'write': '✍️',
      'read': '📖', 'listen': '👂', 'speak': '🗣️', 'sing': '🎤', 'dance': '💃',
    };
    // Prefer whole-word/phrase matches; then allow a contained concrete keyword.
    for (final entry in choices.entries) {
      if (e == entry.key || RegExp('(^|[^a-z])' + RegExp.escape(entry.key) + r'([^a-z]|$)').hasMatch(e)) {
        return entry.value;
      }
    }
    return null;
  }

  Widget _fallback() {
    final emoji = _semanticEmoji();
    return Padding(
      padding: EdgeInsets.all(size * 0.12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji != null)
              Text(emoji, style: TextStyle(fontSize: size * 0.46, height: 1.0))
            else
              Icon(Icons.menu_book_rounded, size: size * 0.34, color: AppColors.tealDark),
            if (!hideAnswer) Text(word.pangasinan, style: AppText.display(size * 0.2, color: AppColors.tealDark)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget inner;
    var bg = AppColors.cream;
    if (word.imageFile != null && word.imageFile!.isNotEmpty) {
      final imageFile = word.imageFile!;
      inner = imageFile.startsWith('server:')
          ? Image.network('${Services.session.serverRoot}/images/${imageFile.substring(7)}',
              width: size * 0.8, height: size * 0.8, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => _fallback())
          : Image.asset('assets/images/$imageFile', width: size * 0.8, height: size * 0.8, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => _fallback());
    } else if (word.colorHex != null) {
      bg = AppColors.soft;
      inner = Container(
        width: size * 0.62,
        height: size * 0.62,
        decoration: BoxDecoration(
          color: _hex(word.colorHex!),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x26000000), width: 4),
        ),
      );
    } else if (word.isNumber) {
      bg = AppColors.orangeLight;
      inner = Text(word.picture!, style: AppText.display(size * 0.5, color: AppColors.orangeDark));
    } else if (word.picture != null && word.picture!.trim().isNotEmpty &&
        !word.picture!.contains(RegExp(r'[�□]'))) {
      final art = PictureArt.filesFor(word.picture!.trim());
      inner = art != null
          // The drawn picture (several in a row for "🧒🧒" two children).
          ? Padding(
              padding: EdgeInsets.all(size * (art.length == 1 ? 0.14 : 0.12)),
              child: FittedBox(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final f in art)
                    Image.asset('assets/images/$f', width: size * 0.72, height: size * 0.72, fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Text(word.picture!, style: TextStyle(fontSize: size * 0.5))),
                ]),
              ),
            )
          // FittedBox: a picture of several emoji ("🧒🧒🧒" three children) shrinks to fit the circle.
          : Padding(
              padding: EdgeInsets.all(size * 0.16),
              child: FittedBox(child: Text(word.picture!, style: TextStyle(fontSize: size * 0.52, height: 1.1))),
            );
    } else {
      bg = AppColors.tealLight;
      inner = _fallback();
    }
    final picture = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: inner,
    );
    return Semantics(
      label: hideAnswer ? (speakOnTap ? 'Picture clue. Tap for audio' : 'Picture clue') : speakOnTap ? '${word.english}. Tap to hear ${word.pangasinan}' : word.english,
      image: !speakOnTap,
      button: speakOnTap,
      excludeSemantics: true,
      child: speakOnTap
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _tap,
              child: MouseRegion(cursor: SystemMouseCursors.click, child: picture),
            )
          : picture,
    );
  }
}

/// Colors for syllable chips and Build the Word tiles (cycled).
List<(Color, Color)> get syllableColors => <(Color, Color)>[
  (AppColors.orangeLight, AppColors.medium),
  (AppColors.blueLight, AppColors.blueInk),
  (AppColors.greenLight, AppColors.greenDark),
  (AppColors.purpleLight, AppColors.purpleDark),
];

/// Syllables as colored chips: a · so
class SyllableChips extends StatelessWidget {
  const SyllableChips({super.key, required this.syllables, this.fontSize = 32, this.wordBreaks = const {}});

  final List<String> syllables;
  final double fontSize;

  /// Syllables that start a new word of a phrase: a wider gap there instead of a dot.
  final Set<int> wordBreaks;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Syllables: ${syllables.join(', ')}',
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < syllables.length; i++) ...[
            if (i > 0 && wordBreaks.contains(i))
              SizedBox(width: fontSize * 0.6)
            else if (i > 0)
              Text('·', style: AppText.display(fontSize, color: AppColors.hint)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              decoration: BoxDecoration(
                color: syllableColors[i % syllableColors.length].$1,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(syllables[i], style: AppText.display(fontSize, color: syllableColors[i % syllableColors.length].$2)),
            ),
          ],
        ],
      ),
    );
  }
}

/// A tappable answer (word text or picture) that turns green / orange.
enum ChoiceState { idle, selected, right, wrong, disabled }

class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.child,
    required this.state,
    required this.onTap,
    required this.semanticLabel,
    this.height = 110,
    this.hint,
  });

  final Widget child;

  /// A small line under the answer, e.g. how to say it: "a·SO" (stressed syllable in capitals).
  /// It never covers the answer: the answer shrinks a little to make room.
  final String? hint;
  final ChoiceState state;
  final VoidCallback? onTap;
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color border, Color edge) = switch (state) {
      ChoiceState.right => (AppColors.greenLight, AppColors.green, AppColors.green),
      ChoiceState.wrong => (AppColors.orangeLight, AppColors.orange, AppColors.orange),
      ChoiceState.selected => (AppColors.blueLight, AppColors.blue, AppColors.blue),
      _ => (AppColors.card, Colors.transparent, AppColors.line),
    };
    final radius = BorderRadius.circular(28);
    return Semantics(
      button: true,
      label: hint == null ? semanticLabel : '$semanticLabel ($hint)',
      excludeSemantics: true,
      // The bottom edge is painted OUTSIDE the Material, so the Material can't clip it.
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 7))]),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: (state == ChoiceState.idle || state == ChoiceState.selected) ? onTap : null,
            child: Ink(
              height: height,
              decoration: BoxDecoration(color: bg, borderRadius: radius, border: Border.all(color: border, width: 4)),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: state == ChoiceState.disabled ? 0.45 : 1,
                      child: hint == null || hint!.isEmpty
                          ? Center(child: Padding(padding: const EdgeInsets.all(10), child: FittedBox(child: child)))
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                              child: Column(
                                children: [
                                  Expanded(child: Center(child: FittedBox(child: child))),
                                  SizedBox(
                                    height: 20,
                                    child: FittedBox(
                                      child: Text(hint!, style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                  if (state == ChoiceState.right || state == ChoiceState.wrong)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconCircle(
                        size: 36,
                        background: state == ChoiceState.right ? AppColors.green : AppColors.orange,
                        icon: state == ChoiceState.right ? Icons.check_rounded : Icons.close_rounded,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A word used in a sentence (Pangasinan + English).
class WordExample {
  const WordExample(this.pangasinan, this.english, {this.phrase, this.englishOnly = false});

  final String pangasinan;
  final String english;

  /// Only an English sentence (no Pangasinan line): from assets/data/english_examples.json.
  final bool englishOnly;

  /// The sentence is one of the Everyday Phrases: it can be heard (its recording) and practised (Say It!).
  final Word? phrase;
}

/// The word used in a sentence: the sentence a teacher or Pangasinan speaker wrote for it (Teacher Dashboard →
/// Words), else an Everyday Phrase that has the word ("danom" → "makakainom ak lay danom"). An everyday phrase is
/// a sentence itself ([self]: shown when the phrase is the word being practised, e.g. after a quiz answer).
/// Else (23 Nov 2026) a simple English example sentence for the meaning, so every word has one. That one is
/// English only ([WordExample.englishOnly]): no Pangasinan sentence is ever made up.
WordExample? exampleFor(Word w, {bool self = false}) {
  if (w.examplePag != null && w.exampleEn != null) return WordExample(w.examplePag!, w.exampleEn!);
  final repo = Services.words;
  final phraseTopics = {for (final t in repo.topics) if (t.category == 'Phrases') t.id};
  final isPhrase = phraseTopics.contains(w.topicId);
  if (isPhrase && self) return WordExample(w.pangasinan, w.english, phrase: w);
  if (!isPhrase) {
    final word = w.pangasinan.toLowerCase();
    for (final p in repo.words) {
      if (!phraseTopics.contains(p.topicId)) continue;
      if (p.pangasinan.toLowerCase().split(RegExp(r'\s+')).contains(word)) return WordExample(p.pangasinan, p.english, phrase: p);
    }
  }
  return englishClueFor(w);
}

/// The English example sentence for [w] (a clue that never names the Pangasinan word), or null.
WordExample? englishClueFor(Word w) {
  final en = Services.words.englishExampleFor(w);
  return en == null || en.isEmpty ? null : WordExample('', en, englishOnly: true);
}

/// "In a sentence: makakainom ak lay danom · I want to drink water" with Listen (and Practise) buttons.
class ExampleBox extends StatelessWidget {
  const ExampleBox({super.key, required this.example, this.small = false, this.onPractice, this.title = 'Example'});

  final WordExample example;
  final bool small;
  final String title;

  /// Opens Say It! for the sentence (only for an everyday phrase).
  final VoidCallback? onPractice;

  @override
  Widget build(BuildContext context) {
    final phrase = example.phrase;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: small ? 10 : 14),
      decoration: BoxDecoration(
        color: AppColors.yellowLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.yellow, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(example.englishOnly ? '$title (English)' : title,
                    style: AppText.body(small ? 14 : 16, color: AppColors.yellowInk, weight: FontWeight.w900)),
                if (!example.englishOnly) Text(example.pangasinan, style: AppText.display(small ? 22 : 28)),
                Text(example.english,
                    style: example.englishOnly
                        ? AppText.body(small ? 18 : 21, weight: FontWeight.w800)
                        : AppText.body(small ? 16 : 19, color: AppColors.muted, weight: FontWeight.w800)),
              ],
            ),
          ),
          if (phrase != null)
            RoundIconButton(
              icon: Icons.volume_up_rounded,
              tooltip: 'Listen to the sentence',
              size: small ? 48 : 56,
              color: AppColors.orange,
              onPressed: () => Services.audio.speak(phrase),
            ),
          if (phrase != null && onPractice != null) ...[
            const SizedBox(width: 8),
            RoundIconButton(
              icon: Icons.mic_rounded,
              tooltip: 'Practise saying it',
              size: small ? 48 : 56,
              color: AppColors.pink,
              onPressed: onPractice,
            ),
          ],
        ],
      ),
    );
  }
}
