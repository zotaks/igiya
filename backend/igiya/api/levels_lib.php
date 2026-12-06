<?php
// Levels & quests (included by progress_lib.php, never opened directly).
//
// CLASS RULES (teachers change them in the Teacher Dashboard → Levels & quests)
//   lock_levels  on: Medium quiz opens after Easy is PASSED, Hard after Medium;
//                    each Learn Words lesson opens after the lesson before it IN THE SAME TOPIC is
//                    FINISHED: at least pass_rate % of its word cards looked at (75 %: 7 of 9 cards).
//                    The first lesson of every topic (Animals 1, Body 1 …) is open.
//   pass_rate    % of a quiz that must be right to pass it (50-100, default 70).
//   A level or topic the student already played stays open, so turning the lock on
//   in the middle of the school year never takes away what a learner reached.
//
// QUESTS
//   Every day 4 daily quests, every week (Monday to Sunday) 4 weekly quests, of different
//   kinds, picked from big pools (33 daily, 29 weekly), different for each student and each
//   day/week (the same all day/week), and not the same kinds as the day/week before.
//   Finishing all quests of a day (or week) is saved in quest_completions and counts
//   toward the quest badges (Quest starter, Quest hero, Weekly champion, Quest legend).
//   Everything is counted from activity_results, so quests also work for answers that
//   were saved offline and sent later.
require_once __DIR__ . '/auth.php';

const LEVEL_NAMES = ['easy' => 'Easy', 'medium' => 'Medium', 'hard' => 'Hard'];

// ---------------------------------------------------------------- class rules

/** Allowed range of each voice setting: [min, max]. */
const VOICE_LIMITS = [
    'ai_pass_score' => [40, 95],
    'device_match'  => [50, 95],
    'voice_speed'   => [0.6, 1.4],
    'slow_speed'    => [0.5, 0.9],
    'voice_noise'   => [0.3, 0.9],   // Giya's voice "expression": lower = steadier and clearer, higher = livelier
    'voice_rhythm'  => [0.3, 1.0],   // Giya's voice "rhythm": lower = even syllable lengths, higher = freer
    'syllable_rate' => [1.5, 5.0],   // Giya's pace in syllables per second at normal speed (see config.php)
    'teacher_voice' => [0, 1],       // 1: Giya's AI voice sounds like the recorded native speaker
    'woman_voice'   => [0, 1],       // 1: Giya's AI voice is a woman's voice (see config.php)
    'syllable_voice' => [0, 1],      // 1: words whose syllables are all recorded use the syllable voice (syllables_lib.php)
];

/**
 * Version of the AI voice itself (backend/ai_service). When it goes up, the voices saved by the
 * older AI service are deleted once and tablets fetch the new ones (voice_version + 1).
 *   2 (6 Nov 2026): first vowel no longer swallowed (aso said as "so"), woman's voice.
 *   3 (7 Nov 2026): Giya listens to each new word and remakes it when a sound is missing.
 *   4 (7 Nov 2026): up to 5 takes (iGiya's and the model's natural reading), the clearest one kept;
 *                   slow pace on the vowels; milder woman's voice; Pangasinan ë kept.
 *   5 (8 Nov 2026): words that start with a vowel are said after a carrier word ("ya aso") and cut out,
 *                   so the first vowel is said in full; corrected phrases (masantos ya kabwasan, onpatanir).
 */
const VOICE_ENGINE = 5;

/**
 * Class rules (Levels & quests) and voice calibration (Voice check):
 *   lock_levels, pass_rate, updated_by, updated_at          (Levels & quests)
 *   ai_pass_score   Giya AI pronunciation score that counts as right (0-100)
 *   device_match    % a tablet's own speech recognizer must match the word
 *   voice_speed, slow_speed   speed of Giya's Pangasinan voice (normal / Slow voice)
 *   voice_noise, voice_rhythm  expression and rhythm of Giya's voice (Meta MMS VITS noise scales)
 *   voice_version   goes up whenever saved voices are remade (tablets then fetch them again)
 *   voice_updated_by, voice_updated_at                      (Voice check)
 */
