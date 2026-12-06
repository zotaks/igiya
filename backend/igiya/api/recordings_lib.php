<?php
// Native-speaker recordings: saving them (Voice check, Syllable voice, the online Recording Studio), the links a
// teacher gives a native speaker who records from far away (record/), and moving recordings between two copies
// of iGiya (an online copy and the school's XAMPP) as a ZIP file.
// Included by admin.php and recorder.php; never opened directly.
require_once __DIR__ . '/levels_lib.php';
require_once __DIR__ . '/syllables_lib.php';

/** Folder of the native-speaker recordings of words (also read by words.php and the AI service). */
function recordings_dir(): string {
    return dirname(__DIR__) . '/audio/words';
}

/** A WAV file (RIFF … WAVE) of a sensible size, or fails. */
function check_wav(string $wav, int $maxBytes): void {
    if (strlen($wav) < 1000 || strncmp($wav, 'RIFF', 4) !== 0 || substr($wav, 8, 4) !== 'WAVE') {
        fail('The recording is not a WAV file.', 422);
    }
    if (strlen($wav) > $maxBytes) fail('The recording is too long.', 413);
}

/** Saves the recording of a whole word or phrase (it plays before every AI voice). Returns the new audio_file. */
function save_word_recording(PDO $pdo, string $by, int $wordId, string $wav, int $ms): string {
    $stmt = $pdo->prepare('SELECT pangasinan, audio_file FROM words WHERE word_id = ?');
    $stmt->execute([$wordId]);
    $w = $stmt->fetch();
    if (!$w) fail('Word not found.', 404);
    check_wav($wav, 4 * 1024 * 1024);
    $ms = max(0, min(10000, $ms));
    $dir = recordings_dir();
    if (!is_dir($dir) && !@mkdir($dir, 0775, true)) fail('Cannot create igiya/audio/words on the server. Check the folder permissions.', 500);
    $name = audio_slug((string)$w['pangasinan']) . '_' . date('YmdHis') . '_' . bin2hex(random_bytes(6)) . '.wav';
    $path = $dir . '/' . $name;
    if (@file_put_contents($path, $wav, LOCK_EX) !== strlen($wav)) {
        @unlink($path);
        fail('Cannot save the recording on the server.', 500);
    }
    try {
        $pdo->prepare('UPDATE words SET audio_file = ?, recording_ms = ? WHERE word_id = ?')->execute(['words/' . $name, $ms ?: null, $wordId]);
    } catch (Throwable $error) {
        @unlink($path);
        throw $error;
    }
    // The AI voice of other words may change too when it is set to sound like the recorded speaker.
    if (class_rules($pdo)['teacher_voice']) clear_saved_voices($pdo, $by);
    else save_settings($pdo, ['voice_version' => class_rules($pdo)['voice_version'] + 1], $by);
    admin_log($pdo, $by, 'save_recording', (string)$w['pangasinan'] . " ($ms ms)");
    return 'words/' . $name;
}

/** Saves the recording of one syllable of the syllable voice ("ma", "so" …). */
function save_syllable_recording(PDO $pdo, string $by, string $syllable, string $wav): string {
    $key = syllable_key($syllable);
    $known = array_column(syllable_bank($pdo)['syllables'], 'syllable');
    if ($key === '' || !in_array($key, $known, true)) fail('That syllable is not in the word list.', 422);
    check_wav($wav, 2 * 1024 * 1024);
    $dir = syllables_dir();
    if (!is_dir($dir) && !@mkdir($dir, 0775, true)) fail('Cannot create igiya/audio/syllables on the server. Check the folder permissions.', 500);
    if (@file_put_contents($dir . '/' . syllable_file($key), $wav, LOCK_EX) === false) fail('Cannot save the recording on the server.', 500);
    clear_syllable_voices($pdo, $by);
    admin_log($pdo, $by, 'save_syllable', $key);
    return $key;
}

// ---------------------------------------------------------------- links for a native speaker far away

