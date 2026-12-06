/// Data classes that mirror the backend tables (see backend/database/igiya.sql).
library;

import 'avatar.dart';

export 'avatar.dart';

int _int(dynamic v) => v is int ? v : int.tryParse('${v ?? 0}') ?? 0;
int? _intOrNull(dynamic v) => v == null ? null : _int(v);

class Student {
  const Student({required this.id, required this.name, this.avatar, this.experience = 'new'});

  final int id;

  /// The learner's nickname (guest profile, no password).
  final String name;

  /// The learner's own avatar (null until they make one).
  final Avatar? avatar;

  /// How much Pangasinan the learner knew at the start: 'new', 'some' or 'fluent'
  /// (asked on first open; the Word Map and the games adjust to it).
  final String experience;

  factory Student.fromJson(Map<String, dynamic> j) => Student(
        id: _int(j['student_id']),
        name: '${j['full_name']}',
        avatar: j['avatar'] is Map ? Avatar.fromJson(Map<String, dynamic>.from(j['avatar'] as Map)) : null,
        experience: const ['new', 'some', 'fluent'].contains(j['experience']) ? '${j['experience']}' : 'new',
      );

  Map<String, dynamic> toJson() =>
      {'student_id': id, 'full_name': name, 'experience': experience, if (avatar != null) 'avatar': avatar!.toJson()};

  Student copyWith({Avatar? avatar, String? name, String? experience}) =>
      Student(id: id, name: name ?? this.name, avatar: avatar ?? this.avatar, experience: experience ?? this.experience);
}

/// A lesson of about 10 words, e.g. "Animals 2" (category Animals, lesson 2).
class Topic {
  const Topic({required this.id, required this.name, required this.wordCount, String? category, this.lesson = 1, this.sortOrder = 0, this.learnWordIds})
      : category = category ?? name;

  final int id;

  /// The lesson's name, e.g. "Animals 2".
  final String name;
  final int wordCount;

  /// The group the lesson belongs to, e.g. "Animals".
  final String category;

  /// 1, 2, 3 … within the category.
  final int lesson;
  final int sortOrder;

  /// Teacher-selected word IDs, null when the server uses the automatic lesson.
  final List<int>? learnWordIds;

  factory Topic.fromJson(Map<String, dynamic> j) => Topic(
        id: _int(j['topic_id']),
        name: '${j['name']}',
        wordCount: _int(j['word_count']),
        category: j['category'] == null ? null : '${j['category']}',
        lesson: j['lesson'] == null ? 1 : _int(j['lesson']),
        sortOrder: _int(j['sort_order']),
        learnWordIds: j['learn_word_ids'] is List
            ? (j['learn_word_ids'] as List).map((e) => _int(e)).toList()
            : null,
      );
}

class Word {
  const Word({
    required this.id,
    required this.topicId,
    required this.pangasinan,
    required this.syllables,
    required this.english,
    this.picture,
    this.colorHex,
    this.imageFile,
    this.audioFile,
    this.stress,
    this.sayAs,
    this.wordBreaks = const {},
    this.examplePag,
    this.exampleEn,
  });

  final int id;
  final int topicId;
  final String pangasinan;
  final List<String> syllables;
  final String english;

  /// Emoji or numeral shown until a real picture is added.
  final String? picture;

  /// Color swatch for the Colors topic, e.g. "#E5394B".
  final String? colorHex;
  final String? imageFile;
  final String? audioFile;

  /// The stressed syllable, 1 = first (a-SO → 2), or null when not known.
  final int? stress;

  /// "Say it like": how the voice should read the word when its spelling misleads it.
  final String? sayAs;

  /// In a phrase, the syllables that start a new word ("ma-a-big ya a-gew" → {3, 4}: "ya" and "a").
  final Set<int> wordBreaks;

  /// An example sentence a teacher or Pangasinan speaker wrote (Teacher Dashboard → Words), and its English.
  final String? examplePag;
  final String? exampleEn;

  bool get isNumber => picture != null && RegExp(r'^\d+$').hasMatch(picture!);

