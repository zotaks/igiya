<?php
// Builds one student's full progress report. Used by progress.php (the
// student's own "My Progress" screen) and admin.php (the Admin Dashboard).
//   summary        words learned, stars, days played, totals, online flag
//   topics         words learned per topic (learned = answered correctly at least once)
//   activities     tries and correct answers per activity
//   quiz_levels    best score, number of tries and last score per level (easy/medium/hard)
//   quiz_history   every quiz run, newest first
//   recent         the last 15 saved answers
//   last_quiz      the most recent quiz run
//   mastered_words list of words answered correctly
//   rules          class rules: lock_levels, pass_rate (see levels_lib.php)
//   quests         today's and this week's quests, quest sets finished, quest streak
// Topics and quiz levels also say whether they are unlocked (locked-levels mode).
// Stars: each quiz level gives one star per correct answer in its best run
// (so the Easy quiz is worth up to 5 stars, Medium 8, Hard 10).
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/levels_lib.php';
require_once __DIR__ . '/game_lib.php';

/** Casts the given keys of every row to int (MySQL returns strings). */
function int_rows(array $rows, array $keys): array {
    foreach ($rows as &$r) {
        foreach ($keys as $k) if (array_key_exists($k, $r) && $r[$k] !== null) $r[$k] = (int)$r[$k];
    }
    return $rows;
}

/** Casts a student_progress row: numbers become ints, names and dates stay text. */
function progress_row(array $row): array {
    foreach ($row as $k => $v) {
        if (in_array($k, ['full_name', 'last_activity', 'last_seen', 'last_login', 'created_at'], true)) continue;
        // seconds_since_seen stays null for a student the app never reported
        $row[$k] = ($k === 'seconds_since_seen' && $v === null) ? null : (int)$v;
    }
    $row['online'] = isset($row['seconds_since_seen']) && $row['seconds_since_seen'] <= ONLINE_SECONDS;
    return $row;
}

/** Full report for one student, or null if the student doesn't exist.
 *  $teacher adds which tablet the name is linked to. */
