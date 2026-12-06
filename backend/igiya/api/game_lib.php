<?php
// Word Map, streaks, XP, coins, the avatar shop and the class leaderboard
// (included by progress_lib.php, guest.php, shop.php, leaderboard.php; never opened directly).
//
// Everything is counted from activity_results, so answers saved offline (the app's outbox) count too:
//   * Word Map: every question of a level is saved as activity "map"; a finished level as "map_done"
//     with answer_given "L<level> S<stars>" (stars 1-3).
//   * XP: 10 for every right answer (word cards are not answers) + 5 for every star of a finished level.
//   * Coins: 5 for every star of a finished level, 10 for every daily quest set, 30 for every weekly one,
//     minus what was spent in the avatar shop (students.shop_items).
//   * Streak: days in a row with at least one answer (like TikTok's streaks), up to today, or up to
//     yesterday while today has no answer yet.
require_once __DIR__ . '/levels_lib.php';

const XP_PER_RIGHT = 10;
const XP_PER_STAR = 5;
const COINS_PER_STAR = 5;
const COINS_PER_DAILY_SET = 10;
const COINS_PER_WEEKLY_SET = 30;
const STREAK_MILESTONES = [3 => 'On fire', 7 => 'Week of fire', 14 => 'Two-week blaze', 30 => 'Monthly flame', 100 => 'Legend flame'];

/**
 * Avatar shop: item key ("part:choice") => price in coins. The same list is in the app
 * (lib/models/avatar.dart, AvatarUnlock.price). Study tools are listed in avatar_screen.dart.
 */
const SHOP_ITEMS = [
    'shirt:red' => 30, 'shirt:black' => 50, 'shirt:gold' => 100,
    'hair_color:green' => 60, 'hair_color:purple' => 60,
    'study:meaning' => 25, 'study:listening' => 35,
    'bg:ocean' => 40, 'bg:peach' => 40, 'bg:forest' => 60, 'bg:galaxy' => 80,
];

/** Columns for guest profiles and the shop (added to older databases). */
function ensure_game_schema(PDO $pdo): void {
    static $done = false;
    if ($done) return;
    $done = true;
    if (!$pdo->query("SHOW COLUMNS FROM students LIKE 'experience'")->fetchAll()) {
        // new = never learned Pangasinan · some = knows some words · fluent = speaks it at home
        $pdo->exec("ALTER TABLE students ADD COLUMN experience VARCHAR(10) NULL, ADD COLUMN shop_items VARCHAR(600) NULL");
    }
}

/** The finished Word Map levels: [level => best stars]. */
function map_levels(PDO $pdo, int $studentId, ?string $from = null): array {
    $sql = "SELECT answer_given FROM activity_results WHERE student_id = ? AND activity = 'map_done'" . ($from ? ' AND created_at >= ?' : '');
    $stmt = $pdo->prepare($sql);
    $stmt->execute($from ? [$studentId, $from] : [$studentId]);
    $best = [];
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $a) {
        if (preg_match('/^L(\d{1,4}) S([1-3])$/', (string)$a, $m)) $best[(int)$m[1]] = max($best[(int)$m[1]] ?? 0, (int)$m[2]);
    }
    ksort($best);
    return $best;
}

/** Stars of every finished level run (not only the best), from $from. */
function map_run_stars(PDO $pdo, int $studentId, ?string $from = null): int {
    $sql = "SELECT answer_given FROM activity_results WHERE student_id = ? AND activity = 'map_done'" . ($from ? ' AND created_at >= ?' : '');
    $stmt = $pdo->prepare($sql);
    $stmt->execute($from ? [$studentId, $from] : [$studentId]);
    $stars = 0;
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $a) {
        if (preg_match('/^L\d{1,4} S([1-3])$/', (string)$a, $m)) $stars += (int)$m[1];
    }
    return $stars;
}

/** Right answers (not word cards, not finished-level rows), from $from. */
function right_answers(PDO $pdo, int $studentId, ?string $from = null): int {
    $sql = "SELECT COUNT(*) FROM activity_results WHERE student_id = ? AND is_correct = 1
              AND activity NOT IN ('learn_words', 'map_done')" . ($from ? ' AND created_at >= ?' : '');
    $stmt = $pdo->prepare($sql);
    $stmt->execute($from ? [$studentId, $from] : [$studentId]);
    return (int)$stmt->fetchColumn();
}

