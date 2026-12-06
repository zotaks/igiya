<?php
// GET /igiya/api/export.php?ticket=…   Teacher report as a CSV file (opens in Excel).
// The ticket comes from admin.php (action export_ticket), works once and expires
// after 2 minutes, so the report can be opened in a browser without putting the
// teacher's login in the link.
//   class report   : one row per student (progress, quiz scores, pronunciation, badges)
//   student report : one row per saved answer of that student
//   words          : every word with syllables, stress and "say it like" (for the language reviewer;
//                    the same columns can be imported again with tools/import_words.php)
require_once __DIR__ . '/progress_lib.php';
require_method('GET');

$pdo = db();
ensure_admin_schema($pdo);
$ticket = (string)($_GET['ticket'] ?? '');
if (!preg_match('/^[a-f0-9]{48}$/', $ticket)) fail('This download link is not valid.', 403);
$stmt = $pdo->prepare('SELECT admin_label, kind, student_id FROM export_tickets WHERE ticket_hash = ? AND expires_at > NOW()');
$stmt->execute([hash('sha256', $ticket)]);
$t = $stmt->fetch();
if (!$t) fail('This download link has expired. Make a new one in the Teacher Dashboard.', 403);
$consume = $pdo->prepare('DELETE FROM export_tickets WHERE ticket_hash = ? AND expires_at > NOW()');
$consume->execute([hash('sha256', $ticket)]);
if ($consume->rowCount() !== 1) fail('This download link has expired or was already used.', 403);

if (in_array($t['kind'], ['progress_daily', 'progress_weekly', 'progress_monthly'], true)) {
    $report = progress_leaderboard($pdo, substr($t['kind'], strlen('progress_')));
    admin_log($pdo, (string)$t['admin_label'], 'export_report', $t['kind']);
    require __DIR__ . '/progress_report_template.php';
    exit;
}

/** Stops Excel from running a cell as a formula (CSV injection). */
function cell($v): string {
    $v = (string)($v ?? '');
    return preg_match('/^[=+\-@\t\r]/', $v) ? "'" . $v : $v;
}

if (preg_match('/^progress_(daily|weekly|monthly)_csv$/', $t['kind'], $matches)) {
    $report = progress_leaderboard($pdo, $matches[1]);
    admin_log($pdo, (string)$t['admin_label'], 'export_report', $t['kind']);
    $filename = 'iGiya_' . $report['period'] . '_progress_' . $report['start'] . '.csv';
    header('Content-Type: text/csv; charset=utf-8');
    header('Content-Disposition: attachment; filename="' . $filename . '"');
    header('Cache-Control: no-store');
    $out = fopen('php://output', 'w');
    fwrite($out, "\xEF\xBB\xBF");
    fputcsv($out, ['Universidad de Dagupan - School of Basic Education (ISUdD)'], ',', '"', '');
    fputcsv($out, ['iGiya ' . ucfirst($report['period']) . ' Learner Progress Report'], ',', '"', '');
    fputcsv($out, ['Period start', $report['start'], 'Period end', $report['end']], ',', '"', '');
    fputcsv($out, ['Prepared by', cell($t['admin_label'])], ',', '"', '');
    fputcsv($out, ['Rank', 'Learner', 'XP', 'Answers', 'Correct', 'Words viewed', 'Days active'], ',', '"', '');
    foreach ($report['rows'] as $row) {
        fputcsv($out, [$row['rank'], cell($row['name']), $row['xp'], $row['answers'],
            $row['correct'], $row['words_viewed'], $row['days_active']], ',', '"', '');
    }
    fclose($out);
    exit;
}

