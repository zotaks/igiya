<?php
// Admin Dashboard API (teachers / admins only).
// Every request must send the header  X-Admin-Token: <token from teacher_login.php>.
//
// GET  admin.php?action=overview               stats + every student (online now, progress)
// GET  admin.php?action=student&student_id=1   one student's full report + last 100 answers
// GET  admin.php?action=words                  word list (with topics) for the word manager
// GET  admin.php?action=admins                 teacher names (secret keys are never sent back)
// POST admin.php  {"action":"rename_student", "student_id":1, "name":"New Name"}
// POST admin.php  {"action":"reset_progress", "student_id":1}       deletes the student's answers
// POST admin.php  {"action":"delete_student", "student_id":1}       deletes the student and answers
// POST admin.php  {"action":"release_device", "student_id":1}       unlinks the name from its tablet (progress kept)
// POST admin.php  {"action":"add_word", "topic_id":1, "pangasinan":"aso", "syllables":"a-so",
//                  "english":"dog", "picture":"🐕", "color_hex":null}
// POST admin.php  {"action":"update_word", "word_id":1, ...same fields...}
// POST admin.php  {"action":"delete_word", "word_id":1}
// POST admin.php  {"action":"add_admin", "label":"Teacher Ana", "passkey":"her secret key"}
// POST admin.php  {"action":"change_passkey", "passkey":"new key"}   (your own key; not the config.php teacher)
// POST admin.php  {"action":"remove_admin", "admin_id":2}
// POST admin.php  {"action":"logout"}
// GET  admin.php?action=log                    activity log: what each admin did (last 150)
// POST admin.php  {"action":"sign_out_others"} closes every other open dashboard
// GET  admin.php?action=settings               class rules: locked levels on/off, quiz pass rate
// POST admin.php  {"action":"save_settings", "lock_levels":true, "pass_rate":70}
// GET  admin.php?action=voice_settings         Voice check: pass scores, voice speed, test results, words
// POST admin.php  {"action":"save_voice_settings", "ai_pass_score":70, "device_match":70, "voice_speed":1.0, "slow_speed":0.75,
//                  "voice_noise":0.55, "voice_rhythm":0.65}
// POST admin.php  {"action":"save_voice_test", "engine":"ai"|"device", "word_id":1, "heard":"bato", "score":85,
//                  "said_right":true, "speaker":"child"|"adult"}
// POST admin.php  {"action":"clear_voice_tests", "engine":"ai"|"device"|"all"}
// POST admin.php  {"action":"remake_voice", "word_id":1}   (or no word_id: remake every saved voice)
// POST admin.php  {"action":"import_words", "rows":[{"pangasinan":"aso","english":"dog","category":"Animals",
//                  "syllables":"a-so","stress":2,"say_as":"","picture":"🐶"}, …]}   up to 6000 words at a time
// POST admin.php  {"action":"save_pronunciation", "word_id":1, "say_as":"bato", "stress":2}   ("say it like" + stress)
// GET  admin.php?action=recorder_links         Recording Studio links for a native speaker far away (+ progress)
// POST admin.php  {"action":"create_recorder_link", "label":"Lola Rosa", "days":14}  → key (shown once), path record/?k=…
// POST admin.php  {"action":"revoke_recorder_link", "link_id":3}
// GET  admin.php?action=recordings_manifest    every recording (for "Download all recordings")
// POST admin.php  {"action":"import_recording", "pangasinan":"aso", "english":"dog", "wav_base64":"…", "ms":800}
// GET  admin.php?action=word_bank              word bank (not in the lessons yet) + live counts
// POST admin.php  {"action":"import_bank_words", "rows":[{"pangasinan":"…","english":"…","category":"Animals"}, …]}
// POST admin.php  {"action":"save_bank_recording", "bank_id":3, "wav_base64":"…", "ms":800}
// POST admin.php  {"action":"delete_bank_recording", "bank_id":3}
// POST admin.php  {"action":"adopt_bank_words", "bank_ids":[3,4] | "all_recorded":true, "allow_unrecorded":false}
// POST admin.php  {"action":"remove_bank_words", "bank_ids":[3]}     pull from the list (can be put back)
// POST admin.php  {"action":"restore_bank_words", "bank_ids":[3]}
// POST admin.php  {"action":"set_bank_category", "bank_id":3, "category":"Animals"}
// POST admin.php  {"action":"export_ticket", "kind":"class"|"student"|"words", "student_id":1}
//                  → one-time link for export.php (CSV report for Excel), valid 2 minutes
require_once __DIR__ . '/progress_lib.php';
require_once __DIR__ . '/words_lib.php';
require_once __DIR__ . '/syllables_lib.php';
require_once __DIR__ . '/recordings_lib.php';
require_once __DIR__ . '/word_bank_lib.php';

$pdo = db();
$me = require_admin($pdo);
ensure_device_columns($pdo);
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$in = $method === 'POST' ? input() : $_GET;
$action = (string)($in['action'] ?? ($method === 'GET' ? 'overview' : ''));

// Anything that changes data must be a POST (a link or an image can never trigger it).
$readOnly = ['overview', 'student', 'words', 'admins', 'log', 'settings', 'voice_settings', 'syllables', 'recorder_links',
             'recordings_manifest', 'progress_leaderboard', 'word_bank'];
ensure_admin_schema($pdo);
if (!in_array($action, $readOnly, true) && $method !== 'POST') fail('Use POST for this action.', 405);

function one_row(PDO $pdo, string $sql, array $args = []) {
    $stmt = $pdo->prepare($sql);
    $stmt->execute($args);
    return $stmt->fetch() ?: null;
}

function one(PDO $pdo, string $sql, array $args = []) {
    $stmt = $pdo->prepare($sql);
    $stmt->execute($args);
    return $stmt->fetchColumn();
}