function ensure_recorder_schema(PDO $pdo): void {
    static $done = false;
    if ($done) return;
    $done = true;
    $pdo->exec('CREATE TABLE IF NOT EXISTS recorder_links (
        link_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        token_hash CHAR(64) NOT NULL UNIQUE,
        label VARCHAR(60) NOT NULL,
        created_by VARCHAR(60) NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        expires_at DATETIME NOT NULL,
        revoked TINYINT(1) NOT NULL DEFAULT 0,
        saved INT UNSIGNED NOT NULL DEFAULT 0,
        last_used DATETIME NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
}

/** A new link for a native speaker: [link_id, the secret key for the link (shown once)]. */
function create_recorder_link(PDO $pdo, string $by, string $label, int $days): array {
    ensure_recorder_schema($pdo);
    $label = trim(preg_replace('/\s+/u', ' ', $label));
    if ($label === '' || mb_strlen($label) > 40) fail('Give the link a name, like the speaker’s name (40 letters at most).');
    $days = max(1, min(60, $days));
    $key = bin2hex(random_bytes(16));
    $pdo->prepare('INSERT INTO recorder_links (token_hash, label, created_by, expires_at) VALUES (?, ?, ?, DATE_ADD(NOW(), INTERVAL ? DAY))')
        ->execute([hash('sha256', $key), $label, $by, $days]);
    $id = (int)$pdo->lastInsertId();                 // before the log line (it has its own id)
    admin_log($pdo, $by, 'create_recorder_link', "$label ($days days)");
    return [$id, $key];
}

/** The link of this key (still valid), or fails. */
function recorder_link_or_fail(PDO $pdo, string $key): array {
    ensure_recorder_schema($pdo);
    if (!preg_match('/^[a-f0-9]{32}$/', $key)) fail('This recording link is not valid. Ask the teacher for a new one.', 403);
    $stmt = $pdo->prepare('SELECT * FROM recorder_links WHERE token_hash = ?');
    $stmt->execute([hash('sha256', $key)]);
    $link = $stmt->fetch();
    if (!$link) fail('This recording link is not valid. Ask the teacher to send it again.', 403);
    if ($link['revoked']) fail('This recording link was turned off. Ask the teacher for a new one.', 403);
    if (strtotime((string)$link['expires_at']) < time()) fail('This recording link has expired. Ask the teacher for a new one.', 403);
    return $link;
}

function recorder_links(PDO $pdo): array {
    ensure_recorder_schema($pdo);
    $rows = $pdo->query('SELECT link_id, label, created_by, created_at, expires_at, revoked, saved, last_used,
                                (expires_at > NOW() AND revoked = 0) AS active
                           FROM recorder_links ORDER BY link_id DESC LIMIT 50')->fetchAll();
    return array_map(fn($r) => ['link_id' => (int)$r['link_id'], 'label' => $r['label'], 'created_by' => $r['created_by'],
        'created_at' => $r['created_at'], 'expires_at' => $r['expires_at'], 'saved' => (int)$r['saved'],
        'last_used' => $r['last_used'], 'active' => (bool)$r['active']], $rows);
}

/**
 * What still needs a native speaker's voice, most useful first: the whole words and phrases (Everyday Phrases
 * first, then the lessons in Word Map order), and the syllables of the syllable voice (the most used first).
 */
function recording_worklist(PDO $pdo): array {
    $words = $pdo->query('SELECT w.word_id, w.pangasinan, w.english, w.syllables, w.stress, w.picture, w.audio_file,
                                 t.name AS lesson, COALESCE(t.category, t.name) AS category
                            FROM words w JOIN topics t ON t.topic_id = w.topic_id
                           ORDER BY (COALESCE(t.category, t.name) = \'Phrases\') DESC, t.sort_order, t.topic_id, w.word_id')->fetchAll();
    $list = [];
    $seen = [];
    foreach ($words as $w) {
        $k = mb_strtolower((string)$w['pangasinan']);
        if (isset($seen[$k])) continue;                       // "lima" (hand) and "lima" (five) are said the same
        $seen[$k] = true;
        $list[] = ['word_id' => (int)$w['word_id'], 'pangasinan' => $w['pangasinan'], 'english' => $w['english'],
                   'syllables' => $w['syllables'], 'stress' => $w['stress'] === null ? null : (int)$w['stress'],
                   'picture' => $w['picture'], 'lesson' => $w['lesson'], 'category' => $w['category'],
                   'recorded' => !empty($w['audio_file']), 'audio_file' => $w['audio_file'] ?: null];
    }
    $bank = syllable_bank($pdo);
    $syl = array_map(fn($s) => ['syllable' => $s['syllable'], 'examples' => $s['examples'], 'words' => $s['words'],
                                'recorded' => $s['recorded'], 'file' => $s['file']], $bank['syllables']);
    // Word bank words (not in the lessons yet) still waiting for a native voice, after the lesson words.
    if (function_exists('ensure_word_bank')) {
        ensure_word_bank($pdo);
        foreach ($pdo->query("SELECT bank_id, pangasinan, english, syllables, stress, category, status, audio_file FROM word_bank
                               WHERE status IN ('waiting', 'recorded') ORDER BY category, pangasinan")->fetchAll() as $b) {
            $list[] = ['word_id' => null, 'bank_id' => (int)$b['bank_id'], 'pangasinan' => $b['pangasinan'], 'english' => $b['english'],
                       'syllables' => $b['syllables'], 'stress' => $b['stress'] === null ? null : (int)$b['stress'],
                       'picture' => null, 'lesson' => 'Word bank (not in lessons yet)', 'category' => $b['category'],
                       'recorded' => $b['status'] === 'recorded', 'audio_file' => $b['audio_file'] ?: null];
        }
    }
    return [
        'words' => $list,
        'syllables' => $syl,
        'words_recorded' => count(array_filter($list, fn($w) => $w['recorded'])),
        'syllables_recorded' => $bank['recorded'],
    ];
}

// ---------------------------------------------------------------- moving recordings between two copies of iGiya
// The Recording Studio's teacher page (record/teacher.html) builds and reads the ZIP in the browser, one small
// request per recording, so no server upload limit (or free host's limit) gets in the way.

/** Every recording on this copy, for "Download all recordings (ZIP)". Paths are under igiya/audio/. */
function recordings_manifest(PDO $pdo): array {
    $base = dirname(__DIR__) . '/audio/';
    $rows = $pdo->query('SELECT w.word_id, w.pangasinan, w.english, w.audio_file, w.recording_ms, t.name AS lesson
                           FROM words w JOIN topics t ON t.topic_id = w.topic_id WHERE w.audio_file IS NOT NULL
                          ORDER BY w.word_id')->fetchAll();
    $words = [];
    foreach ($rows as $r) {
        $file = (string)$r['audio_file'];
        if (!preg_match('#^words/[A-Za-z0-9_.-]+\.wav$#', $file) || !is_file($base . $file)) continue;
        $words[] = ['pangasinan' => $r['pangasinan'], 'english' => $r['english'], 'lesson' => $r['lesson'],
                    'word_id' => (int)$r['word_id'], 'file' => $file, 'ms' => (int)($r['recording_ms'] ?? 0)];
    }
    $syllables = [];
    foreach (syllable_bank($pdo)['syllables'] as $s) {
        if ($s['recorded']) $syllables[] = ['syllable' => $s['syllable'], 'file' => 'syllables/' . syllable_file($s['syllable'])];
    }
    return ['made' => date('c'), 'words' => $words, 'syllables' => $syllables];
}

/**
 * Adds one word recording from another copy of iGiya: the word is found by its spelling (and meaning, when two
 * words share a spelling), so it works even when the two copies number their words differently.
 * Returns how many words got it (0: the word is not in this word list).
 */
function import_word_recording(PDO $pdo, string $by, string $pangasinan, ?string $english, string $wav, int $ms): int {
    $find = $pdo->prepare('SELECT word_id, english FROM words WHERE pangasinan = ?');
    $find->execute([$pangasinan]);
    $matches = $find->fetchAll();
    if (!$matches) return 0;
    $same = array_values(array_filter($matches, fn($r) => $r['english'] === $english));
    $n = 0;
    foreach ($same ?: $matches as $r) {
        save_word_recording($pdo, $by, (int)$r['word_id'], $wav, $ms);
        $n++;
    }
    return $n;
}