function this_monday(PDO $pdo): string {
    return (string)$pdo->query('SELECT DATE_SUB(CURDATE(), INTERVAL WEEKDAY(CURDATE()) DAY)')->fetchColumn();
}

function xp_of(PDO $pdo, int $studentId, ?string $from = null): int {
    return XP_PER_RIGHT * right_answers($pdo, $studentId, $from) + XP_PER_STAR * map_run_stars($pdo, $studentId, $from);
}

/** Items bought in the avatar shop. */
function owned_items(PDO $pdo, int $studentId): array {
    ensure_game_schema($pdo);
    $stmt = $pdo->prepare('SELECT shop_items FROM students WHERE student_id = ?');
    $stmt->execute([$studentId]);
    $list = json_decode((string)($stmt->fetchColumn() ?: '[]'), true);
    return is_array($list) ? array_values(array_filter($list, fn($k) => is_string($k) && isset(SHOP_ITEMS[$k]))) : [];
}

function coins_of(PDO $pdo, int $studentId): int {
    $stmt = $pdo->prepare('SELECT period, COUNT(*) FROM quest_completions WHERE student_id = ? GROUP BY period');
    $stmt->execute([$studentId]);
    $sets = ['daily' => 0, 'weekly' => 0];
    foreach ($stmt->fetchAll(PDO::FETCH_NUM) as [$p, $n]) $sets[$p] = (int)$n;
    $earned = COINS_PER_STAR * map_run_stars($pdo, $studentId)
            + COINS_PER_DAILY_SET * $sets['daily'] + COINS_PER_WEEKLY_SET * $sets['weekly'];
    $spent = array_sum(array_map(fn($k) => SHOP_ITEMS[$k], owned_items($pdo, $studentId)));
    return max(0, $earned - $spent);
}

/** Day streak: ['current' => days in a row, 'best' => longest ever, 'today' => played today]. */
function day_streak(PDO $pdo, int $studentId): array {
    $stmt = $pdo->prepare('SELECT DISTINCT DATE(created_at) FROM activity_results WHERE student_id = ? ORDER BY 1 DESC LIMIT 1000');
    $stmt->execute([$studentId]);
    $days = $stmt->fetchAll(PDO::FETCH_COLUMN);
    $today = (string)$pdo->query('SELECT CURDATE()')->fetchColumn();
    $yesterday = date('Y-m-d', strtotime($today . ' -1 day'));
    $current = 0;
    if ($days && ($days[0] === $today || $days[0] === $yesterday)) {
        $expect = $days[0];
        foreach ($days as $d) {
            if ($d !== $expect) break;
            $current++;
            $expect = date('Y-m-d', strtotime($d . ' -1 day'));
        }
    }
    $best = 0; $run = 0; $prev = null;
    foreach (array_reverse($days) as $d) {
        $t = strtotime($d);
        $run = ($prev !== null && $t - $prev === 86400) ? $run + 1 : 1;
        $best = max($best, $run);
        $prev = $t;
    }
    return ['current' => $current, 'best' => max($best, $current), 'today' => ($days[0] ?? '') === $today];
}

/** Streak and Word Map badges (added to every student's badge list). */
function game_badges(array $streak, array $levels): array {
    $b = fn($key, $emoji, $title, $desc, $value, $goal) =>
        ['key' => $key, 'emoji' => $emoji, 'title' => $title, 'description' => $desc,
         'progress' => min($value, $goal), 'goal' => $goal, 'earned' => $value >= $goal];
    $out = [];
    foreach (STREAK_MILESTONES as $days => $title) {
        if ($days === 3) continue;                 // "On fire" (3 days) is already in the badge list
        $out[] = $b('streak' . $days, '🔥', $title, "Play $days days in a row", $streak['best'], $days);
    }
    $finished = count($levels);
    $threeStars = count(array_filter($levels, fn($s) => $s === 3));
    $out[] = $b('map10', '🗺️', 'Map explorer', 'Finish 10 levels on the Word Map', $finished, 10);
    $out[] = $b('map_stars', '🌟', 'Star collector', 'Get 3 stars on 10 levels', $threeStars, 10);
    return $out;
}