  /// True when the word has something to show: an image, a color, a numeral or an emoji.
  /// Picture games (Listen & Find, the Easy quiz) only use these words.
  bool get hasPicture =>
      (imageFile != null && imageFile!.isNotEmpty) || colorHex != null || (picture != null && picture!.trim().isNotEmpty);

  /// How to say it, small under a choice: "a·SO" (the stressed syllable in capitals).
  String get pronunciationHint {
    final out = StringBuffer();
    for (var i = 0; i < syllables.length; i++) {
      if (i > 0) out.write(wordBreaks.contains(i) ? ' ' : '·');
      out.write(stress == i + 1 ? syllables[i].toUpperCase() : syllables[i]);
    }
    return out.toString();
  }

  /// What a text-to-speech voice should read: "say it like" if set, else the word.
  /// ë (the Pangasinan schwa) is read as e, because no tablet voice knows ë.
  String get spokenText => (sayAs != null && sayAs!.trim().isNotEmpty ? sayAs! : pangasinan).replaceAll('ë', 'e').replaceAll('Ë', 'E');

  factory Word.fromJson(Map<String, dynamic> j) {
    final raw = '${j['syllables'] ?? j['pangasinan']}'.trim();
    // "ma-a-big ya a-gew": a hyphen splits syllables, a space splits words (each is a syllable break too).
    final syllables = <String>[];
    final breaks = <int>{};
    for (final word in raw.split(RegExp(r'\s+'))) {
      final parts = word.split('-').where((s) => s.isNotEmpty).toList();
      if (parts.isEmpty) continue;
      if (syllables.isNotEmpty) breaks.add(syllables.length);
      syllables.addAll(parts);
    }
    return Word(
      id: _int(j['word_id']),
      topicId: _int(j['topic_id']),
      pangasinan: '${j['pangasinan']}',
      syllables: syllables,
      wordBreaks: breaks,
      examplePag: _textOrNull(j['example_pag']),
      exampleEn: _textOrNull(j['example_en']),
      english: '${j['english']}',
      picture: j['picture'] as String?,
      colorHex: j['color_hex'] as String?,
      imageFile: j['image_file'] as String?,
      audioFile: j['audio_file'] as String?,
      stress: _intOrNull(j['stress']),
      sayAs: (j['say_as'] == null || '${j['say_as']}'.trim().isEmpty) ? null : '${j['say_as']}',
    );
  }
}

class TopicProgress {
  const TopicProgress({
    required this.name,
    required this.learned,
    required this.total,
    this.topicId = 0,
    this.seen = 0,
    this.finished = false,
    this.unlocked = true,
    this.needs,
  });

  final int topicId;
  final String name;

  /// Words answered right at least once.
  final int learned;
  final int total;

  /// Word cards looked at in Learn Words. All of them = topic finished.
  final int seen;
  final bool finished;

  /// False when locked levels are on and the topic before isn't finished yet.
  final bool unlocked;

  /// The topic to finish first (when locked).
  final String? needs;

  factory TopicProgress.fromJson(Map<String, dynamic> j) => TopicProgress(
        topicId: _int(j['topic_id']),
        name: '${j['name']}',
        learned: _int(j['learned']),
        total: _int(j['total']),
        seen: _int(j['seen']),
        finished: j['finished'] == true,
        unlocked: j['unlocked'] != false,
        needs: j['needs'] == null ? null : '${j['needs']}',
      );
}

class ActivityProgress {
  const ActivityProgress({required this.activity, required this.tries, required this.correct});

  final String activity;
  final int tries;
  final int correct;

  factory ActivityProgress.fromJson(Map<String, dynamic> j) =>
      ActivityProgress(activity: '${j['activity']}', tries: _int(j['tries']), correct: _int(j['correct']));
}

class QuizLevelProgress {
  const QuizLevelProgress({
    required this.difficulty,
    required this.tries,
    this.bestCorrect,
    this.bestTotal,
    this.bestPercent,
    this.passed = false,
    this.unlocked = true,
    this.needs,
  });

  final String difficulty;
  final int tries;
  final int? bestCorrect;
  final int? bestTotal;