function student_report(PDO $pdo, int $studentId, bool $teacher = false, bool $recordQuests = true): ?array {
    ensure_device_columns($pdo);
    ensure_admin_schema($pdo);
    $q = function (string $sql, array $args = []) use ($pdo) {
        $stmt = $pdo->prepare($sql);
        $stmt->execute($args);
        return $stmt->fetchAll();
    };

    $s = $q('SELECT p.*, s.created_at, s.last_login, TIMESTAMPDIFF(SECOND, s.last_seen, NOW()) AS seconds_since_seen
               FROM student_progress p JOIN students s ON s.student_id = p.student_id
              WHERE p.student_id = ?', [$studentId]);
    if (!$s) return null;
    $summary = progress_row($s[0]);
    $summary['avatar'] = avatar_decode($q('SELECT avatar FROM students WHERE student_id = ?', [$studentId])[0]['avatar'] ?? null);
    unset($summary['seconds_since_seen']);
    $summary['joined'] = $summary['created_at'];
    if ($teacher) {
        $dev = $q('SELECT device_id, device_linked_at FROM students WHERE student_id = ?', [$studentId])[0];
        $summary['tablet_linked'] = !empty($dev['device_id']);
        $summary['tablet_linked_at'] = $dev['device_linked_at'];
    }
    $summary['total_words'] = (int)$pdo->query('SELECT COUNT(*) FROM words')->fetchColumn();
    $summary['days_played'] = (int)$q('SELECT COUNT(DISTINCT DATE(created_at)) AS d FROM activity_results WHERE student_id = ?', [$studentId])[0]['d'];

    $rules = class_rules($pdo);
    // learned = answered right at least once; seen = word card looked at in Learn Words
    $topics = int_rows($q(
        "SELECT t.topic_id, t.name, COALESCE(t.category, t.name) AS category,
                COUNT(*) AS total,
                SUM(EXISTS(SELECT 1 FROM activity_results r WHERE r.word_id = w.word_id AND r.student_id = ? AND r.is_correct = 1)) AS learned,
                SUM(EXISTS(SELECT 1 FROM activity_results v WHERE v.word_id = w.word_id AND v.student_id = ? AND v.activity = 'learn_words')) AS seen
           FROM topics t
           JOIN words w ON w.topic_id = t.topic_id
          GROUP BY t.topic_id, t.name, t.category, t.sort_order
          ORDER BY t.sort_order, t.topic_id", [$studentId, $studentId]), ['topic_id', 'total', 'learned', 'seen']);
    $topics = topic_locks($topics, $rules);
    // A teacher may grant access without fabricating learning results.
    ensure_learner_unlock_table($pdo);
    $accessStmt = $pdo->prepare('SELECT unlock_all FROM igiya_learner_unlocks WHERE student_id = ?');
    $accessStmt->execute([$studentId]);
    $unlockAll = (bool)$accessStmt->fetchColumn();
    if ($unlockAll) foreach ($topics as &$t) { $t['unlocked'] = true; $t['needs'] = null; }
    unset($t);

    $activities = int_rows($q(
        'SELECT activity, COUNT(*) AS tries, SUM(is_correct) AS correct, MAX(created_at) AS last_played
           FROM activity_results WHERE student_id = ?
          GROUP BY activity', [$studentId]), ['tries', 'correct']);

    $history = int_rows($q(
        "SELECT session_code, MAX(difficulty) AS difficulty, SUM(is_correct) AS correct, COUNT(*) AS total, MAX(created_at) AS taken_at
           FROM activity_results
          WHERE student_id = ? AND activity = 'quiz' AND session_code IS NOT NULL
          GROUP BY session_code
          ORDER BY taken_at DESC", [$studentId]), ['correct', 'total']);

    $levels = [];
    foreach (['easy', 'medium', 'hard'] as $lvl) {
        $runs = array_values(array_filter($history, fn($h) => $h['difficulty'] === $lvl));
        $best = null;
        foreach ($runs as $r) if ($best === null || $r['correct'] > $best['correct']) $best = $r;
        $levels[] = [
            'difficulty' => $lvl,
            'tries' => count($runs),
            'best_correct' => $best['correct'] ?? null,
            'best_total' => $best['total'] ?? null,
            'last_correct' => $runs[0]['correct'] ?? null,
            'last_total' => $runs[0]['total'] ?? null,
            'last_taken' => $runs[0]['taken_at'] ?? null,
        ];
    }
    $levels = quiz_level_locks($levels, $history, $rules);
    if ($unlockAll) foreach ($levels as &$l) { $l['unlocked'] = true; $l['needs'] = null; }
    unset($l);
    $summary['stars'] = array_sum(array_map(fn($l) => (int)($l['best_correct'] ?? 0), $levels));
    $summary['quizzes_taken'] = count($history);

    $recent = int_rows($q(
        'SELECT r.activity, r.difficulty, w.pangasinan, w.english, r.is_correct, r.answer_given, r.created_at
           FROM activity_results r JOIN words w ON w.word_id = r.word_id
          WHERE r.student_id = ? ORDER BY r.created_at DESC, r.result_id DESC LIMIT 15', [$studentId]), ['is_correct']);

    $mastered = int_rows($q(
        'SELECT DISTINCT w.word_id, w.pangasinan, w.english
           FROM activity_results r JOIN words w ON w.word_id = r.word_id
          WHERE r.student_id = ? AND r.is_correct = 1
          ORDER BY w.pangasinan', [$studentId]), ['word_id']);

    // AI pronunciation scores (Meta MMS)
    $pron = $q('SELECT COUNT(*) AS tries, ROUND(AVG(score)) AS avg_score, MAX(score) AS best FROM pronunciation_scores WHERE student_id = ?', [$studentId])[0];
    $pronWords = int_rows($q(
        'SELECT w.word_id, w.pangasinan, MAX(p.score) AS best, ROUND(AVG(p.score)) AS avg_score, COUNT(*) AS tries
           FROM pronunciation_scores p JOIN words w ON w.word_id = p.word_id
          WHERE p.student_id = ? GROUP BY w.word_id, w.pangasinan ORDER BY avg_score ASC', [$studentId]),
        ['word_id', 'best', 'avg_score', 'tries']);
    $summary['pronunciation_tries'] = (int)$pron['tries'];
    $summary['pronunciation_avg'] = $pron['avg_score'] === null ? null : (int)$pron['avg_score'];

    $review = review_words($pdo, $studentId);
    $quests = quest_board($pdo, $studentId, $rules, $recordQuests);
    unset($quests['just_completed']);
    $game = game_summary($pdo, $studentId);
    $badges = array_merge(student_badges($pdo, $studentId, $summary, $topics, $levels, $pronWords, $quests),
                          game_badges($game['streak'], (array)$game['map']));
    $summary['badges_earned'] = count(array_filter($badges, fn($b) => $b['earned']));
    $summary['levels_passed'] = count(array_filter($levels, fn($l) => $l['passed']));
    $summary['topics_finished'] = count(array_filter($topics, fn($t) => $t['finished']));
    $summary['topics_unlocked'] = count(array_filter($topics, fn($t) => $t['unlocked']));

    return [
        'summary' => $summary,
        'game' => $game,
        'unlock_all' => $unlockAll,
        'rules' => public_rules($rules),
        'quests' => $quests,
        'review' => $review,
        'badges' => $badges,
        'pronunciation' => $pronWords,
        'topics' => $topics,
        'activities' => $activities,
        'quiz_levels' => $levels,
        'quiz_history' => $history,
        'last_quiz' => $history[0] ?? null,
        'recent' => $recent,
        'mastered_words' => $mastered,
    ];
}

/** Total quiz stars for every student: [student_id => stars]. */
function stars_by_student(PDO $pdo): array {
    $rows = $pdo->query(
        "SELECT student_id, difficulty, MAX(correct) AS best FROM (
            SELECT student_id, session_code, MAX(difficulty) AS difficulty, SUM(is_correct) AS correct
              FROM activity_results
             WHERE activity = 'quiz' AND session_code IS NOT NULL
             GROUP BY student_id, session_code
         ) runs GROUP BY student_id, difficulty")->fetchAll();
    $stars = [];
    foreach ($rows as $r) $stars[(int)$r['student_id']] = ($stars[(int)$r['student_id']] ?? 0) + (int)$r['best'];
    return $stars;
}

/**
 * Smart Review (AI-assisted practice): the words this student most needs.
 * Each word the student has answered gets a "need" score:
 *   +2 for every wrong answer, -1 for every right answer,
 *   +3 if the LAST answer was wrong, +2 if the AI pronunciation score is under the class pass score,
 *   +0.2 for every day since it was last practised (forgetting).
 * Words with the highest need come first. If fewer than $limit words need practice,
 * new words the student hasn't tried yet are added.
 * Returns [{word_id, pangasinan, english, reason, need}].
 */
function review_words(PDO $pdo, int $studentId, int $limit = 6): array {
    ensure_admin_schema($pdo);
    $rules = class_rules($pdo);
    $passScore = $rules['ai_pass_score'];
    $stmt = $pdo->prepare(
        "SELECT r.word_id, w.pangasinan, w.english,
                SUM(r.is_correct = 0) AS wrong, SUM(r.is_correct = 1) AS right_answers,
                MAX(r.created_at) AS last_at,
                DATEDIFF(NOW(), MAX(r.created_at)) AS days_ago,
                (SELECT r2.is_correct FROM activity_results r2
                  WHERE r2.student_id = ? AND r2.word_id = r.word_id AND r2.activity NOT IN ('learn_words', 'map_done')
                  ORDER BY r2.created_at DESC, r2.result_id DESC LIMIT 1) AS last_correct,
                (SELECT ROUND(AVG(p.score)) FROM pronunciation_scores p
                  WHERE p.student_id = ? AND p.word_id = r.word_id) AS pron
           FROM activity_results r JOIN words w ON w.word_id = r.word_id
          WHERE r.student_id = ? AND r.activity NOT IN ('learn_words', 'map_done')
          GROUP BY r.word_id, w.pangasinan, w.english");
    $stmt->execute([$studentId, $studentId, $studentId]);
    $list = [];
    foreach ($stmt->fetchAll() as $r) {
        $wrong = (int)$r['wrong']; $right = (int)$r['right_answers'];
        $pron = $r['pron'] === null ? null : (int)$r['pron'];
        $lastWrong = $r['last_correct'] !== null && (int)$r['last_correct'] === 0;
        $need = 2 * $wrong - $right + ($lastWrong ? 3 : 0)
              + ($pron !== null && $pron < $passScore ? 2 : 0)
              + 0.2 * (int)$r['days_ago'];
        if ($need <= 0) continue;
        if ($lastWrong) $reason = 'Missed last time';
        elseif ($pron !== null && $pron < $passScore) $reason = 'Say it more clearly';
        else $reason = 'Missed ' . $wrong . ($wrong === 1 ? ' time' : ' times');
        $list[] = ['word_id' => (int)$r['word_id'], 'pangasinan' => $r['pangasinan'], 'english' => $r['english'],
                   'reason' => $reason, 'need' => round($need, 1)];
    }
    usort($list, fn($a, $b) => $b['need'] <=> $a['need']);
    $list = array_slice($list, 0, $limit);
    if (count($list) < $limit) {
        $seen = array_column($list, 'word_id');
        // New words come from the topics the student may open (locked levels).
        $open = open_topic_ids($pdo, $studentId, $rules);
        $inOpen = $open === null ? '' : ' AND w.topic_id IN (' . (implode(',', array_map('intval', $open)) ?: '0') . ')';
        $stmt = $pdo->prepare(
            "SELECT w.word_id, w.pangasinan, w.english FROM words w JOIN topics t ON t.topic_id = w.topic_id
              WHERE w.word_id NOT IN (SELECT DISTINCT word_id FROM activity_results WHERE student_id = ? AND activity NOT IN ('learn_words', 'map_done'))$inOpen
              ORDER BY t.sort_order, w.word_id LIMIT " . (int)($limit - count($list)));
        $stmt->execute([$studentId]);
        foreach ($stmt->fetchAll() as $w) {
            if (in_array((int)$w['word_id'], $seen, true)) continue;
            $list[] = ['word_id' => (int)$w['word_id'], 'pangasinan' => $w['pangasinan'], 'english' => $w['english'],
                       'reason' => 'New word', 'need' => 0];
        }
    }
    return $list;
}

/** Longest run of consecutive days with at least one answer. */
function best_streak(PDO $pdo, int $studentId): int {
    $stmt = $pdo->prepare('SELECT DISTINCT DATE(created_at) AS d FROM activity_results WHERE student_id = ? ORDER BY d');
    $stmt->execute([$studentId]);
    $best = 0; $run = 0; $prev = null;
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $d) {
        $t = strtotime($d);
        $run = ($prev !== null && $t - $prev === 86400) ? $run + 1 : 1;
        $best = max($best, $run);
        $prev = $t;
    }
    return $best;
}

/** Badges (rewards) the student has earned, with progress toward the others. */
function student_badges(PDO $pdo, int $studentId, array $summary, array $topics, array $levels, array $pronWords, array $quests): array {
    $level = [];
    foreach ($levels as $l) $level[$l['difficulty']] = $l;
    $learned = (int)$summary['words_mastered'];
    $total = max(1, (int)$summary['total_words']);
    $topicsWithWord = count(array_filter($topics, fn($t) => (int)$t['learned'] > 0));
    $stmt = $pdo->prepare("SELECT COUNT(*) FROM activity_results WHERE student_id = ? AND activity = 'review' AND is_correct = 1");
    $stmt->execute([$studentId]);
    $reviewRight = (int)$stmt->fetchColumn();
    $goodSpeaker = count(array_filter($pronWords, fn($w) => (int)$w['best'] >= 80));
    $sayIt = (int)$summary['say_it_correct'];
    $speaker = max($goodSpeaker, $sayIt);
    $streak = best_streak($pdo, $studentId);
    $easyBest = (int)($level['easy']['best_correct'] ?? 0);
    $hardBest = (int)($level['hard']['best_correct'] ?? 0);
    $levelsPassed = count(array_filter($levels, fn($l) => !empty($l['passed'])));
    $b = fn($key, $emoji, $title, $desc, $value, $goal) =>
        ['key' => $key, 'emoji' => $emoji, 'title' => $title, 'description' => $desc,
         'progress' => min($value, $goal), 'goal' => $goal, 'earned' => $value >= $goal];
    return array_merge([
        $b('first_word', '🌱', 'First word', 'Learn your first word', $learned, 1),
        $b('ten_words', '📚', 'Word collector', 'Learn 10 words', $learned, 10),
        $b('explorer', '🗺️', 'Explorer', 'Learn a word in every topic', $topicsWithWord, count($topics)),
        $b('streak3', '🔥', 'On fire', 'Play 3 days in a row', $streak, 3),
        $b('easy_star', '⭐', 'Easy quiz star', 'Get 5 of 5 in the Easy quiz', $easyBest, 5),
        $b('hard_quiz', '💪', 'Brave reader', 'Get 7 of 10 in the Hard quiz', $hardBest, 7),
        $b('speaker', '🎤', 'Good speaker', 'Say 5 words right', $speaker, 5),
        $b('reviewer', '🔁', 'Never give up', 'Get 10 right in Smart Review', $reviewRight, 10),
        $b('level_master', '🎓', 'Level master', 'Pass the Easy, Medium and Hard quizzes', $levelsPassed, 3),
        $b('master', '🏆', 'Word master', 'Learn all ' . $total . ' words', $learned, $total),
    ], quest_badges($quests));
}


/** Separate access grant: it never changes scores, achievements or answered words. */
function ensure_learner_unlock_table(PDO $pdo): void {
    $pdo->exec('CREATE TABLE IF NOT EXISTS igiya_learner_unlocks (student_id INT UNSIGNED PRIMARY KEY, unlock_all TINYINT(1) NOT NULL DEFAULT 0, updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
}