function student_or_fail(PDO $pdo, $id): array {
    $id = int_param($id, 'student_id');
    $stmt = $pdo->prepare('SELECT student_id, full_name FROM students WHERE student_id = ?');
    $stmt->execute([$id]);
    $row = $stmt->fetch();
    if (!$row) fail('Student not found.', 404);
    $row['student_id'] = (int)$row['student_id'];
    return $row;
}

/** Checks a name: letters and spaces only. Returns the cleaned text. */
function letters_only(string $text, string $what): string {
    $text = clean_name($text);
    if ($text === '') fail("Please type the $what.");
    if (preg_match('/[^\p{L} ]/u', $text)) fail("The $what can only have letters and spaces.", 422);
    return $text;
}

/** Validates the word fields sent by the word manager. */
function word_fields(PDO $pdo, array $in): array {
    $topicId = int_param($in['topic_id'] ?? null, 'topic_id');
    if (!one($pdo, 'SELECT COUNT(*) FROM topics WHERE topic_id = ?', [$topicId])) fail('Topic not found.', 404);
    $word = mb_strtolower(clean_name((string)($in['pangasinan'] ?? '')));
    // "ma-a-big ya a-gew": the spaces between the words of a phrase stay.
    $syll = mb_strtolower(trim(preg_replace('/\s+/u', ' ', (string)($in['syllables'] ?? ''))));
    $english = clean_name((string)($in['english'] ?? ''));
    if ($word === '' || $english === '') fail('Type the Pangasinan word and its English meaning.');
    if (mb_strlen($word) > 60 || mb_strlen($english) > 60) fail('Words can be 60 letters at most.');
    if (preg_match('/[^\p{L} \'’-]/u', $word)) fail('The Pangasinan word can only have letters.', 422);
    if ($syll === '') $syll = syllabify_word($word);   // a-so, am-pu-ti, sam-plo …
    if (str_replace([' ', '-'], '', $syll) !== str_replace([' ', '-'], '', $word)) {
        fail('The syllables must spell the word, with "-" between them (for example a-so for aso).');
    }
    $picture = mb_substr(trim((string)($in['picture'] ?? '')), 0, 16);
    $color = trim((string)($in['color_hex'] ?? ''));
    if ($color !== '' && !preg_match('/^#[0-9a-fA-F]{6}$/', $color)) fail('Color must look like #1E88E5.');
    return [$topicId, $word, $syll, $english, $picture === '' ? null : $picture, $color === '' ? null : strtoupper($color)];
}

/**
 * The word's example sentence (Pangasinan + English), when the request has one: both empty removes it.
 * A teacher or a Pangasinan speaker writes it; iGiya never makes sentences up.
 */
function save_example(PDO $pdo, int $wordId, array $in): void {
    if (!array_key_exists('example_pag', $in) && !array_key_exists('example_en', $in)) return;
    $pag = trim(preg_replace('/\s+/u', ' ', (string)($in['example_pag'] ?? '')));
    $en = trim(preg_replace('/\s+/u', ' ', (string)($in['example_en'] ?? '')));
    if (mb_strlen($pag) > 200 || mb_strlen($en) > 200) fail('The example sentence can be 200 letters at most.');
    if (($pag === '') !== ($en === '')) fail('Write the example sentence in Pangasinan and in English (or leave both empty).');
    $pdo->prepare('UPDATE words SET example_pag = ?, example_en = ? WHERE word_id = ?')
        ->execute([$pag === '' ? null : $pag, $en === '' ? null : $en, $wordId]);
}

/**
 * Native-speaker recordings made in Voice check: how many, how many seconds in all, and the
 * speaker's own pace in syllables per second (so Giya's voice can be set to the same pace).
 */
function recording_summary(array $words): array {
    $n = 0; $ms = 0; $syl = 0;
    foreach ($words as $w) {
        if (empty($w['recording_ms'])) continue;
        $n++;
        $ms += (int)$w['recording_ms'];
        $syl += count(preg_split('/[-\s]+/', trim((string)$w['syllables']), -1, PREG_SPLIT_NO_EMPTY));
    }
    return ['count' => $n, 'seconds' => round($ms / 1000, 1),
            'syllables_per_second' => $ms > 0 ? round($syl / ($ms / 1000), 2) : null];
}