function class_rules(PDO $pdo): array {
    ensure_admin_schema($pdo);
    $rows = [];
    foreach ($pdo->query('SELECT name, value, updated_by, updated_at FROM app_settings')->fetchAll() as $r) $rows[$r['name']] = $r;
    $val = fn(string $k, $default) => isset($rows[$k]) ? $rows[$k]['value'] : $default;
    $clamp = fn(string $k, $v) => max(VOICE_LIMITS[$k][0], min(VOICE_LIMITS[$k][1], $v));
    $latest = function (array $keys) use ($rows) {
        $last = null;
        foreach ($keys as $k) if (isset($rows[$k]) && ($last === null || $rows[$k]['updated_at'] > $last['updated_at'])) $last = $rows[$k];
        return $last;
    };
    static $engineChecked = false;
    if (!$engineChecked && (int)$val('voice_engine', 0) < VOICE_ENGINE) {
        $engineChecked = true;
        $dir = dirname(__DIR__) . '/audio/mms';
        foreach (is_dir($dir) ? (glob($dir . '/*.wav') ?: []) : [] as $f) @unlink($f);
        save_settings($pdo, ['voice_engine' => VOICE_ENGINE, 'voice_version' => (int)$val('voice_version', 0) + 1], 'update');
        return class_rules($pdo);
    }
    // Pass scores (7 Nov 2026): a little higher than the usual 70 for Giya AI and the quizzes (75), now that Giya
    // AI's scoring is calibrated; the tablet's own recognizer (no Pangasinan) stays at the usual 70.
    // Classes still at an earlier default (70, or 55 / 60 from 6 Nov) move once; a value a teacher chose is kept.
    static $passChecked = false;
    if (!$passChecked && (int)$val('pass_rev', 0) < 3) {
        $passChecked = true;
        $set = ['pass_rev' => 3];
        if (in_array((int)$val('ai_pass_score', 55), [55, 70], true)) $set['ai_pass_score'] = 75;
        if (in_array((int)$val('device_match', 60), [60, 70], true)) $set['device_match'] = 70;
        if ((int)$val('pass_rate', 70) === 70) $set['pass_rate'] = 75;
        save_settings($pdo, $set, 'update');
        return class_rules($pdo);
    }
    $levels = $latest(['lock_levels', 'pass_rate']);
    $voice = $latest(['ai_pass_score', 'device_match', 'voice_speed', 'slow_speed', 'voice_noise', 'voice_rhythm',
                      'syllable_rate', 'teacher_voice', 'woman_voice', 'syllable_voice']);
    return [
        'lock_levels' => isset($rows['lock_levels']) ? $rows['lock_levels']['value'] === '1' : (bool)DEFAULT_LOCK_LEVELS,
        'pass_rate' => max(50, min(100, (int)$val('pass_rate', DEFAULT_PASS_RATE))),
        'updated_by' => $levels['updated_by'] ?? null,
        'updated_at' => $levels['updated_at'] ?? null,
        'ai_pass_score' => (int)$clamp('ai_pass_score', (int)$val('ai_pass_score', AI_PASS_SCORE)),
        'device_match' => (int)$clamp('device_match', (int)$val('device_match', DEFAULT_DEVICE_MATCH)),
        'voice_speed' => round((float)$clamp('voice_speed', (float)$val('voice_speed', DEFAULT_VOICE_SPEED)), 2),
        'slow_speed' => round((float)$clamp('slow_speed', (float)$val('slow_speed', DEFAULT_SLOW_SPEED)), 2),
        'voice_noise' => round((float)$clamp('voice_noise', (float)$val('voice_noise', DEFAULT_VOICE_NOISE)), 2),
        'voice_rhythm' => round((float)$clamp('voice_rhythm', (float)$val('voice_rhythm', DEFAULT_VOICE_RHYTHM)), 2),
        'syllable_rate' => round((float)$clamp('syllable_rate', (float)$val('syllable_rate', DEFAULT_SYLLABLE_RATE)), 2),
        'teacher_voice' => (int)$clamp('teacher_voice', (int)$val('teacher_voice', DEFAULT_TEACHER_VOICE)),
        'woman_voice' => (int)$clamp('woman_voice', (int)$val('woman_voice', DEFAULT_WOMAN_VOICE)),
        'syllable_voice' => (int)$clamp('syllable_voice', (int)$val('syllable_voice', 1)),
        'voice_version' => (int)$val('voice_version', 0),
        'voice_updated_by' => $voice['updated_by'] ?? null,
        'voice_updated_at' => $voice['updated_at'] ?? null,
    ];
}

/** The rules a learner's tablet needs (sent with progress and quests). */
function public_rules(array $rules): array {
    return [
        'lock_levels' => $rules['lock_levels'],
        'pass_rate' => $rules['pass_rate'],
        'ai_pass_score' => $rules['ai_pass_score'],
        'device_match' => $rules['device_match'],
        'voice_version' => $rules['voice_version'],
    ];
}