$date = date('Y-m-d');
$rows = [];
if ($t['kind'] === 'class') {
    $filename = "iGiya_class_report_$date.csv";
    $rows[] = ['Student', 'Words learned', 'Total words', 'Stars', 'Days played', 'Listen & Find right', 'Say It! right',
               'Build the Word right', 'Smart Review right', 'Quiz Easy best', 'Quiz Medium best', 'Quiz Hard best',
               'Pronunciation average (0-100)', 'Badges earned', 'Quiz levels passed', 'Topics finished',
               'Daily quest sets', 'Weekly quest sets', 'Joined', 'Last seen'];
    $ids = $pdo->query('SELECT student_id FROM students ORDER BY full_name')->fetchAll(PDO::FETCH_COLUMN);
    foreach ($ids as $id) {
        $r = student_report($pdo, (int)$id);
        if ($r === null) continue;
        $s = $r['summary'];
        $act = [];
        foreach ($r['activities'] as $a) $act[$a['activity']] = (int)$a['correct'];
        $lvl = [];
        foreach ($r['quiz_levels'] as $l) {
            // best run, counting unanswered questions (time ran out) as wrong: "4/5 (80%)"
            $lvl[$l['difficulty']] = $l['tries'] ? $l['best_correct'] . '/' . max((int)$l['questions'], (int)$l['best_total']) . ' (' . $l['best_percent'] . '%)' : '-';
        }
        $rows[] = [cell($s['full_name']), $s['words_mastered'], $s['total_words'], $s['stars'], $s['days_played'],
                   $act['listen_find'] ?? 0, $act['say_it'] ?? 0, $act['build_word'] ?? 0, $act['review'] ?? 0,
                   $lvl['easy'], $lvl['medium'], $lvl['hard'], $s['pronunciation_avg'] ?? '-', $s['badges_earned'],
                   $s['levels_passed'] . '/3', $s['topics_finished'] . '/' . count($r['topics']),
                   $r['quests']['daily_sets'], $r['quests']['weekly_sets'],
                   $s['created_at'], $s['last_seen'] ?? '-'];
    }
} elseif ($t['kind'] === 'words') {
    $filename = "iGiya_words_$date.csv";
    $rows[] = ['pangasinan', 'english', 'category', 'syllables', 'stress', 'say_as', 'picture', 'lesson', 'source', 'word_id'];
    $all = $pdo->query('SELECT w.word_id, w.pangasinan, w.english, COALESCE(t.category, t.name) AS category, w.syllables, w.stress,
                               w.say_as, w.picture, t.name AS lesson, w.source
                          FROM words w JOIN topics t ON t.topic_id = w.topic_id ORDER BY t.sort_order, w.word_id')->fetchAll();
    foreach ($all as $w) {
        $rows[] = [cell($w['pangasinan']), cell($w['english']), cell($w['category']), cell($w['syllables']), $w['stress'] ?? '',
                   cell($w['say_as']), $w['picture'] ?? '', cell($w['lesson']), cell($w['source']), $w['word_id']];
    }
} else {
    $sid = (int)$t['student_id'];
    $name = $pdo->prepare('SELECT full_name FROM students WHERE student_id = ?');
    $name->execute([$sid]);
    $full = $name->fetchColumn();
    if ($full === false) fail('Student not found.', 404);
    $filename = 'iGiya_' . preg_replace('/[^A-Za-z0-9]+/', '_', (string)$full) . "_$date.csv";
    $r = student_report($pdo, $sid);
    $s = $r['summary'];
    $rows[] = ['Student', cell($full)];
    $rows[] = ['Words learned', $s['words_mastered'] . ' of ' . $s['total_words']];
    $rows[] = ['Stars', $s['stars']];
    $rows[] = ['Days played', $s['days_played']];
    $rows[] = ['Pronunciation average', $s['pronunciation_avg'] ?? '-'];
    $rows[] = ['Quiz levels passed', implode(', ', array_map(fn($l) => LEVEL_NAMES[$l['difficulty']] . ' (' . $l['best_percent'] . '%)',
                                       array_filter($r['quiz_levels'], fn($l) => $l['passed']))) ?: '-'];
    $rows[] = ['Topics finished', $s['topics_finished'] . ' of ' . count($r['topics'])];
    $rows[] = ['Quest sets finished', $r['quests']['daily_sets'] . ' daily, ' . $r['quests']['weekly_sets'] . ' weekly'];
    $rows[] = ['Badges', implode(', ', array_map(fn($b) => $b['title'], array_filter($r['badges'], fn($b) => $b['earned']))) ?: '-'];
    $rows[] = ['Needs practice', implode(', ', array_map(fn($w) => $w['pangasinan'], array_filter($r['review'], fn($w) => $w['reason'] !== 'New word'))) ?: '-'];
    $rows[] = [];
    $rows[] = ['When', 'Activity', 'Level', 'Word', 'English', 'Answer given', 'Result'];
    $names = ['learn_words' => 'Learn Words', 'listen_find' => 'Listen & Find', 'say_it' => 'Say It!',
              'build_word' => 'Build the Word', 'quiz' => 'Quiz', 'review' => 'Smart Review',
              'memory_match' => 'Memory Match', 'animal_sounds' => 'Animal Sounds', 'yes_no' => 'Yes or No'];
    $stmt = $pdo->prepare('SELECT r.created_at, r.activity, r.difficulty, w.pangasinan, w.english, r.answer_given, r.is_correct
                             FROM activity_results r JOIN words w ON w.word_id = r.word_id
                            WHERE r.student_id = ? ORDER BY r.created_at DESC, r.result_id DESC');
    $stmt->execute([$sid]);
    foreach ($stmt->fetchAll() as $a) {
        $rows[] = [$a['created_at'], $names[$a['activity']] ?? $a['activity'], $a['difficulty'] ?? '', $a['pangasinan'], $a['english'],
                   cell($a['answer_given']), $a['activity'] === 'learn_words' ? 'viewed' : ((int)$a['is_correct'] ? 'right' : 'wrong')];
    }
}
admin_log($pdo, (string)$t['admin_label'], 'export_report', $filename);

header_remove('Content-Type');
header('Content-Type: text/csv; charset=utf-8');
header('Content-Disposition: attachment; filename="' . $filename . '"');
$out = fopen('php://output', 'w');
fwrite($out, "\xEF\xBB\xBF"); // so Excel shows ñ and ë correctly
foreach ($rows as $row) fputcsv($out, $row);
fclose($out);
exit;
