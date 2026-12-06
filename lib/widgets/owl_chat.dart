import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/activities_screen.dart';
import '../screens/avatar_screen.dart';
import '../screens/leaderboard_screen.dart';
import '../screens/loading_view.dart';
import '../screens/progress_screen.dart';
import '../screens/quests_screen.dart';
import '../screens/quiz_levels_screen.dart';
import '../screens/say_it_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/topics_screen.dart';
import '../screens/word_card_screen.dart';
import '../screens/word_map_screen.dart';
import '../services/services.dart';

/// A place Giya can take the learner to ("Where do you want to go?").
class OwlPlace {
  const OwlPlace(this.label, this.emoji, this.keywords, this.build);

  final String label;
  final String emoji;

  /// Words in a question that mean this place (English, Filipino and Pangasinan, lower case).
  final List<String> keywords;

  /// The screen (null: Home).
  final Widget Function()? build;

  static final all = <OwlPlace>[
    OwlPlace('Word Map', '🗺️', ['map', 'level', 'candy', 'adventure', 'main game'], () => const WordMapScreen()),
    OwlPlace('Learn Words', '📖', ['learn', 'lesson', 'card', 'word list', 'words', 'aral'], () => const TopicsScreen()),
    OwlPlace('Activities', '🧩', ['activit', 'game', 'play', 'laro', 'memory', 'animal sound', 'yes or no', 'listen'], () => const ActivitiesScreen()),
    OwlPlace('Quizzes', '❓', ['quiz', 'test', 'exam'], () => const QuizLevelsScreen()),
    OwlPlace('Say It!', '🎤', ['say it', 'speak', 'pronoun', 'talk', 'mic', 'voice', 'record'], () => WordsLoader(builder: (_) => const SayItScreen())),
    const OwlPlace('Phrases', '💬', ['phrase', 'greet', 'good morning', 'good day', 'thank'], _phrases),
    OwlPlace('Quests', '🎯', ['quest', 'mission', 'goal', 'daily', 'weekly'], () => const QuestsScreen()),
    OwlPlace('Leaderboard', '🏆', ['leader', 'rank', 'top', 'board', 'winner', 'classmate'], () => const LeaderboardScreen()),
    OwlPlace('My Progress', '📊', ['progress', 'badge', 'score', 'report'], () => const ProgressScreen()),
    OwlPlace('My avatar', '🧒', ['avatar', 'shop', 'shirt', 'hair', 'clothes', 'color', 'buy'], () => const AvatarScreen()),
    OwlPlace('Settings', '⚙️', ['setting', 'sound', 'music', 'volume', 'log out', 'logout', 'nickname', 'text size'], () => const SettingsScreen()),
    const OwlPlace('Home', '🏠', ['home', 'back', 'start', 'menu', 'balik'], null),
  ];

  static Widget _phrases() => WordsLoader(builder: (_) {
        final phrases = Services.words.topicsByCategory['Phrases']?.firstOrNull;
        return phrases == null ? const TopicsScreen() : WordCardScreen(topic: phrases);
      });
}

/// One thing Giya says in the chat, with buttons under it.
class OwlReply {
  OwlReply(this.text, {this.go, this.word, this.suggest});

  final String text;

  /// Giya takes the learner there right after saying it.
  final OwlPlace? go;

  /// A Pangasinan word the reply is about (Listen and Say it buttons).
  final Word? word;

  /// A place offered as a button (not opened by itself).
  final OwlPlace? suggest;
}

/// Giya's answers: no internet or AI service needed, so it's quick and safe for children.
/// She knows where everything is in iGiya, what Pangasinan words mean, and the learner's streak, stars, hearts…
class OwlBrain {
  OwlBrain._();

  static String get _name {
    final n = (Services.session.student?.name ?? '').split(' ').first;
    return n.isEmpty ? 'friend' : n;
  }

  static String greeting() => 'Hi $_name! 🦉 Where do you want to go? Tap a button, or type a question like '
      '“What is aso?” or “How do I get coins?”';