/** Saves settings: ['name' => value, …]. */
function save_settings(PDO $pdo, array $values, string $by): void {
    ensure_admin_schema($pdo);
    $stmt = $pdo->prepare('INSERT INTO app_settings (name, value, updated_by) VALUES (?, ?, ?)
                           ON DUPLICATE KEY UPDATE value = VALUES(value), updated_by = VALUES(updated_by)');
    foreach ($values as $k => $v) $stmt->execute([$k, (string)$v, $by]);
}

/** Deletes Giya's saved voices (all of them, or one word's) and makes tablets fetch them again. */
function clear_saved_voices(PDO $pdo, string $by, ?string $slug = null): int {
    $dir = dirname(__DIR__) . '/audio/mms';
    $n = 0;
    $files = [];
    if ($slug === null) {
        $files = is_dir($dir) ? (glob($dir . '/*.wav') ?: []) : [];
    } else {   // every saved version of the word: {slug}[_slow][_syl][_t][_w].wav
        foreach (['', '_slow'] as $a) foreach (['', '_syl'] as $b) foreach (['', '_t'] as $c) foreach (['', '_w'] as $d) {
            $files[] = $dir . '/' . $slug . $a . $b . $c . $d . '.wav';
        }
        foreach (['', '_slow'] as $a) foreach (['', '_syl'] as $b) $files[] = $dir . '/' . $slug . $a . $b . '_sv.wav';
    }
    foreach ($files as $f) if (is_file($f) && @unlink($f)) $n++;
    $rules = class_rules($pdo);
    save_settings($pdo, ['voice_version' => $rules['voice_version'] + 1], $by);
    return $n;
}

/** Random seed of a word's Giya voice (0 until "Remake this word" is used). */
function voice_seed(PDO $pdo, string $slug): int {
    $stmt = $pdo->prepare('SELECT value FROM app_settings WHERE name = ?');
    $stmt->execute(['voice_seed_' . $slug]);
    return (int)($stmt->fetchColumn() ?: 0);
}

/** SQL predicate for the word cards counted toward lesson completion. */
function learn_word_cards(PDO $pdo): string {
    $path = dirname(__DIR__) . '/data/activity_words.json';
    $assigned = is_file($path) ? json_decode((string)file_get_contents($path), true) : null;
    if (!is_array($assigned) || !$assigned) return '1 = 1';
    $excluded = array_map(fn($word) => $pdo->quote((string)$word), array_keys($assigned));
    return 'BINARY LOWER(TRIM(w.pangasinan)) NOT IN (' . implode(', ', $excluded) . ')';
}

/** Learn Words uses category-wide cards. Keep this allocation in step with WordRepository. */
function lesson_word_selections(PDO $pdo): array {
    $pdo->exec('CREATE TABLE IF NOT EXISTS lesson_word_selections (
        topic_id INT UNSIGNED PRIMARY KEY,
        word_ids TEXT NOT NULL
    ) ENGINE=InnoDB');
    $out = [];
    foreach ($pdo->query('SELECT topic_id, word_ids FROM lesson_word_selections') as $row) {
        $ids = json_decode($row['word_ids'], true);
        if (is_array($ids) && $ids) $out[(int)$row['topic_id']] = $ids;
    }
    return $out;
}

function learn_lesson_progress(PDO $pdo, ?int $studentId, array $selections): array {
    $learnCards = learn_word_cards($pdo);
    $stmt = $pdo->prepare(
        "SELECT t.topic_id, t.name, COALESCE(t.category, t.name) AS category, w.word_id, ($learnCards) AS eligible,
                EXISTS(SELECT 1 FROM activity_results v WHERE v.word_id = w.word_id AND v.student_id = ? AND v.activity = 'learn_words') AS seen,
                EXISTS(SELECT 1 FROM activity_results r WHERE r.word_id = w.word_id AND r.student_id = ? AND r.is_correct = 1) AS learned
           FROM topics t JOIN words w ON w.topic_id = t.topic_id
          ORDER BY t.sort_order, t.topic_id, w.word_id");
    // Keep the original topic order even if a topic has only activity words.
    $stmt->execute([$studentId, $studentId]);
    $groups = [];
    foreach ($stmt as $row) {
        $category = $row['category'];
        $id = (int)$row['topic_id'];
        $groups[$category]['topics'][$id] = $row['name'];
        if ($row['eligible']) $groups[$category]['cards'][] = $row;
    }
    $lessons = [];
    foreach ($groups as $category => $group) {
        $cards = $group['cards'] ?? [];
        if (!$cards) continue;
        $remaining = count($cards);
        $sizes = [];
        for ($i = 0; $i < count($group['topics']); $i++) {
            $size = min(10, $i + ($category === 'Animals' ? 3 : 2));
            if ($remaining < $size) break;
            $sizes[] = $size;
            $remaining -= $size;
        }
        if (!$sizes) $sizes[] = $remaining;
        else $sizes[count($sizes) - 1] += $remaining;
        $byId = array_column($cards, null, 'word_id');
        $reserved = [];
        foreach ($group['topics'] as $id => $name) {
            foreach ($selections[$id] ?? [] as $wordId) $reserved[$wordId] = true;
        }
        $offset = 0;
        $i = 0;
        foreach ($group['topics'] as $id => $name) {
            $size = $sizes[$i++] ?? 0;
            $slice = array_slice($cards, $offset, $size);
            $offset += $size;
            if (isset($selections[$id])) {
                $slice = [];
                foreach ($selections[$id] as $wordId) {
                    if (isset($byId[$wordId])) $slice[] = $byId[$wordId];
                }
            } elseif ($reserved) {
                $slice = array_filter($slice, fn($row) => !isset($reserved[$row['word_id']]));
            }
            if (!$slice) continue;
            $lessons[] = ['topic_id' => $id, 'name' => $name, 'category' => $category, 'total' => count($slice),
                          'word_ids' => array_values(array_map('intval', array_column($slice, 'word_id'))),
                          'seen' => array_sum(array_column($slice, 'seen')),
                          'learned' => array_sum(array_column($slice, 'learned'))];
        }
    }
    return $lessons;
}

/** Topic ids the student may open (locked levels on), or null when every topic is open. */
function open_topic_ids(PDO $pdo, int $studentId, array $rules): ?array {
    if (!$rules['lock_levels']) return null;
    $topics = topic_locks(learn_lesson_progress($pdo, $studentId, []), $rules);
    return array_values(array_map(fn($t) => $t['topic_id'], array_filter($topics, fn($t) => $t['unlocked'])));
}

function save_class_rules(PDO $pdo, bool $lock, int $passRate, string $by): void {
    ensure_admin_schema($pdo);
    $stmt = $pdo->prepare('INSERT INTO app_settings (name, value, updated_by) VALUES (?, ?, ?)
                           ON DUPLICATE KEY UPDATE value = VALUES(value), updated_by = VALUES(updated_by)');
    $stmt->execute(['lock_levels', $lock ? '1' : '0', $by]);
    $stmt->execute(['pass_rate', (string)$passRate, $by]);
}

// ---------------------------------------------------------------- quiz levels

/** Score of one quiz run in %. Questions not answered (time ran out) count as wrong. */
function quiz_percent(?string $difficulty, int $correct, int $answered): int {
    $questions = QUIZ_QUESTIONS[$difficulty ?? ''] ?? 0;
    return (int)round(100 * $correct / max(1, $questions, $answered));
}

/**
 * Adds best_percent, passed, unlocked and needs to each quiz level
 * ($levels from student_report, easy → medium → hard; $history = every quiz run).
 */
function quiz_level_locks(array $levels, array $history, array $rules): array {
    $prevPassed = true;
    $prevName = null;
    foreach ($levels as &$l) {
        $best = null;
        foreach ($history as $h) {
            if ($h['difficulty'] !== $l['difficulty']) continue;
            $p = quiz_percent($h['difficulty'], (int)$h['correct'], (int)$h['total']);
            if ($best === null || $p > $best) $best = $p;
        }
        $l['best_percent'] = $best;
        $l['passed'] = $best !== null && $best >= $rules['pass_rate'];
        $l['questions'] = QUIZ_QUESTIONS[$l['difficulty']] ?? null;
        // Open when: lock is off, it's the first level, the level before was passed,
        // or the student already played this level.
        $l['unlocked'] = !$rules['lock_levels'] || $prevPassed || $l['tries'] > 0;
        $l['needs'] = $l['unlocked'] ? null : $prevName;
        $prevPassed = $l['passed'];
        $prevName = LEVEL_NAMES[$l['difficulty']] ?? $l['difficulty'];
    }
    return $levels;
}

// ---------------------------------------------------------------- topics

/**
 * Adds finished, unlocked and needs to each topic ($topics in sort order, with
 * total = words in the topic and seen = word cards the student looked at).
 */
function topic_locks(array $topics, array $rules): array {
    $prev = [];   // category => [finished, name] of its last lesson so far
    foreach ($topics as &$t) {
        $cat = (string)($t['category'] ?? $t['name']);
        // Finished: at least pass_rate % of the lesson's word cards looked at (75 %: 7 of 9).
        $t['finished'] = $t['total'] > 0 && $t['seen'] * 100 >= $rules['pass_rate'] * $t['total'];
        [$prevFinished, $prevName] = $prev[$cat] ?? [true, null];   // the first lesson of a topic is open
        $t['unlocked'] = !$rules['lock_levels'] || $prevFinished;
        $t['needs'] = $t['unlocked'] ? null : $prevName;
        $prev[$cat] = [$t['unlocked'] && $t['finished'], $t['name']];
    }
    return $topics;
}

// ---------------------------------------------------------------- quests

/** How many quests a day and a week. */
const DAILY_QUESTS = 4;
const WEEKLY_QUESTS = 4;

/**
 * Quest pools: many different tasks (14 kinds, each with easier and harder goals), so the quests
 * don't go round in the same small circle. Each day (and week) a learner gets DAILY_QUESTS
 * (WEEKLY_QUESTS) of different kinds, picked for that learner and that day, and never the same
 * kinds as the day (week) before when there are enough others.
 */
function quest_pool(string $period): array {
    $q = fn($key, $metric, $goal, $emoji, $title) => ['key' => $key, 'metric' => $metric, 'goal' => $goal, 'emoji' => $emoji, 'title' => $title];
    if ($period === 'daily') return [
        $q('d_correct8',  'correct',      8, '✅', 'Get 8 answers right'),
        $q('d_correct12', 'correct',     12, '✅', 'Get 12 answers right'),
        $q('d_correct15', 'correct',     15, '✅', 'Get 15 answers right'),
        $q('d_cards4',    'cards',        4, '📖', 'Look at 4 word cards'),
        $q('d_cards6',    'cards',        6, '📖', 'Look at 6 word cards'),
        $q('d_cards8',    'cards',        8, '📖', 'Look at 8 word cards'),
        $q('d_new3',      'new_words',    3, '🌱', 'Learn 3 new words'),
        $q('d_new5',      'new_words',    5, '🌱', 'Learn 5 new words'),
        $q('d_listen4',   'listen_find',  4, '👂', 'Find 4 words in Listen & Find'),
        $q('d_listen6',   'listen_find',  6, '👂', 'Find 6 words in Listen & Find'),
        $q('d_listen8',   'listen_find',  8, '👂', 'Find 8 words in Listen & Find'),
        $q('d_say3',      'say_it',       3, '🎤', 'Say 3 words right in Say It!'),
        $q('d_say5',      'say_it',       5, '🎤', 'Say 5 words right in Say It!'),
        $q('d_saytry5',   'say_tries',    5, '🗣️', 'Practise saying 5 words in Say It!'),
        $q('d_saytry8',   'say_tries',    8, '🗣️', 'Practise saying 8 words in Say It!'),
        $q('d_build3',    'build_word',   3, '🧩', 'Build 3 words'),
        $q('d_build5',    'build_word',   5, '🧩', 'Build 5 words'),
        $q('d_review3',   'review',       3, '🔁', 'Get 3 right in Smart Review'),
        $q('d_review5',   'review',       5, '🔁', 'Get 5 right in Smart Review'),
        $q('d_quiz1',     'quizzes',      1, '📝', 'Take a quiz'),
        $q('d_quiz2',     'quizzes',      2, '📝', 'Take 2 quizzes'),
        $q('d_pass1',     'quiz_pass',    1, '🏁', 'Pass a quiz'),
        $q('d_words6',    'words_right',  6, '🔤', 'Get 6 different words right'),
        $q('d_words10',   'words_right', 10, '🔤', 'Get 10 different words right'),
        $q('d_games2',    'activities',   2, '🎲', 'Play 2 different games'),
        $q('d_games3',    'activities',   3, '🎲', 'Play 3 different games'),
        $q('d_row5',      'in_a_row',     5, '🔥', 'Get 5 right in a row'),
        $q('d_row8',      'in_a_row',     8, '🔥', 'Get 8 right in a row'),
        $q('d_memory3',   'memory_match', 3, '🃏', 'Match 3 pairs in Memory Match'),
        $q('d_memory6',   'memory_match', 6, '🃏', 'Match 6 pairs in Memory Match'),
        $q('d_animal3',   'animal_sounds',3, '🐾', 'Find 3 animals in Animal Sounds'),
        $q('d_yesno5',    'yes_no',       5, '👍', 'Get 5 right in Yes or No'),
        $q('d_yesno8',    'yes_no',       8, '👍', 'Get 8 right in Yes or No'),
        $q('d_map1',      'map_levels',   1, '🍬', 'Finish a level on the Word Map'),
        $q('d_map3',      'map_levels',   3, '🍬', 'Finish 3 levels on the Word Map'),
    ];
    return [
        $q('w_days3',     'days',         3, '📅', 'Play on 3 different days'),
        $q('w_days4',     'days',         4, '📅', 'Play on 4 different days'),
        $q('w_days5',     'days',         5, '📅', 'Play on 5 different days'),
        $q('w_correct50', 'correct',     50, '✅', 'Get 50 answers right'),
        $q('w_correct70', 'correct',     70, '✅', 'Get 70 answers right'),
        $q('w_pass2',     'quiz_pass',    2, '🏁', 'Pass 2 quizzes'),
        $q('w_pass3',     'quiz_pass',    3, '🏁', 'Pass 3 quizzes'),
        $q('w_perfect',   'quiz_perfect', 1, '💯', 'Get every answer right in a quiz'),
        $q('w_say12',     'say_it',      12, '🎤', 'Say 12 words right in Say It!'),
        $q('w_say20',     'say_it',      20, '🎤', 'Say 20 words right in Say It!'),
        $q('w_saytry25',  'say_tries',   25, '🗣️', 'Practise saying 25 words in Say It!'),
        $q('w_cards15',   'cards',       15, '📖', 'Look at 15 word cards'),
        $q('w_cards25',   'cards',       25, '📖', 'Look at 25 word cards'),
        $q('w_new10',     'new_words',   10, '🌱', 'Learn 10 new words'),
        $q('w_new15',     'new_words',   15, '🌱', 'Learn 15 new words'),
        $q('w_review12',  'review',      12, '🔁', 'Get 12 right in Smart Review'),
        $q('w_review20',  'review',      20, '🔁', 'Get 20 right in Smart Review'),
        $q('w_build10',   'build_word',  10, '🧩', 'Build 10 words'),
        $q('w_build15',   'build_word',  15, '🧩', 'Build 15 words'),
        $q('w_listen15',  'listen_find', 15, '👂', 'Find 15 words in Listen & Find'),
        $q('w_listen25',  'listen_find', 25, '👂', 'Find 25 words in Listen & Find'),
        $q('w_words25',   'words_right', 25, '🔤', 'Get 25 different words right'),
        $q('w_words40',   'words_right', 40, '🔤', 'Get 40 different words right'),
        $q('w_games5',    'activities',   5, '🎲', 'Play 5 different games'),
        $q('w_row10',     'in_a_row',    10, '🔥', 'Get 10 right in a row'),
        $q('w_row15',     'in_a_row',    15, '🔥', 'Get 15 right in a row'),
        $q('w_memory15',  'memory_match',15, '🃏', 'Match 15 pairs in Memory Match'),
        $q('w_animal10',  'animal_sounds',10,'🐾', 'Find 10 animals in Animal Sounds'),
        $q('w_yesno20',   'yes_no',      20, '👍', 'Get 20 right in Yes or No'),
        $q('w_map10',     'map_levels',  10, '🍬', 'Finish 10 levels on the Word Map'),
    ];
}

/** Kinds of quests that are about the same thing (only one of each in a day's or week's set). */
const QUEST_FAMILY = [
    'quizzes' => 'quiz', 'quiz_pass' => 'quiz', 'quiz_perfect' => 'quiz',
    'say_it' => 'say', 'say_tries' => 'say',
    'cards' => 'cards', 'new_words' => 'cards',
    'correct' => 'answers', 'words_right' => 'answers', 'in_a_row' => 'answers',
];

/**
 * The quests of one day/week for one student: $count quests of DIFFERENT kinds, in an order that
 * depends on the student and the day (so classmates get different ones). So it doesn't go round in
 * a circle: no quest is repeated within 3 days (weeks), and at least half of the kinds are different
 * from the day (week) before, while the mix of kinds keeps changing.
 * To know the days before exactly, the sets are worked out day by day from QUEST_START.
 */
const QUEST_START = '2026-11-02';

function pick_quests(string $period, string $periodStart, int $studentId, ?int $count = null): array {
    static $memo = [];
    $count ??= $period === 'daily' ? DAILY_QUESTS : WEEKLY_QUESTS;
    $step = $period === 'daily' ? '+1 day' : '+7 days';
    $first = $period === 'daily' ? QUEST_START : date('Y-m-d', strtotime(QUEST_START . ' monday this week'));
    $day = max($first, $periodStart);
    if ($period === 'weekly') $day = date('Y-m-d', strtotime($day . ' monday this week'));
    $recent = [];      // the last 3 sets
    $picked = [];
    for ($d = $first; $d <= $day; $d = date('Y-m-d', strtotime($d . ' ' . $step))) {
        $key = "$period|$studentId|$count|$d";
        $memo[$key] ??= quest_set($period, $d, $studentId, $count, $recent);
        $picked = $memo[$key];
        $recent[] = $picked;
        if (count($recent) > 3) array_shift($recent);
    }
    return $picked;
}

/** One set: the pool in an order for this student and day, one quest per kind, after $recent sets. */
function quest_set(string $period, string $day, int $studentId, int $count, array $recent): array {
    $pool = quest_pool($period);
    usort($pool, fn($a, $b) => crc32("$day|$studentId|{$a['key']}") <=> crc32("$day|$studentId|{$b['key']}"));
    $family = fn($q) => QUEST_FAMILY[$q['metric']] ?? $q['metric'];
    $recentKeys = [];
    foreach ($recent as $set) foreach ($set as $q) $recentKeys[$q['key']] = true;
    $avoidFamilies = [];      // half of the kinds of the day before (its first quests)
    $last = $recent ? $recent[count($recent) - 1] : [];
    foreach (array_slice($last, 0, intdiv($count + 1, 2)) as $q) $avoidFamilies[$family($q)] = true;
    $picked = [];
    $used = [];
    // 1: new quests of new kinds; 2: allow recent quests; 3: allow yesterday's kinds too.
    foreach ([[true, true], [true, false], [false, false]] as [$noFamily, $noRecent]) {
        foreach ($pool as $q) {
            if (count($picked) >= $count) break 2;
            $f = $family($q);
            if (isset($used[$f]) || ($noFamily && isset($avoidFamilies[$f])) || ($noRecent && isset($recentKeys[$q['key']]))) continue;
            $picked[] = $q;
            $used[$f] = true;
        }
    }
    return $picked;
}

/** Counts for the quests, from $from (a date) until now. */
function quest_metrics(PDO $pdo, int $studentId, string $from, int $passRate): array {
    $stmt = $pdo->prepare(
        "SELECT COALESCE(SUM(activity NOT IN ('learn_words', 'map_done') AND is_correct = 1), 0)  AS correct,
                COUNT(DISTINCT CASE WHEN activity = 'learn_words'
                                    THEN CONCAT(word_id, '@', DATE(created_at)) END) AS cards,
                COALESCE(SUM(activity = 'listen_find' AND is_correct = 1), 0)  AS listen_find,
                COALESCE(SUM(activity = 'say_it'      AND is_correct = 1), 0)  AS say_it,
                COALESCE(SUM(activity = 'say_it'), 0)                          AS say_tries,
                COALESCE(SUM(activity = 'build_word'  AND is_correct = 1), 0)  AS build_word,
                COALESCE(SUM(activity = 'review'      AND is_correct = 1), 0)  AS review,
                COALESCE(SUM(activity = 'memory_match'  AND is_correct = 1), 0) AS memory_match,
                COALESCE(SUM(activity = 'animal_sounds' AND is_correct = 1), 0) AS animal_sounds,
                COALESCE(SUM(activity = 'yes_no'        AND is_correct = 1), 0) AS yes_no,
                COUNT(DISTINCT CASE WHEN activity NOT IN ('learn_words', 'map_done') AND is_correct = 1 THEN word_id END) AS words_right,
                COUNT(DISTINCT CASE WHEN activity NOT IN ('learn_words', 'map_done') THEN activity END) AS activities,
                COALESCE(SUM(activity = 'map_done'), 0)                       AS map_levels,
                COUNT(DISTINCT DATE(created_at))                               AS days
           FROM activity_results WHERE student_id = ? AND created_at >= ?");
    $stmt->execute([$studentId, $from]);
    $m = array_map('intval', $stmt->fetch());

    // New words: word cards looked at for the first time in this period.
    $stmt = $pdo->prepare(
        "SELECT COUNT(DISTINCT a.word_id) FROM activity_results a
          WHERE a.student_id = ? AND a.activity = 'learn_words' AND a.created_at >= ?
            AND NOT EXISTS (SELECT 1 FROM activity_results b
                             WHERE b.student_id = a.student_id AND b.word_id = a.word_id
                               AND b.activity = 'learn_words' AND b.created_at < ?)");
    $stmt->execute([$studentId, $from, $from]);
    $m['new_words'] = (int)$stmt->fetchColumn();

    // Longest run of right answers in a row (word cards don't count as answers).
    $stmt = $pdo->prepare(
        "SELECT is_correct FROM activity_results
          WHERE student_id = ? AND created_at >= ? AND activity NOT IN ('learn_words', 'map_done')
          ORDER BY created_at, result_id LIMIT 5000");
    $stmt->execute([$studentId, $from]);
    $run = 0;
    $m['in_a_row'] = 0;
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $ok) {
        $run = (int)$ok === 1 ? $run + 1 : 0;
        $m['in_a_row'] = max($m['in_a_row'], $run);
    }

    // Quiz runs that started in this period (3+ answers counts as taking a quiz).
    $stmt = $pdo->prepare(
        "SELECT MAX(difficulty) AS difficulty, SUM(is_correct) AS correct, COUNT(*) AS total
           FROM activity_results
          WHERE student_id = ? AND activity = 'quiz' AND session_code IS NOT NULL
          GROUP BY session_code HAVING MIN(created_at) >= ?");
    $stmt->execute([$studentId, $from]);
    $m['quizzes'] = 0;
    $m['quiz_pass'] = 0;
    $m['quiz_perfect'] = 0;
    foreach ($stmt->fetchAll() as $run) {
        if ((int)$run['total'] >= 3) $m['quizzes']++;
        $percent = quiz_percent($run['difficulty'], (int)$run['correct'], (int)$run['total']);
        if ($percent >= $passRate) $m['quiz_pass']++;
        if ($percent >= 100 && (int)$run['total'] >= 3) $m['quiz_perfect']++;
    }
    return $m;
}

/**
 * Today's and this week's quests for one student, plus quest totals.
 * When $record is true, a finished set is saved (once) in quest_completions;
 * 'just_completed' then lists 'daily' / 'weekly' for sets finished by THIS call.
 */
function quest_board(PDO $pdo, int $studentId, array $rules, bool $record = true): array {
    ensure_admin_schema($pdo);
    $now = $pdo->query("SELECT CURDATE() AS today,
                               DATE_SUB(CURDATE(), INTERVAL WEEKDAY(CURDATE()) DAY) AS monday,
                               TIMESTAMPDIFF(SECOND, NOW(), CURDATE() + INTERVAL 1 DAY) AS day_left,
                               TIMESTAMPDIFF(SECOND, NOW(), DATE_SUB(CURDATE(), INTERVAL WEEKDAY(CURDATE()) DAY) + INTERVAL 7 DAY) AS week_left")->fetch();
    $board = ['just_completed' => []];
    foreach (['daily' => [$now['today'], (int)$now['day_left']], 'weekly' => [$now['monday'], (int)$now['week_left']]] as $period => [$start, $left]) {
        $m = quest_metrics($pdo, $studentId, $start, $rules['pass_rate']);
        $quests = [];
        foreach (pick_quests($period, (string)$start, $studentId) as $q) {
            $value = $m[$q['metric']] ?? 0;
            $quests[] = ['key' => $q['key'], 'metric' => $q['metric'], 'emoji' => $q['emoji'], 'title' => $q['title'],
                         'progress' => min($value, $q['goal']), 'goal' => $q['goal'], 'done' => $value >= $q['goal']];
        }
        $done = count(array_filter($quests, fn($q) => $q['done'])) === count($quests);
        if ($done && $record) {
            $ins = $pdo->prepare('INSERT IGNORE INTO quest_completions (student_id, period, period_start) VALUES (?, ?, ?)');
            $ins->execute([$studentId, $period, $start]);
            if ($ins->rowCount() > 0) $board['just_completed'][] = $period;
        }
        $board[$period] = ['starts' => $start, 'ends_in_seconds' => max(0, $left), 'done' => $done, 'quests' => $quests];
    }

    $stmt = $pdo->prepare('SELECT period, COUNT(*) AS n FROM quest_completions WHERE student_id = ? GROUP BY period');
    $stmt->execute([$studentId]);
    $sets = ['daily' => 0, 'weekly' => 0];
    foreach ($stmt->fetchAll() as $r) $sets[$r['period']] = (int)$r['n'];
    $board['daily_sets'] = $sets['daily'];
    $board['weekly_sets'] = $sets['weekly'];

    // Quest streak: days in a row (up to today, or up to yesterday if today isn't done yet).
    $stmt = $pdo->prepare("SELECT period_start FROM quest_completions WHERE student_id = ? AND period = 'daily' ORDER BY period_start DESC LIMIT 400");
    $stmt->execute([$studentId]);
    $streak = 0;
    $dayBefore = fn(string $d) => date('Y-m-d', strtotime($d . ' -1 day'));
    $expect = (string)$now['today'];
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $i => $d) {
        if ($i === 0 && $d === $dayBefore($expect)) $expect = $d; // today not finished yet: count from yesterday
        if ($d !== $expect) break;
        $streak++;
        $expect = $dayBefore($d);
    }
    $board['streak'] = $streak;
    return $board;
}

/** The quest badges (also part of every student's badge list). */
function quest_badges(array $quests): array {
    $daily = (int)($quests['daily_sets'] ?? 0);
    $weekly = (int)($quests['weekly_sets'] ?? 0);
    $b = fn($key, $emoji, $title, $desc, $value, $goal) =>
        ['key' => $key, 'emoji' => $emoji, 'title' => $title, 'description' => $desc,
         'progress' => min($value, $goal), 'goal' => $goal, 'earned' => $value >= $goal];
    return [
        $b('quest_day', '🎯', 'Quest starter', 'Finish all your daily quests', $daily, 1),
        $b('quest_hero', '🗓️', 'Quest hero', 'Finish your daily quests on 7 days', $daily, 7),
        $b('quest_week', '🏅', 'Weekly champion', 'Finish all your weekly quests', $weekly, 1),
        $b('quest_legend', '👑', 'Quest legend', 'Finish your weekly quests 4 times', $weekly, 4),
    ];
}

// ---------------------------------------------------------------- voice check (calibration)

/** Same file name rule as the app (audio_service.dart) and ai_service/pregenerate_audio.py. */
function audio_slug(string $text): string {
    $map = ['à'=>'a','á'=>'a','â'=>'a','ä'=>'a','ã'=>'a','è'=>'e','é'=>'e','ê'=>'e','ë'=>'e','ì'=>'i','í'=>'i','î'=>'i','ï'=>'i',
            'ò'=>'o','ó'=>'o','ô'=>'o','ö'=>'o','õ'=>'o','ù'=>'u','ú'=>'u','û'=>'u','ü'=>'u','ñ'=>'n'];
    $s = strtr(mb_strtolower(trim($text)), $map);
    $s = preg_replace('/\s+/u', '_', $s);
    return preg_replace('/[^a-z_]/', '', $s);
}


/**
 * How well Giya AI ('ai') or the tablet's recognizer ('device') agreed with the teacher,
 * and the pass score that would agree best.
 *   tests, said_right, said_wrong
 *   current      the pass score in use; accuracy, false_accepts (said wrong but passed),
 *                false_rejects (said right but failed) at that score
 *   suggested    best pass score (null until there are 10+ tests with 3+ of each kind)
 *   curve        accuracy for every pass score 40, 45, … 95
 */
function voice_test_stats(PDO $pdo, string $engine, int $current): array {
    $stmt = $pdo->prepare('SELECT score, said_right FROM voice_tests WHERE engine = ?');
    $stmt->execute([$engine]);
    $tests = array_map(fn($r) => [(int)$r['score'], (int)$r['said_right'] === 1], $stmt->fetchAll());
    $n = count($tests);
    $right = count(array_filter($tests, fn($t) => $t[1]));
    $at = function (int $pass) use ($tests, $n) {
        $fa = $fr = 0;
        foreach ($tests as [$score, $saidRight]) {
            $passed = $score >= $pass;
            if ($passed && !$saidRight) $fa++;
            if (!$passed && $saidRight) $fr++;
        }
        return ['pass_score' => $pass, 'accuracy' => $n ? (int)round(100 * ($n - $fa - $fr) / $n) : null,
                'false_accepts' => $fa, 'false_rejects' => $fr];
    };
    $curve = [];
    for ($p = 40; $p <= 95; $p += 5) $curve[] = $at($p);
    $suggested = null;
    if ($n >= 10 && $right >= 3 && $n - $right >= 3) {
        foreach ($curve as $c) {
            // Best accuracy; on a tie, the score closest to the one in use.
            if ($suggested === null || $c['accuracy'] > $suggested['accuracy']
                || ($c['accuracy'] === $suggested['accuracy'] && abs($c['pass_score'] - $current) < abs($suggested['pass_score'] - $current))) {
                $suggested = $c;
            }
        }
    }
    return ['engine' => $engine, 'tests' => $n, 'said_right' => $right, 'said_wrong' => $n - $right,
            'current' => $at($current), 'suggested' => $suggested, 'curve' => $curve];
}