/** The game part of a progress report. */
function game_summary(PDO $pdo, int $studentId): array {
    ensure_game_schema($pdo);
    $stmt = $pdo->prepare('SELECT experience FROM students WHERE student_id = ?');
    $stmt->execute([$studentId]);
    $levels = map_levels($pdo, $studentId);
    return [
        'experience' => (string)($stmt->fetchColumn() ?: 'new'),
        'xp' => xp_of($pdo, $studentId),
        'xp_week' => xp_of($pdo, $studentId, this_monday($pdo)),
        'coins' => coins_of($pdo, $studentId),
        'owned' => owned_items($pdo, $studentId),
        'streak' => day_streak($pdo, $studentId),
        'map' => (object)$levels,                   // {"1": 3, "2": 2, …}
    ];
}

/** Period totals for learners with recorded activity, using the same XP rules as My Progress. */
function progress_leaderboard(PDO $pdo, string $period): array {
    $ranges = [
        'daily' => ['CURDATE()', 'DATE_ADD(CURDATE(), INTERVAL 1 DAY)'],
        'weekly' => ['DATE_SUB(CURDATE(), INTERVAL WEEKDAY(CURDATE()) DAY)',
                     'DATE_ADD(DATE_SUB(CURDATE(), INTERVAL WEEKDAY(CURDATE()) DAY), INTERVAL 7 DAY)'],
        'monthly' => ["DATE_FORMAT(CURDATE(), '%Y-%m-01')",
                      "DATE_ADD(DATE_FORMAT(CURDATE(), '%Y-%m-01'), INTERVAL 1 MONTH)"],
    ];
    if (!isset($ranges[$period])) fail('Choose daily, weekly or monthly.', 422);
    [$start, $end] = $ranges[$period];
    $dates = $pdo->query("SELECT $start AS period_start, $end AS next_period,
                                  DATE_SUB($end, INTERVAL 1 DAY) AS period_end")->fetch();

    $stmt = $pdo->prepare("SELECT s.student_id, s.full_name, s.avatar,
                    SUM(r.activity NOT IN ('learn_words', 'map_done')) AS answers,
                    SUM(r.is_correct = 1 AND r.activity NOT IN ('learn_words', 'map_done')) AS correct,
                    COUNT(DISTINCT CASE WHEN r.activity = 'learn_words' THEN r.word_id END) AS words_viewed,
                    COUNT(DISTINCT DATE(r.created_at)) AS days_active,
                    SUM(CASE WHEN r.activity = 'map_done' AND r.answer_given REGEXP '^L[0-9]{1,4} S[1-3]$'
                             THEN CAST(RIGHT(r.answer_given, 1) AS UNSIGNED) ELSE 0 END) AS map_stars
               FROM activity_results r JOIN students s ON s.student_id = r.student_id
              WHERE r.created_at >= ? AND r.created_at < ?
              GROUP BY s.student_id, s.full_name, s.avatar");
    $stmt->execute([$dates['period_start'], $dates['next_period']]);
    $rows = [];
    foreach ($stmt as $row) {
        $rows[] = [
            'student_id' => (int)$row['student_id'],
            'name' => $row['full_name'],
            'avatar' => avatar_decode($row['avatar']),
            'answers' => (int)$row['answers'],
            'correct' => (int)$row['correct'],
            'words_viewed' => (int)$row['words_viewed'],
            'days_active' => (int)$row['days_active'],
            'xp' => XP_PER_RIGHT * (int)$row['correct'] + XP_PER_STAR * (int)$row['map_stars'],
        ];
    }
    usort($rows, fn($a, $b) => ($b['xp'] <=> $a['xp']) ?: strcmp($a['name'], $b['name'])
        ?: ($a['student_id'] <=> $b['student_id']));
    foreach ($rows as $i => &$row) $row['rank'] = $i + 1;
    unset($row);

    return ['period' => $period, 'start' => $dates['period_start'], 'end' => $dates['period_end'], 'rows' => $rows];
}

/** The learner board shows weekly ranks and XP for learners who earned points. */
function learner_leaderboard(PDO $pdo, int $studentId, string $period): array {
    $report = progress_leaderboard($pdo, $period);
    $rows = [];
    $me = null;
    foreach ($report['rows'] as $row) {
        if ($row['xp'] <= 0) break;
        $entry = [
            'student_id' => $row['student_id'], 'name' => $row['name'], 'avatar' => $row['avatar'],
            'xp' => $row['xp'], 'rank' => $row['rank'], 'me' => $row['student_id'] === $studentId,
        ];
        $rows[] = $entry;
        if ($entry['me']) $me = $entry;
    }
    return ['week_starts' => $report['start'], 'top' => $rows, 'me' => $me, 'players' => count($rows)];
}