  /// Best run in %, counting questions left when time ran out as wrong.
  final int? bestPercent;

  /// Best run reached the class pass rate.
  final bool passed;

  /// False when locked levels are on and the level before isn't passed yet.
  final bool unlocked;

  /// The level to pass first, e.g. "Easy" (when locked).
  final String? needs;

  factory QuizLevelProgress.fromJson(Map<String, dynamic> j) => QuizLevelProgress(
        difficulty: '${j['difficulty']}',
        tries: _int(j['tries']),
        bestCorrect: _intOrNull(j['best_correct']),
        bestTotal: _intOrNull(j['best_total']),
        bestPercent: _intOrNull(j['best_percent']),
        passed: j['passed'] == true,
        unlocked: j['unlocked'] != false,
        needs: j['needs'] == null ? null : '${j['needs']}',
      );
}

/// Class rules the teacher sets in the dashboard (Levels & quests, Voice check).
class ClassRules {
  const ClassRules({
    this.lockLevels = true,
    this.passRate = 75,
    this.updatedBy,
    this.updatedAt,
    this.aiPassScore = 75,
    this.deviceMatch = 70,
    this.voiceVersion = 0,
  });

  /// Levels and topics open in order.
  final bool lockLevels;

  /// % of a quiz that must be right to pass it.
  final int passRate;
  final String? updatedBy;
  final DateTime? updatedAt;

  /// Giya AI (Meta MMS) pronunciation score that counts as "said it right".
  final int aiPassScore;

  /// % the tablet's own speech recognizer must match the word (Say It! without Giya AI).
  final int deviceMatch;

  /// Goes up when the teacher remakes Giya's saved voices (tablets then fetch them again).
  final int voiceVersion;

  factory ClassRules.fromJson(Map<String, dynamic> j) => ClassRules(
        lockLevels: j['lock_levels'] != false,
        passRate: _int(j['pass_rate'] ?? 75).clamp(50, 100),
        updatedBy: j['updated_by'] == null ? null : '${j['updated_by']}',
        updatedAt: j['updated_at'] == null ? null : DateTime.tryParse('${j['updated_at']}'.replaceFirst(' ', 'T')),
        aiPassScore: _int(j['ai_pass_score'] ?? 75).clamp(40, 95),
        deviceMatch: _int(j['device_match'] ?? 70).clamp(50, 95),
        voiceVersion: _int(j['voice_version']),
      );

  Map<String, dynamic> toJson() => {
        'lock_levels': lockLevels,
        'pass_rate': passRate,
        'ai_pass_score': aiPassScore,
        'device_match': deviceMatch,
        'voice_version': voiceVersion,
      };
}

/// One daily or weekly quest, e.g. ✅ Get 10 answers right (7 / 10).
class Quest {
  const Quest({required this.key, required this.metric, required this.emoji, required this.title, required this.progress, required this.goal, required this.done});

  final String key;

  /// What is counted: correct, cards, listen_find, say_it, build_word, review, quizzes, quiz_pass, days.
  final String metric;
  final String emoji;
  final String title;
  final int progress;
  final int goal;
  final bool done;

  factory Quest.fromJson(Map<String, dynamic> j) => Quest(
        key: '${j['key']}',
        metric: '${j['metric'] ?? ''}',
        emoji: '${j['emoji']}',
        title: '${j['title']}',
        progress: _int(j['progress']),
        goal: _int(j['goal']).clamp(1, 1 << 30),
        done: j['done'] == true,
      );
}

/// Today's (or this week's) quests (4 of different kinds).
class QuestSet {
  const QuestSet({required this.quests, required this.done, required this.endsInSeconds});

  final List<Quest> quests;

  /// All quests of the set are done.
  final bool done;

  /// Seconds until new quests (midnight / next Monday).
  final int endsInSeconds;

  int get doneCount => quests.where((q) => q.done).length;

  factory QuestSet.fromJson(Map<String, dynamic>? j) => QuestSet(
        quests: ((j?['quests'] as List?) ?? const []).map((e) => Quest.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        done: j?['done'] == true,
        endsInSeconds: _int(j?['ends_in_seconds']),
      );
}

class QuestBoard {
  const QuestBoard({required this.daily, required this.weekly, this.dailySets = 0, this.weeklySets = 0, this.streak = 0, this.badges = const []});