switch ($action) {

// ---------------------------------------------------------------- overview
case 'overview':
    $online = ONLINE_SECONDS;
    $stats = $pdo->query(
        "SELECT
           (SELECT COUNT(*) FROM students) AS total_students,
           (SELECT COUNT(*) FROM students WHERE last_seen >= NOW() - INTERVAL $online SECOND) AS online_now,
           (SELECT COUNT(*) FROM students WHERE last_seen >= CURDATE()) AS active_today,
           (SELECT COUNT(*) FROM activity_results WHERE created_at >= CURDATE() AND activity NOT IN ('learn_words', 'map_done')) AS answers_today,
           (SELECT COALESCE(SUM(is_correct), 0) FROM activity_results WHERE created_at >= CURDATE() AND activity NOT IN ('learn_words', 'map_done')) AS correct_today,
           (SELECT COUNT(DISTINCT session_code) FROM activity_results WHERE created_at >= CURDATE() AND activity = 'quiz') AS quizzes_today,
           (SELECT COUNT(*) FROM words) AS total_words,
           (SELECT COUNT(*) FROM quest_completions WHERE period = 'daily' AND period_start = CURDATE()) AS daily_quests_done")->fetch();
    $stats = array_map('intval', $stats);
    $stats['online_seconds'] = ONLINE_SECONDS;

    $stars = stars_by_student($pdo);
    ensure_game_schema($pdo);
    $rows = $pdo->query(
        "SELECT p.*, s.created_at, s.last_login, s.experience, TIMESTAMPDIFF(SECOND, s.last_seen, NOW()) AS seconds_since_seen,
                (s.device_id IS NOT NULL) AS tablet_linked,
                (SELECT COUNT(*) FROM activity_results r WHERE r.student_id = p.student_id
                    AND r.created_at >= CURDATE() AND r.activity NOT IN ('learn_words', 'map_done')) AS answers_today
           FROM student_progress p JOIN students s ON s.student_id = p.student_id
          ORDER BY (s.last_seen IS NULL), s.last_seen DESC, p.full_name")->fetchAll();
    $avatars = [];
    foreach ($pdo->query('SELECT student_id, avatar FROM students WHERE avatar IS NOT NULL')->fetchAll() as $a) {
        $avatars[(int)$a['student_id']] = avatar_decode($a['avatar']);
    }
    $students = [];
    foreach ($rows as $r) {
        $linked = (bool)$r['tablet_linked'];
        unset($r['tablet_linked']);
        $r = progress_row($r);
        $r['tablet_linked'] = $linked;
        $r['stars'] = $stars[$r['student_id']] ?? 0;
        $r['avatar'] = $avatars[$r['student_id']] ?? null;
        $r['total_words'] = $stats['total_words'];
        $students[] = $r;
    }

    $feed = int_rows($pdo->query(
        "SELECT r.result_id, s.student_id, s.full_name, r.activity, r.difficulty, w.pangasinan, r.is_correct, r.created_at
           FROM activity_results r
           JOIN students s ON s.student_id = r.student_id
           JOIN words w ON w.word_id = r.word_id
          WHERE r.activity NOT IN ('learn_words', 'map_done')
          ORDER BY r.created_at DESC, r.result_id DESC LIMIT 20")->fetchAll(), ['result_id', 'student_id', 'is_correct']);

    respond(['ok' => true, 'admin' => ['label' => $me], 'server_time' => one($pdo, 'SELECT NOW()'),
             'stats' => $stats, 'library' => library_counts($pdo), 'students' => $students, 'recent' => $feed, 'rules' => class_rules($pdo)]);

// ---------------------------------------------------------------- one student
case 'student':
    $s = student_or_fail($pdo, $in['student_id'] ?? null);
    $report = student_report($pdo, $s['student_id'], true);
    if ($report === null) fail('Student not found.', 404);
    $stmt = $pdo->prepare(
        'SELECT r.result_id, r.activity, w.pangasinan, w.english, r.is_correct, r.difficulty, r.answer_given, r.session_code, r.created_at
           FROM activity_results r JOIN words w ON w.word_id = r.word_id
          WHERE r.student_id = ? ORDER BY r.created_at DESC, r.result_id DESC LIMIT 100');
    $stmt->execute([$s['student_id']]);
    respond(['ok' => true] + $report + ['answers' => int_rows($stmt->fetchAll(), ['result_id', 'is_correct'])]);

case 'rename_student':
    $s = student_or_fail($pdo, $in['student_id'] ?? null);
    $name = letters_only((string)($in['name'] ?? ''), 'new name');
    if (mb_strlen($name) < 2 || mb_strlen($name) > 40) fail('Names need 2 to 40 letters.');
    if (find_teacher($pdo, $name) !== null) fail('That is a teacher name, so a student can’t use it.');
    if (one($pdo, 'SELECT COUNT(*) FROM students WHERE full_name = ? AND student_id <> ?', [$name, $s['student_id']])) {
        fail('Another student already has that name.', 409);
    }
    $pdo->prepare('UPDATE students SET full_name = ? WHERE student_id = ?')->execute([$name, $s['student_id']]);
    admin_log($pdo, $me, 'rename_student', $s['full_name'] . ' → ' . $name);
    respond(['ok' => true, 'student' => ['student_id' => $s['student_id'], 'full_name' => $name]]);

case 'set_learner_unlock':
    $s = student_or_fail($pdo, $in['student_id'] ?? null);
    ensure_learner_unlock_table($pdo);
    $grant = filter_var($in['unlock_all'] ?? false, FILTER_VALIDATE_BOOLEAN);
    $pdo->prepare('INSERT INTO igiya_learner_unlocks (student_id, unlock_all) VALUES (?, ?) ON DUPLICATE KEY UPDATE unlock_all = VALUES(unlock_all), updated_at = NOW()')
        ->execute([$s['student_id'], $grant ? 1 : 0]);
    admin_log($pdo, $me, 'set_learner_unlock', $s['full_name'] . ($grant ? ' unlocked all' : ' restored normal locks'));
    respond(['ok' => true, 'student_id' => $s['student_id'], 'unlock_all' => $grant]);

case 'reset_progress':
    $s = student_or_fail($pdo, $in['student_id'] ?? null);
    $stmt = $pdo->prepare('DELETE FROM activity_results WHERE student_id = ?');
    $stmt->execute([$s['student_id']]);
    $n = $stmt->rowCount();
    $pdo->prepare('DELETE FROM pronunciation_scores WHERE student_id = ?')->execute([$s['student_id']]);
    $pdo->prepare('DELETE FROM quest_completions WHERE student_id = ?')->execute([$s['student_id']]);
    admin_log($pdo, $me, 'reset_progress', $s['full_name'] . " ($n answers deleted)");
    respond(['ok' => true, 'deleted_answers' => $n]);

case 'delete_student':
    $s = student_or_fail($pdo, $in['student_id'] ?? null);
    $pdo->prepare('DELETE FROM students WHERE student_id = ?')->execute([$s['student_id']]);
    admin_log($pdo, $me, 'delete_student', $s['full_name']);
    respond(['ok' => true, 'deleted' => $s]);

case 'release_device':
    $s = student_or_fail($pdo, $in['student_id'] ?? null);
    $pdo->prepare('UPDATE students SET device_id = NULL, token_hash = NULL, device_linked_at = NULL WHERE student_id = ?')
        ->execute([$s['student_id']]);
    admin_log($pdo, $me, 'unlink_tablet', $s['full_name']);
    respond(['ok' => true, 'student' => $s]);

// ---------------------------------------------------------------- words
case 'words':
    ensure_vocabulary($pdo);
    $topics = int_rows($pdo->query('SELECT topic_id, name, COALESCE(category, name) AS category, COALESCE(lesson, 1) AS lesson, sort_order
                                      FROM topics ORDER BY sort_order, topic_id')->fetchAll(), ['topic_id', 'lesson', 'sort_order']);
    $words = int_rows($pdo->query(
        'SELECT w.word_id, w.topic_id, t.name AS topic, COALESCE(t.category, t.name) AS category, w.pangasinan, w.syllables,
                w.stress, w.say_as, w.english, w.picture, w.color_hex, w.image_file, w.audio_file, w.source,
                w.example_pag, w.example_en,
                (SELECT COUNT(*) FROM activity_results r WHERE r.word_id = w.word_id) AS times_answered
           FROM words w JOIN topics t ON t.topic_id = w.topic_id
          ORDER BY t.sort_order, w.word_id')->fetchAll(), ['word_id', 'topic_id', 'times_answered', 'stress']);
    respond(['ok' => true, 'topics' => $topics, 'words' => $words]);

case 'add_word':
    [$topicId, $word, $syll, $english, $picture, $color] = word_fields($pdo, $in);
    if (one($pdo, 'SELECT COUNT(*) FROM words WHERE topic_id = ? AND pangasinan = ?', [$topicId, $word])) fail('That word is already in this topic.', 409);
    $pdo->prepare('INSERT INTO words (topic_id, pangasinan, syllables, english, picture, color_hex, source) VALUES (?, ?, ?, ?, ?, ?, ?)')
        ->execute([$topicId, $word, $syll, $english, $picture, $color, 'Added by ' . $me]);
    $newId = (int)$pdo->lastInsertId();
    save_example($pdo, $newId, $in);
    admin_log($pdo, $me, 'add_word', "$word ($english)");
    respond(['ok' => true, 'word_id' => $newId]);

case 'update_word':
    $wordId = int_param($in['word_id'] ?? null, 'word_id');
    if (!one($pdo, 'SELECT COUNT(*) FROM words WHERE word_id = ?', [$wordId])) fail('Word not found.', 404);
    [$topicId, $word, $syll, $english, $picture, $color] = word_fields($pdo, $in);
    if (one($pdo, 'SELECT COUNT(*) FROM words WHERE topic_id = ? AND pangasinan = ? AND word_id <> ?', [$topicId, $word, $wordId])) {
        fail('That word is already in this topic.', 409);
    }
    $before = (string)one($pdo, 'SELECT pangasinan FROM words WHERE word_id = ?', [$wordId]);
    $pdo->prepare('UPDATE words SET topic_id = ?, pangasinan = ?, syllables = ?, english = ?, picture = ?, color_hex = ? WHERE word_id = ?')
        ->execute([$topicId, $word, $syll, $english, $picture, $color, $wordId]);
    // A new spelling is another word: the native speaker's recording of the old one must not play for it.
    $recordingRemoved = false;
    if (recording_sound(audio_slug($before)) !== recording_sound(audio_slug($word))) {
        $clear = $pdo->prepare('UPDATE words SET audio_file = NULL, recording_ms = NULL WHERE word_id = ? AND audio_file IS NOT NULL');
        $clear->execute([$wordId]);
        $recordingRemoved = $clear->rowCount() > 0;
    }
    save_example($pdo, $wordId, $in);
    admin_log($pdo, $me, 'edit_word', "$word ($english)" . ($recordingRemoved ? ' (old recording removed)' : ''));
    respond(['ok' => true, 'word_id' => $wordId, 'recording_removed' => $recordingRemoved]);

case 'save_word_image':
    $wordId = int_param($in['word_id'] ?? null, 'word_id');
    if (!one($pdo, 'SELECT COUNT(*) FROM words WHERE word_id = ?', [$wordId])) fail('Word not found.', 404);
    $encoded = $in['image_base64'] ?? null;
    if (!is_string($encoded) || strlen($encoded) > 2796204) fail('Choose a JPG or PNG image up to 2 MB.', 422);
    $bytes = base64_decode($encoded, true);
    $image = $bytes === false ? false : @getimagesizefromstring($bytes);
    $extension = $image ? ([IMAGETYPE_JPEG => 'jpg', IMAGETYPE_PNG => 'png'][$image[2]] ?? null) : null;
    if (!$extension || strlen($bytes) > 2097152 || $image[0] > 4096 || $image[1] > 4096) {
        fail('Choose a JPG or PNG up to 2 MB and 4096 pixels on each side.', 422);
    }
    $folder = dirname(__DIR__) . '/images';
    if (!is_dir($folder)) fail('Copy the images folder to the iGiya host first.', 500);
    $name = 'word-' . $wordId . '-' . bin2hex(random_bytes(12)) . '.' . $extension;
    $file = $folder . '/' . $name;
    if (@file_put_contents($file, $bytes, LOCK_EX) !== strlen($bytes)) {
        if (is_file($file)) unlink($file);
        fail('The server could not save the picture.', 500);
    }
    try {
        $update = $pdo->prepare('UPDATE words SET image_file = ? WHERE word_id = ?');
        $update->execute(['server:' . $name, $wordId]);
    } catch (Throwable $error) {
        unlink($file);
        throw $error;
    }
    if ($update->rowCount() !== 1) {
        unlink($file);
        fail('Word not found.', 404);
    }
    admin_log($pdo, $me, 'save_word_image', (string)$wordId);
    respond(['ok' => true, 'image_file' => 'server:' . $name]);

case 'delete_word':
    $wordId = int_param($in['word_id'] ?? null, 'word_id');
    $wordName = one($pdo, 'SELECT pangasinan FROM words WHERE word_id = ?', [$wordId]);
    $stmt = $pdo->prepare('DELETE FROM words WHERE word_id = ?');
    $stmt->execute([$wordId]);
    if (!$stmt->rowCount()) fail('Word not found.', 404);
    admin_log($pdo, $me, 'delete_word', (string)$wordName);
    respond(['ok' => true]);

// ---------------------------------------------------------------- admins
case 'admins':
    $list = [];
    if (ADMIN_NAME !== '') $list[] = ['admin_id' => null, 'label' => clean_name(ADMIN_NAME), 'created_at' => null, 'built_in' => true];
    foreach ($pdo->query('SELECT admin_id, label, created_at FROM admins ORDER BY created_at') as $r) {
        $list[] = ['admin_id' => (int)$r['admin_id'], 'label' => $r['label'], 'created_at' => $r['created_at'], 'built_in' => false];
    }
    respond(['ok' => true, 'me' => $me, 'passkey_min_length' => PASSKEY_MIN_LENGTH, 'admins' => $list]);

case 'add_admin':
    $label = letters_only((string)($in['label'] ?? ''), 'teacher name');
    if (mb_strlen($label) < 2 || mb_strlen($label) > 40) fail('The teacher name needs 2 to 40 letters (it is typed on the Start page).');
    $passkey = is_scalar($in['passkey'] ?? null) ? (string)$in['passkey'] : '';
    if (mb_strlen($passkey) < PASSKEY_MIN_LENGTH || mb_strlen($passkey) > 64) fail('The secret key needs ' . PASSKEY_MIN_LENGTH . ' to 64 characters.');
    if (find_teacher($pdo, $label) !== null) fail('There is already a teacher with that name.', 409);
    if (one($pdo, 'SELECT COUNT(*) FROM students WHERE full_name = ?', [$label])) fail('A student already uses that name. Pick another teacher name.', 409);
    $pdo->prepare('INSERT INTO admins (label, passkey_hash) VALUES (?, ?)')->execute([$label, password_hash($passkey, PASSWORD_DEFAULT)]);
    $newId = (int)$pdo->lastInsertId();
    admin_log($pdo, $me, 'add_admin', $label);
    respond(['ok' => true, 'admin_id' => $newId]);

case 'change_passkey':
    $passkey = is_scalar($in['passkey'] ?? null) ? (string)$in['passkey'] : '';
    if (mb_strlen($passkey) < PASSKEY_MIN_LENGTH || mb_strlen($passkey) > 64) fail('The secret key needs ' . PASSKEY_MIN_LENGTH . ' to 64 characters.');
    $stmt = $pdo->prepare('UPDATE admins SET passkey_hash = ? WHERE label = ?');
    $stmt->execute([password_hash($passkey, PASSWORD_DEFAULT), $me]);
    if (!$stmt->rowCount()) fail('This teacher’s secret key is set in config.php on the server (ADMIN_PASSKEY).');
    admin_log($pdo, $me, 'change_passkey', null);
    respond(['ok' => true]);

case 'remove_admin':
    $id = int_param($in['admin_id'] ?? null, 'admin_id');
    $label = one($pdo, 'SELECT label FROM admins WHERE admin_id = ?', [$id]);
    if ($label === false) fail('Teacher not found. (The main teacher can only be changed in config.php.)', 404);
    if ($label === $me) fail('You can’t remove yourself. Ask another admin.');
    $pdo->prepare('DELETE FROM admins WHERE admin_id = ?')->execute([$id]);
    $pdo->prepare('DELETE FROM admin_sessions WHERE admin_label = ?')->execute([$label]);
    admin_log($pdo, $me, 'remove_admin', (string)$label);
    respond(['ok' => true]);

case 'logout':
    $pdo->prepare('DELETE FROM admin_sessions WHERE token_hash = ?')->execute([hash('sha256', $_SERVER['HTTP_X_ADMIN_TOKEN'] ?? '')]);
    admin_log($pdo, $me, 'close_dashboard', null);
    respond(['ok' => true]);

// ---------------------------------------------------------------- security
case 'log':
    $rows = $pdo->query('SELECT log_id, admin_label, action, details, ip, created_at FROM admin_log ORDER BY log_id DESC LIMIT 150')->fetchAll();
    $open = (int)$pdo->query('SELECT COUNT(*) FROM admin_sessions WHERE expires_at > NOW()')->fetchColumn();
    $locked = (int)$pdo->query("SELECT COUNT(DISTINCT ip) FROM login_attempts WHERE kind = 'admin_fail'
                                  AND created_at > DATE_SUB(NOW(), INTERVAL " . (int)LOCK_MINUTES . " MINUTE)")->fetchColumn();
    respond(['ok' => true, 'log' => int_rows($rows, ['log_id']), 'open_dashboards' => $open,
             'devices_with_wrong_keys' => $locked, 'idle_minutes' => ADMIN_IDLE_MINUTES]);

case 'progress_leaderboard':
    respond(['ok' => true] + progress_leaderboard($pdo, (string)($in['period'] ?? 'weekly')));

case 'export_ticket':
    $kind = (string)($in['kind'] ?? 'class');
    if (!in_array($kind, ['class', 'student', 'words', 'progress_daily', 'progress_weekly', 'progress_monthly'], true)) fail('Unknown report type.');
    $sid = null;
    if ($kind === 'student') $sid = student_or_fail($pdo, $in['student_id'] ?? null)['student_id'];
    $pdo->exec('DELETE FROM export_tickets WHERE expires_at < NOW()');
    $ticket = bin2hex(random_bytes(24));
    $pdo->prepare('INSERT INTO export_tickets (ticket_hash, admin_label, kind, student_id, expires_at)
                   VALUES (?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL 2 MINUTE))')
        ->execute([hash('sha256', $ticket), $me, $kind, $sid]);
    respond(['ok' => true, 'ticket' => $ticket, 'path' => 'export.php?ticket=' . $ticket]);

// ---------------------------------------------------------------- levels & quests
case 'settings':
    respond(['ok' => true, 'rules' => class_rules($pdo), 'quiz_questions' => QUIZ_QUESTIONS,
             'quests' => ['daily' => quest_pool('daily'), 'weekly' => quest_pool('weekly')]]);

case 'save_settings':
    $lock = filter_var($in['lock_levels'] ?? null, FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
    if ($lock === null) fail('lock_levels must be true or false.');
    $rate = $in['pass_rate'] ?? null;
    if (!is_numeric($rate) || (int)$rate != $rate || (int)$rate < 50 || (int)$rate > 100) fail('The pass rate must be a whole number from 50 to 100.');
    save_class_rules($pdo, $lock, (int)$rate, $me);
    admin_log($pdo, $me, 'save_settings', 'Locked levels ' . ($lock ? 'on' : 'off') . ', pass rate ' . (int)$rate . '%');
    respond(['ok' => true, 'rules' => class_rules($pdo)]);

// ---------------------------------------------------------------- voice check (calibration)
case 'voice_settings':
    $rules = class_rules($pdo);
    $recent = int_rows($pdo->query(
        'SELECT v.test_id, v.engine, v.word_id, w.pangasinan, v.heard, v.score, v.said_right, v.speaker, v.tester, v.created_at
           FROM voice_tests v JOIN words w ON w.word_id = v.word_id ORDER BY v.test_id DESC LIMIT 30')->fetchAll(),
        ['test_id', 'word_id', 'score', 'said_right']);
    $words = int_rows($pdo->query(
        'SELECT w.word_id, w.pangasinan, w.english, w.syllables, w.stress, w.say_as, w.audio_file, w.recording_ms
           FROM words w JOIN topics t ON t.topic_id = w.topic_id
          ORDER BY t.sort_order, w.word_id')->fetchAll(), ['word_id', 'stress', 'recording_ms']);
    respond(['ok' => true,
             'voice' => ['ai_pass_score' => $rules['ai_pass_score'], 'device_match' => $rules['device_match'],
                         'voice_speed' => $rules['voice_speed'], 'slow_speed' => $rules['slow_speed'],
                         'voice_noise' => $rules['voice_noise'], 'voice_rhythm' => $rules['voice_rhythm'],
                         'syllable_rate' => $rules['syllable_rate'], 'teacher_voice' => $rules['teacher_voice'],
                         'woman_voice' => $rules['woman_voice'], 'syllable_voice' => $rules['syllable_voice'],
                         'voice_version' => $rules['voice_version'],
                         'updated_by' => $rules['voice_updated_by'], 'updated_at' => $rules['voice_updated_at']],
             'recordings' => recording_summary($words),
             'limits' => VOICE_LIMITS,
             'stats' => ['ai' => voice_test_stats($pdo, 'ai', $rules['ai_pass_score']),
                         'device' => voice_test_stats($pdo, 'device', $rules['device_match'])],
             'recent' => $recent, 'words' => $words]);

case 'save_voice_settings':
    $old = class_rules($pdo);
    $new = [];
    foreach (VOICE_LIMITS as $k => [$min, $max]) {
        if (!array_key_exists($k, $in)) continue;
        $v = $in[$k];
        if (!is_numeric($v) || (float)$v < $min || (float)$v > $max) fail("$k must be a number from $min to $max.");
        $new[$k] = is_int($min) ? (int)round((float)$v) : round((float)$v, 2);
    }
    if (!$new) fail('Nothing to save.');
    save_settings($pdo, $new, $me);
    $remade = 0;
    $speedChanged = false;   // speed, expression or rhythm changed: the saved voices are made again
    foreach (['voice_speed', 'slow_speed', 'voice_noise', 'voice_rhythm', 'syllable_rate', 'teacher_voice', 'woman_voice', 'syllable_voice'] as $k) {
        if (isset($new[$k]) && abs($new[$k] - $old[$k]) > 0.001) $speedChanged = true;
    }
    if ($speedChanged) $remade = clear_saved_voices($pdo, $me);   // the voices are made again at the new speed
    $parts = [];
    foreach ($new as $k => $v) $parts[] = "$k $v";
    admin_log($pdo, $me, 'save_voice_settings', implode(', ', $parts) . ($speedChanged ? " ($remade saved voices remade)" : ''));
    respond(['ok' => true, 'rules' => class_rules($pdo), 'voices_cleared' => $remade]);

case 'save_voice_test':
    $engine = (string)($in['engine'] ?? '');
    if (!in_array($engine, ['ai', 'device'], true)) fail('engine must be ai or device.');
    $w = one($pdo, 'SELECT word_id FROM words WHERE word_id = ?', [int_param($in['word_id'] ?? null, 'word_id')]);
    if (!$w) fail('Word not found.', 404);
    $score = $in['score'] ?? null;
    if (!is_numeric($score) || (int)$score < 0 || (int)$score > 100) fail('score must be 0 to 100.');
    $saidRight = filter_var($in['said_right'] ?? null, FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
    if ($saidRight === null) fail('said_right must be true or false.');
    $speaker = in_array($in['speaker'] ?? null, ['child', 'adult'], true) ? $in['speaker'] : null;
    $pdo->prepare('INSERT INTO voice_tests (engine, word_id, heard, score, said_right, speaker, tester) VALUES (?, ?, ?, ?, ?, ?, ?)')
        ->execute([$engine, (int)$w, mb_substr(trim((string)($in['heard'] ?? '')), 0, 100), (int)$score, $saidRight ? 1 : 0, $speaker, $me]);
    $testId = (int)$pdo->lastInsertId();
    $rules = class_rules($pdo);
    respond(['ok' => true, 'test_id' => $testId,
             'stats' => voice_test_stats($pdo, $engine, $engine === 'ai' ? $rules['ai_pass_score'] : $rules['device_match'])]);

case 'clear_voice_tests':
    $engine = (string)($in['engine'] ?? 'all');
    if (!in_array($engine, ['ai', 'device', 'all'], true)) fail('engine must be ai, device or all.');
    $stmt = $engine === 'all' ? $pdo->prepare('DELETE FROM voice_tests') : $pdo->prepare('DELETE FROM voice_tests WHERE engine = ?');
    $stmt->execute($engine === 'all' ? [] : [$engine]);
    admin_log($pdo, $me, 'clear_voice_tests', $engine . ' (' . $stmt->rowCount() . ' tests)');
    respond(['ok' => true, 'deleted' => $stmt->rowCount()]);

case 'remake_voice':
    if (isset($in['word_id']) && $in['word_id'] !== null && $in['word_id'] !== '') {
        $w = one_row($pdo, 'SELECT pangasinan, say_as FROM words WHERE word_id = ?', [int_param($in['word_id'], 'word_id')]);
        if (!$w) fail('Word not found.', 404);
        $slug = voice_slug((string)$w['pangasinan'], $w['say_as']);
        if ($slug === '') fail('Word not found.', 404);
        save_settings($pdo, ['voice_seed_' . $slug => random_int(1, 999999)], $me); // a new take of the voice
        $n = clear_saved_voices($pdo, $me, $slug);
        admin_log($pdo, $me, 'remake_voice', (string)$w['pangasinan']);
    } else {
        $n = clear_saved_voices($pdo, $me);
        admin_log($pdo, $me, 'remake_voice', "all ($n files)");
    }
    respond(['ok' => true, 'deleted_files' => $n, 'voice_version' => class_rules($pdo)['voice_version']]);

// Many words at once (Words → Import: rows pasted from Excel/Google Sheets or a CSV).
case 'import_words':
    $rows = $in['rows'] ?? null;
    if (!is_array($rows) || !$rows) fail('No words to import.');
    if (count($rows) > 6000) fail('Import at most 6000 words at a time.');
    $rows = array_values(array_filter($rows, 'is_array'));
    @set_time_limit(900);   // 5,000 words can take a few minutes on a slow school computer (XAMPP's limit is 120 s)
    @ignore_user_abort(true);
    $pdo->beginTransaction();
    try {
        $result = import_words($pdo, $rows, 'Imported by ' . $me);
        $pdo->commit();
    } catch (Throwable $e) {
        $pdo->rollBack();
        throw $e;
    }
    admin_log($pdo, $me, 'import_words', $result['added'] . ' added, ' . $result['skipped'] . ' already there');
    $result['errors'] = array_slice($result['errors'], 0, 50);
    respond(['ok' => true] + $result);

// "Say it like": how Giya's AI voice should read a word whose spelling misleads it, and its stress.
case 'save_pronunciation':
    $wordId = int_param($in['word_id'] ?? null, 'word_id');
    $w = one_row($pdo, 'SELECT pangasinan, syllables, say_as FROM words WHERE word_id = ?', [$wordId]);
    if (!$w) fail('Word not found.', 404);
    $sayAs = mb_strtolower(clean_name((string)($in['say_as'] ?? '')));
    if ($sayAs !== '' && (preg_match('/[^\p{L} \'’-]/u', $sayAs) || mb_strlen($sayAs) > 120)) {
        fail('"Say it like" can only have letters, spaces and "-" (120 at most).', 422);
    }
    if ($sayAs === mb_strtolower((string)$w['pangasinan'])) $sayAs = '';
    $stress = $in['stress'] ?? null;
    if ($stress === '' || $stress === null) $stress = null;
    elseif (!ctype_digit((string)$stress) || (int)$stress < 1 || (int)$stress > count(preg_split('/[-\s]+/u', trim((string)$w['syllables']), -1, PREG_SPLIT_NO_EMPTY))) {
        fail('The stressed syllable must be one of the word\'s syllables.', 422);
    } else $stress = (int)$stress;
    clear_saved_voices($pdo, $me, voice_slug((string)$w['pangasinan'], $w['say_as']));   // the old voice
    $pdo->prepare('UPDATE words SET say_as = ?, stress = ? WHERE word_id = ?')->execute([$sayAs === '' ? null : $sayAs, $stress, $wordId]);
    clear_saved_voices($pdo, $me, voice_slug((string)$w['pangasinan'], $sayAs));         // made again with the new text
    admin_log($pdo, $me, 'save_pronunciation', $w['pangasinan'] . ($sayAs !== '' ? " → say it like \"$sayAs\"" : '') . ($stress ? " (stress $stress)" : ''));
    respond(['ok' => true, 'word_id' => $wordId, 'say_as' => $sayAs === '' ? null : $sayAs, 'stress' => $stress,
             'voice_version' => class_rules($pdo)['voice_version']]);

// Native-speaker recording of a word, made in Voice check (the most accurate voice: plays before Giya's AI voice).
// body: {"word_id": 12, "wav_base64": "<WAV file>", "ms": 830}   ms = length of the speech after trimming
case 'save_recording':
    $wordId = int_param($in['word_id'] ?? null, 'word_id');
    $wav = base64_decode((string)($in['wav_base64'] ?? ''), true);
    if ($wav === false) fail('The recording is not a WAV file.', 422);
    $ms = (int)($in['ms'] ?? 0);
    $file = save_word_recording($pdo, $me, $wordId, $wav, $ms);
    respond(['ok' => true, 'word_id' => $wordId, 'audio_file' => $file, 'recording_ms' => max(0, min(10000, $ms)),
             'voice_version' => class_rules($pdo)['voice_version']]);

case 'delete_recording':
    $wordId = int_param($in['word_id'] ?? null, 'word_id');
    $w = one_row($pdo, 'SELECT pangasinan, audio_file FROM words WHERE word_id = ?', [$wordId]);
    if (!$w) fail('Word not found.', 404);
    $old = (string)($w['audio_file'] ?? '');
    if (preg_match('#^words/[a-z_]+_\d{14}(?:_[a-f0-9]{12})?\.wav$#', $old)) @unlink(dirname(__DIR__) . '/audio/' . $old);
    $pdo->prepare("UPDATE words SET audio_file = '', recording_ms = NULL WHERE word_id = ?")->execute([$wordId]);
    save_settings($pdo, ['voice_version' => class_rules($pdo)['voice_version'] + 1], $me);
    admin_log($pdo, $me, 'delete_recording', (string)$w['pangasinan']);
    respond(['ok' => true, 'voice_version' => class_rules($pdo)['voice_version']]);

// ---------------------------------------------------------------- syllable voice
case 'syllables':
    respond(['ok' => true, 'use_syllable_voice' => (bool)class_rules($pdo)['syllable_voice'], 'unclear' => unclear_words($pdo)]
            + syllable_bank($pdo));

case 'save_syllable':
    $wav = base64_decode((string)($in['wav_base64'] ?? ''), true);
    if ($wav === false) fail('The recording is not a WAV file.', 422);
    $key = save_syllable_recording($pdo, $me, (string)($in['syllable'] ?? ''), $wav);
    respond(['ok' => true, 'syllable' => $key, 'voice_version' => class_rules($pdo)['voice_version']]);

case 'delete_syllable':
    $key = syllable_key((string)($in['syllable'] ?? ''));
    if ($key === '') fail('Which syllable?', 422);
    @unlink(syllables_dir() . '/' . syllable_file($key));
    clear_syllable_voices($pdo, $me);
    admin_log($pdo, $me, 'delete_syllable', $key);
    respond(['ok' => true, 'voice_version' => class_rules($pdo)['voice_version']]);

// ---------------------------------------------------------------- Recording Studio (a native speaker far away)
case 'recorder_links':
    $work = recording_worklist($pdo);
    respond(['ok' => true, 'links' => recorder_links($pdo), 'words_recorded' => $work['words_recorded'],
             'words_total' => count($work['words']), 'syllables_recorded' => $work['syllables_recorded'],
             'syllables_total' => count($work['syllables'])]);

case 'create_recorder_link':
    [$id, $key] = create_recorder_link($pdo, $me, (string)($in['label'] ?? ''), (int)($in['days'] ?? 14));
    respond(['ok' => true, 'link_id' => $id, 'key' => $key, 'path' => 'record/?k=' . $key]);

case 'revoke_recorder_link':
    ensure_recorder_schema($pdo);
    $id = int_param($in['link_id'] ?? null, 'link_id');
    $pdo->prepare('UPDATE recorder_links SET revoked = 1 WHERE link_id = ?')->execute([$id]);
    admin_log($pdo, $me, 'revoke_recorder_link', (string)$id);
    respond(['ok' => true]);

case 'recordings_manifest':
    respond(['ok' => true] + recordings_manifest($pdo));

// body: {"pangasinan":"aso", "english":"dog", "wav_base64":"…", "ms":800}   (from "Add recordings from a ZIP")
case 'import_recording':
    $wav = base64_decode((string)($in['wav_base64'] ?? ''), true);
    if ($wav === false) fail('The recording is not a WAV file.', 422);
    $n = import_word_recording($pdo, $me, (string)($in['pangasinan'] ?? ''),
                               isset($in['english']) ? (string)$in['english'] : null, $wav, (int)($in['ms'] ?? 0));
    respond(['ok' => true, 'words' => $n]);

// ---------------------------------------------------------------- word bank (not in the lessons yet)
case 'word_bank':
    $topics = $pdo->query('SELECT DISTINCT COALESCE(category, name) FROM topics ORDER BY 1')->fetchAll(PDO::FETCH_COLUMN);
    respond(['ok' => true, 'counts' => library_counts($pdo), 'words' => bank_list($pdo), 'categories' => array_values($topics)]);

case 'import_bank_words':
    $rows = $in['rows'] ?? null;
    if (!is_array($rows) || !$rows) fail('No words to import.');
    if (count($rows) > 6000) fail('Import at most 6000 words at a time.');
    ensure_word_bank($pdo);
    @set_time_limit(900);
    $result = bank_insert($pdo, $rows, $me);
    admin_log($pdo, $me, 'bank_import', $result['added'] . ' added to the word bank, ' . $result['skipped'] . ' already there');
    $result['errors'] = array_slice($result['errors'], 0, 50);
    respond(['ok' => true, 'counts' => library_counts($pdo)] + $result);

case 'save_bank_recording':
    $bankId = int_param($in['bank_id'] ?? null, 'bank_id');
    $wav = base64_decode((string)($in['wav_base64'] ?? ''), true);
    if ($wav === false) fail('The recording is not a WAV file.', 422);
    $file = save_bank_recording($pdo, $me, $bankId, $wav, (int)($in['ms'] ?? 0));
    respond(['ok' => true, 'bank_id' => $bankId, 'audio_file' => $file, 'counts' => library_counts($pdo)]);

case 'delete_bank_recording':
    delete_bank_recording($pdo, $me, int_param($in['bank_id'] ?? null, 'bank_id'));
    respond(['ok' => true, 'counts' => library_counts($pdo)]);

case 'adopt_bank_words':
    ensure_word_bank($pdo);
    $ids = !empty($in['all_recorded'])
        ? array_map('intval', $pdo->query("SELECT bank_id FROM word_bank WHERE status = 'recorded'")->fetchAll(PDO::FETCH_COLUMN))
        : array_map('intval', (array)($in['bank_ids'] ?? []));
    if (!$ids) fail('Choose the words to add to the lessons.');
    $result = adopt_bank_words($pdo, $me, $ids, !empty($in['allow_unrecorded']));
    respond(['ok' => true, 'counts' => library_counts($pdo)] + $result);

case 'remove_bank_words':
case 'restore_bank_words':
    $n = set_bank_removed($pdo, $me, (array)($in['bank_ids'] ?? []), $action === 'remove_bank_words');
    respond(['ok' => true, 'changed' => $n, 'counts' => library_counts($pdo)]);

case 'set_bank_category':
    set_bank_category($pdo, $me, int_param($in['bank_id'] ?? null, 'bank_id'), (string)($in['category'] ?? ''));
    respond(['ok' => true]);

case 'sign_out_others':
    $stmt = $pdo->prepare('DELETE FROM admin_sessions WHERE token_hash <> ?');
    $stmt->execute([hash('sha256', $_SERVER['HTTP_X_ADMIN_TOKEN'] ?? '')]);
    admin_log($pdo, $me, 'sign_out_others', $stmt->rowCount() . ' other dashboards closed');
    respond(['ok' => true, 'closed' => $stmt->rowCount()]);

default:
    fail('Unknown action.', 400);
}