  static OwlReply answer(String raw) {
    final q = raw.toLowerCase().replaceAll(RegExp(r'[?!.,"“”]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (q.isEmpty) return OwlReply('Type a question, or tap a button below. 😊');

    // ---- "what is aso?", "how do you say dog?"
    final asked = _lookUp(q, askedOnly: true);
    if (asked != null) return asked;

    // ---- the learner's own numbers
    final g = Services.game;
    bool has(List<String> keys) => keys.any(q.contains);
    if (has(['streak', 'fire', 'flame'])) {
      return OwlReply(g.streak > 0
          ? 'You have a ${g.streak}-day streak, $_name! 🔥 ${g.playedToday ? 'You played today. Come back tomorrow!' : 'Answer one question today to keep it!'}'
          : 'Answer one question today to start your streak! 🔥 Then come back every day.');
    }
    if (has(['heart', 'lives', 'life'])) {
      return OwlReply('You have ${g.hearts} of 5 hearts ❤️. A wrong answer on the Word Map costs one. '
          'One comes back every 10 minutes, and every 2 right answers in Activities win one back.');
    }
    if (has(['coin', 'money', 'pera'])) {
      return OwlReply('You have ${g.coins} coins 🪙. Win coins with stars on the Word Map and by finishing quests. '
          'Spend them on new colors for your avatar!');
    }
    if (has(['xp', 'point'])) {
      return OwlReply('You have ${g.xp} XP ⚡. Every right answer gives 10 XP, and stars on the Word Map give more. '
          'The Leaderboard shows this week’s XP.');
    }
    if (has(['star'])) {
      return OwlReply('Finish a Word Map level with no mistakes for 3 stars ⭐⭐⭐. 1 or 2 mistakes give 2 stars. '
          'You can play a level again to get more!');
    }
    if (has(['how', 'help', 'tulong', 'what do i do', 'stuck'])) {
      if (has(['say', 'speak', 'mic'])) {
        return OwlReply('In Say It!, listen to the word, tap the microphone, and say the word clearly. I’ll tell you if it sounds right!');
      }
      return OwlReply('Start with the Word Map, $_name! Each circle is a level. Listen, look at the pictures, '
          'and tap the right answer. I’m always here in the corner if you need me. 😊');
    }

    // ---- small talk
    if (has(['hello', 'hi ', 'hey', 'komosta', 'kumusta', 'maabig']) || q == 'hi') {
      return OwlReply('Komosta ka, $_name! 👋 (That means “How are you?” in Pangasinan.)');
    }
    if (has(['thank', 'salamat'])) return OwlReply('You’re welcome, $_name! 😊 Salamat for learning with me!');
    if (has(['who are you', 'your name', 'giya'])) {
      return OwlReply('I’m Giya, the iGiya owl! My name comes from the Pangasinan word igiya: “to guide”. 🦉');
    }
    if (has(['bye', 'onpatanir', 'paalam', 'tila la'])) return OwlReply('Onpatanir! 👋 That’s “goodbye” in Pangasinan. See you tomorrow!');

    // ---- places in the app
    for (final p in OwlPlace.all) {
      if (p.keywords.any(q.contains)) return OwlReply('Let’s go to ${p.label}! ${p.emoji}', go: p);
    }
    // ---- just a word: "aso", "dog"
    final word = _lookUp(q, askedOnly: false);
    if (word != null) return word;
    return OwlReply('Hmm, I’m not sure about that, $_name. 🤔 Tap a button below, or ask me what a Pangasinan word means.');
  }

  /// "what is aso", "aso", "what does aso mean", "how do you say dog", "dog in pangasinan".
  static OwlReply? _lookUp(String q, {required bool askedOnly}) {
    if (!Services.words.isLoaded) return null;
    var term = q;
    var asked = false;
    for (final pattern in [
      RegExp(r'^what (?:is|does) (.+?)(?: mean)?$'),
      RegExp(r'^(?:what is )?the meaning of (.+)$'),
      RegExp(r'^(.+?) means?$'),
      RegExp(r'^how (?:do|can) (?:you|i) say (.+?)(?: in pangasinan)?$'),
      RegExp(r'^(.+?) in pangasinan$'),
      RegExp(r'^ano ang (.+)$'),
    ]) {
      final m = pattern.firstMatch(q);
      if (m != null) {
        term = m.group(1)!.trim();
        asked = true;
        break;
      }
    }
    if (askedOnly && !asked) return null;
    term = term.replaceFirst(RegExp(r'^(a|an|the|to) '), '');
    if (term.length < 2) return null;
    final words = Services.words.uniqueWords;
    final pang = words.where((w) => w.pangasinan.toLowerCase() == term).firstOrNull;
    if (pang != null) {
      return OwlReply('“${pang.pangasinan}” means ${pang.english}. ${pang.picture ?? ''}\nTap Listen to hear it!', word: pang);
    }
    bool isMeaning(Word w) => w.english
        .toLowerCase()
        .split(RegExp(r'[/,;()]'))
        .map((e) => e.trim().replaceFirst(RegExp(r'^(a|an|the|to) '), ''))
        .contains(term);
    final eng = words.where(isMeaning).firstOrNull;
    if (eng != null) {
      return OwlReply('“${eng.english}” in Pangasinan is “${eng.pangasinan}”. ${eng.picture ?? ''}\nTap Listen to hear it!', word: eng);
    }
    return asked ? OwlReply('I don’t know “$term” yet. 🤔 Try Learn Words to see all the Pangasinan words I know!',
        suggest: OwlPlace.all[1]) : null;
  }
}