  final QuestSet daily;
  final QuestSet weekly;

  /// How many days / weeks the student finished all quests.
  final int dailySets;
  final int weeklySets;

  /// Days in a row with all daily quests done.
  final int streak;

  /// The quest badges (only filled by quests.php).
  final List<RewardBadge> badges;

  factory QuestBoard.fromJson(Map<String, dynamic> j, {List<dynamic>? badges}) => QuestBoard(
        daily: QuestSet.fromJson(j['daily'] == null ? null : Map<String, dynamic>.from(j['daily'] as Map)),
        weekly: QuestSet.fromJson(j['weekly'] == null ? null : Map<String, dynamic>.from(j['weekly'] as Map)),
        dailySets: _int(j['daily_sets']),
        weeklySets: _int(j['weekly_sets']),
        streak: _int(j['streak']),
        badges: (badges ?? const []).map((e) => RewardBadge.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );
}

class ProgressReport {
  const ProgressReport({
    required this.studentName,
    required this.wordsLearned,
    required this.totalWords,
    required this.stars,
    required this.daysPlayed,
    required this.topics,
    required this.activities,
    required this.quizLevels,
    this.badges = const [],
    this.review = const [],
    this.pronunciationAvg,
    this.pronunciationTries = 0,
    this.rules = const ClassRules(),
    this.quests,
    this.avatar,
    this.game,
    this.unlockAll = false,
  });

  final String studentName;
  final int wordsLearned;
  final int totalWords;
  final int stars;
  final int daysPlayed;
  final List<TopicProgress> topics;
  final bool unlockAll;
  final List<ActivityProgress> activities;
  final List<QuizLevelProgress> quizLevels;

  /// Rewards: earned ones and progress toward the rest.
  final List<RewardBadge> badges;

  /// Smart Review: the words this student should practise next.
  final List<ReviewWord> review;

  /// Average Meta MMS pronunciation score (0-100), null if never scored.
  final int? pronunciationAvg;
  final int pronunciationTries;

  /// Locked levels on/off and the quiz pass rate.
  final ClassRules rules;

  /// Today's and this week's quests (null from an older server).
  final QuestBoard? quests;

  /// The learner's avatar (null until they make one).
  final Avatar? avatar;

  /// Word Map stars, XP, coins, streak, shop items (null from an older server).
  final GameSummary? game;

  int get badgesEarned => badges.where((b) => b.earned).length;

  /// The topic's progress, by id (null if unknown).
  TopicProgress? topic(int topicId) => topics.where((t) => t.topicId == topicId).firstOrNull;

  ActivityProgress activity(String key) =>
      activities.firstWhere((a) => a.activity == key, orElse: () => ActivityProgress(activity: key, tries: 0, correct: 0));

  QuizLevelProgress level(String key) =>
      quizLevels.firstWhere((l) => l.difficulty == key, orElse: () => QuizLevelProgress(difficulty: key, tries: 0));

  factory ProgressReport.fromJson(Map<String, dynamic> j) {
    final s = Map<String, dynamic>.from(j['summary'] as Map);
    List<Map<String, dynamic>> list(String k) =>
        ((j[k] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return ProgressReport(
      studentName: '${s['full_name']}',
      unlockAll: j['unlock_all'] == true,
      wordsLearned: _int(s['words_mastered']),
      totalWords: _int(s['total_words']),
      stars: _int(s['stars']),
      daysPlayed: _int(s['days_played']),
      topics: list('topics').map(TopicProgress.fromJson).toList(),
      activities: list('activities').map(ActivityProgress.fromJson).toList(),
      quizLevels: list('quiz_levels').map(QuizLevelProgress.fromJson).toList(),
      badges: list('badges').map(RewardBadge.fromJson).toList(),
      review: list('review').map(ReviewWord.fromJson).toList(),
      pronunciationAvg: _intOrNull(s['pronunciation_avg']),
      pronunciationTries: _int(s['pronunciation_tries']),
      avatar: s['avatar'] is Map ? Avatar.fromJson(Map<String, dynamic>.from(s['avatar'] as Map)) : null,
      rules: j['rules'] is Map ? ClassRules.fromJson(Map<String, dynamic>.from(j['rules'] as Map)) : const ClassRules(lockLevels: false),
      quests: j['quests'] is Map ? QuestBoard.fromJson(Map<String, dynamic>.from(j['quests'] as Map)) : null,
      game: j['game'] is Map ? GameSummary.fromJson(Map<String, dynamic>.from(j['game'] as Map)) : null,
    );
  }
}

/// The game side of a learner's progress (progress.php → game; game_lib.php on the server).
class GameSummary {
  const GameSummary({
    this.experience = 'new',
    this.xp = 0,
    this.xpWeek = 0,
    this.coins = 0,
    this.owned = const [],
    this.streak = 0,
    this.bestStreak = 0,
    this.playedToday = false,
    this.mapStars = const {},
  });

  final String experience;

  /// 10 for every right answer + 5 for every star of a finished Word Map level.
  final int xp;
  final int xpWeek;
  final int coins;

  /// Avatar shop items bought ("bg:ocean").
  final List<String> owned;

  /// Days in a row with at least one answer, the longest ever, and whether today counts yet.
  final int streak;
  final int bestStreak;
  final bool playedToday;

  /// Word Map: level → best stars (1-3).
  final Map<int, int> mapStars;

  factory GameSummary.fromJson(Map<String, dynamic> j) {
    final s = j['streak'] is Map ? Map<String, dynamic>.from(j['streak'] as Map) : const <String, dynamic>{};
    final map = <int, int>{};
    if (j['map'] is Map) {
      (j['map'] as Map).forEach((k, v) {
        final level = int.tryParse('$k');
        if (level != null) map[level] = _int(v).clamp(0, 3);
      });
    }
    return GameSummary(
      experience: const ['new', 'some', 'fluent'].contains(j['experience']) ? '${j['experience']}' : 'new',
      xp: _int(j['xp']),
      xpWeek: _int(j['xp_week']),
      coins: _int(j['coins']),
      owned: ((j['owned'] as List?) ?? const []).map((e) => '$e').toList(),
      streak: _int(s['current']),
      bestStreak: _int(s['best']),
      playedToday: s['today'] == true,
      mapStars: map,
    );
  }
}

/// One row of the weekly class ranking.
class LeaderboardRow {
  const LeaderboardRow({required this.rank, required this.name, required this.xp, this.avatar, this.me = false});

  final int rank;
  final String name;
  final int xp;
  final Avatar? avatar;
  final bool me;

  factory LeaderboardRow.fromJson(Map<String, dynamic> j) => LeaderboardRow(
        rank: _int(j['rank']),
        name: '${j['name'] ?? ''}',
        xp: _int(j['xp']),
        avatar: j['avatar'] is Map ? Avatar.fromJson(Map<String, dynamic>.from(j['avatar'] as Map)) : null,
        me: j['me'] == true,
      );
}

/// leaderboard.php: this week's top 10 by XP and the learner's own place.
class Leaderboard {
  const Leaderboard({required this.top, this.me, this.players = 0});

  final List<LeaderboardRow> top;
  final LeaderboardRow? me;
  final int players;

  factory Leaderboard.fromJson(Map<String, dynamic> j) => Leaderboard(
        top: ((j['top'] as List?) ?? const []).map((e) => LeaderboardRow.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        me: j['me'] is Map ? LeaderboardRow.fromJson(Map<String, dynamic>.from(j['me'] as Map)) : null,
        players: _int(j['players']),
      );
}

/// A reward on My Progress, e.g. 🌱 First word.
class RewardBadge {
  const RewardBadge({required this.key, required this.emoji, required this.title, required this.description, required this.progress, required this.goal, required this.earned});

  final String key;
  final String emoji;
  final String title;
  final String description;
  final int progress;
  final int goal;
  final bool earned;

  factory RewardBadge.fromJson(Map<String, dynamic> j) => RewardBadge(
        key: '${j['key']}',
        emoji: '${j['emoji']}',
        title: '${j['title']}',
        description: '${j['description']}',
        progress: _int(j['progress']),
        goal: _int(j['goal']),
        earned: j['earned'] == true,
      );
}

/// A word Smart Review picked for practice, and why.
class ReviewWord {
  const ReviewWord({required this.wordId, required this.pangasinan, required this.reason});

  final int wordId;
  final String pangasinan;

  /// "Missed last time", "Say it more clearly", "Missed 2 times" or "New word".
  final String reason;

  bool get isNew => reason == 'New word';

  factory ReviewWord.fromJson(Map<String, dynamic> j) =>
      ReviewWord(wordId: _int(j['word_id']), pangasinan: '${j['pangasinan']}', reason: '${j['reason']}');
}

/// Meta MMS pronunciation check of one Say It! recording.
class PronunciationResult {
  const PronunciationResult({
    required this.heard,
    required this.score,
    required this.passed,
    this.passScore = 75,
    this.heardWord = '',
    this.hint = '',
    this.acoustic,
  });

  final String heard;

  /// Another word of the lesson that Giya AI heard instead (e.g. "baso" for "aso"), or ''.
  final String heardWord;

  /// 'too_quiet', 'too_loud', 'too_short' or '' (how to record better).
  final String hint;

  /// 0-1: how well the voice fits the word's sounds (null on older servers).
  final double? acoustic;

  /// 0-100: how close what the AI heard is to the word.
  final int score;

  /// The score reached the class pass score (Teacher Dashboard → Voice check).
  final bool passed;
  final int passScore;

  /// 1-3 stars for the child (never 0: trying always earns a star): passed = 2, very clear = 3,
  /// not yet = 1. Children never see the number itself, only the stars and a kind message.
  int get stars => passed ? (score >= 90 ? 3 : 2) : 1;

  /// What the child reads instead of a number.
  String get cheer => passed ? (stars == 3 ? 'Maong! Perfect!' : 'Maong! You said it!') : 'Almost there!';

  /// A picture for the result.
  String get cheerEmoji => passed ? (stars == 3 ? '🌟' : '🎉') : '💪';

  factory PronunciationResult.fromJson(Map<String, dynamic> j) => PronunciationResult(
        heard: '${j['heard'] ?? ''}',
        score: _int(j['score']),
        passed: j['passed'] == true,
        passScore: _int(j['pass_score'] ?? 75),
        heardWord: '${j['heard_word'] ?? ''}',
        hint: '${j['hint'] ?? ''}',
        acoustic: j['acoustic'] == null ? null : double.tryParse('${j['acoustic']}'),
      );

  /// A short tip for the child, or null.
  String? get tip => switch (hint) {
        'too_quiet' => 'Say it a little louder, close to the tablet.',
        'too_loud' => 'Not so close! Hold the tablet a little farther away.',
        'too_short' => 'Say the whole word, slowly.',
        _ => null,
      };
}

/// Is the Meta MMS AI service running on the XAMPP computer?
class AiStatus {
  const AiStatus({required this.running, required this.tts, required this.asr, this.testMode = false, this.savedVoices = 0, this.passScore = 70});

  static const off = AiStatus(running: false, tts: 'off', asr: 'off');

  final bool running;

  /// 'ready', 'loading', 'error', 'off'.
  final String tts;
  final String asr;
  final bool testMode;
  final int savedVoices;

  /// Giya AI pass score in use (Voice check).
  final int passScore;

  bool get voiceReady => running && tts == 'ready';
  bool get canScore => running && asr == 'ready';

  factory AiStatus.fromJson(Map<String, dynamic> j) => AiStatus(
        running: j['running'] == true,
        tts: '${j['tts'] ?? 'off'}',
        asr: '${j['asr'] ?? 'off'}',
        testMode: j['test_mode'] == true,
        savedVoices: _int(j['saved_voices']),
        passScore: _int(j['pass_score'] ?? 70),
      );
}


String? _textOrNull(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
