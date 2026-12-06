<?php
// Word bank: real Pangasinan words that are NOT in the lessons yet (included by admin.php, recorder.php, library.php).
//
// A bank word is never sent to learners (words.php / topics.php only read the `words` table). Each bank word:
//   waiting   no native-speaker recording yet ("needs native voice recording")
//   recorded  a native speaker recorded it (Teacher Dashboard → Word bank, or the Recording Studio link)
//   adopted   a teacher moved it into the lessons: it is a normal word now (in a lesson of its class/category,
//             with its recording), so learners get it in Learn Words, the Word Map and the activities
//   removed   a teacher pulled it from the list (can be put back)
// The first words come from igiya/data/word_bank.json (Benton 1971 via ACD, and ABVD; CC BY 4.0). Teachers can
// add more with Word bank → Import (e.g. a native speaker's list, or entries from Benton's Pangasinan Dictionary).
require_once __DIR__ . '/progress_lib.php';   // int_rows()
require_once __DIR__ . '/words_lib.php';
require_once __DIR__ . '/recordings_lib.php';

const WORD_BANK_FILE = __DIR__ . '/../data/word_bank.json';
const WORD_BANK_STATUSES = ['waiting', 'recorded', 'adopted', 'removed'];

function ensure_word_bank(PDO $pdo): void {
    static $done = false;
    if ($done) return;
    $done = true;
    ensure_admin_schema($pdo);   // app_settings, admin_log
    $pdo->exec("CREATE TABLE IF NOT EXISTS word_bank (
        bank_id      INT AUTO_INCREMENT PRIMARY KEY,
        pangasinan   VARCHAR(60)  NOT NULL,
        syllables    VARCHAR(80)  NOT NULL,
        stress       TINYINT NULL,
        english      VARCHAR(80)  NOT NULL,
        category     VARCHAR(34)  NOT NULL DEFAULT 'Everyday Words',
        source       VARCHAR(120) NULL,
        source_ref   VARCHAR(160) NULL,
        status       VARCHAR(10)  NOT NULL DEFAULT 'waiting',
        audio_file   VARCHAR(160) NULL,
        recording_ms INT NULL,
        word_id      INT NULL,
        updated_by   VARCHAR(60)  NULL,
        created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        UNIQUE KEY uq_bank_word (pangasinan, english),
        KEY ix_bank_status (status)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    // The bundled list: added once per file version; teachers' changes are never overwritten.
    if (!is_file(WORD_BANK_FILE)) return;
    $data = json_decode((string)file_get_contents(WORD_BANK_FILE), true);
    $have = (int)($pdo->query("SELECT value FROM app_settings WHERE name = 'word_bank_version'")->fetchColumn() ?: 0);
    if (!is_array($data) || (int)($data['version'] ?? 0) <= $have) return;
    $rows = array_map(fn($w) => $w + ['source' => 'word_bank.json'], (array)($data['words'] ?? []));
    bank_insert($pdo, $rows, null);
    save_settings($pdo, ['word_bank_version' => (int)$data['version']], 'word bank');
}

/** Adds rows to the bank (skips words already in the lessons or the bank). Returns [added, skipped, errors]. */
function bank_insert(PDO $pdo, array $rows, ?string $by): array {
    $inLessons = $pdo->prepare('SELECT COUNT(*) FROM words WHERE pangasinan = ? AND english = ?');
    $ins = $pdo->prepare('INSERT IGNORE INTO word_bank (pangasinan, syllables, stress, english, category, source, source_ref, updated_by)
                          VALUES (?, ?, ?, ?, ?, ?, ?, ?)');
    $added = $skipped = 0;
    $errors = [];
    foreach (array_values($rows) as $i => $r) {
        if (!is_array($r)) continue;
        $line = $i + 2;
        $word = mb_strtolower(clean_name((string)($r['pangasinan'] ?? '')));
        $english = mb_substr(clean_name((string)($r['english'] ?? '')), 0, 80);
        if ($word === '' || $english === '') { $errors[] = "Line $line: the Pangasinan word and the English meaning are needed."; continue; }
        if (preg_match('/[^\p{L} \'’-]/u', $word) || mb_strlen($word) > 60) { $errors[] = "Line $line: \"$word\" can only have letters (60 at most)."; continue; }
        $inLessons->execute([$word, $english]);
        if ($inLessons->fetchColumn()) { $skipped++; continue; }
        $syll = mb_strtolower(preg_replace('/\s+/u', '', (string)($r['syllables'] ?? '')));
        if ($syll === '' || str_replace('-', '', $syll) !== str_replace([' ', '-'], '', $word)) $syll = syllabify_word($word);
        $stress = (isset($r['stress']) && ctype_digit((string)$r['stress'])) ? (int)$r['stress'] : null;
        $category = mb_substr(clean_name((string)($r['category'] ?? '')), 0, 34) ?: 'Everyday Words';
        $source = mb_substr(clean_name((string)($r['source'] ?? '')) ?: ($by ? 'Imported by ' . $by : 'word bank'), 0, 120);
        $ref = mb_substr(trim((string)($r['source_ref'] ?? '')), 0, 160) ?: null;
        $ins->execute([$word, mb_substr($syll, 0, 80), $stress, $english, $category, $source, $ref, $by]);
        $ins->rowCount() ? $added++ : $skipped++;
    }
    return ['added' => $added, 'skipped' => $skipped, 'errors' => $errors];
}

/** The numbers both dashboards show. Every number is counted from the database, never typed in. */
function library_counts(PDO $pdo): array {
    ensure_vocabulary($pdo);
    ensure_word_bank($pdo);
    $c = $pdo->query("SELECT
        (SELECT COUNT(*) FROM words) AS in_lessons,
        (SELECT COUNT(*) FROM words WHERE audio_file IS NOT NULL AND audio_file <> '') AS with_native_voice,
        (SELECT COUNT(*) FROM word_bank WHERE status = 'waiting') AS bank_waiting,
        (SELECT COUNT(*) FROM word_bank WHERE status = 'recorded') AS bank_recorded,
        (SELECT COUNT(*) FROM word_bank WHERE status = 'adopted') AS bank_adopted,
        (SELECT COUNT(*) FROM word_bank WHERE status = 'removed') AS bank_removed")->fetch();
    return array_map('intval', $c);
}

function bank_list(PDO $pdo): array {
    ensure_word_bank($pdo);
    $rows = $pdo->query('SELECT bank_id, pangasinan, syllables, stress, english, category, source, source_ref, status, audio_file,
                                recording_ms, word_id, updated_by, updated_at
                           FROM word_bank ORDER BY FIELD(status, \'recorded\', \'waiting\', \'adopted\', \'removed\'), category, pangasinan')
                ->fetchAll();
    return int_rows($rows, ['bank_id', 'stress', 'recording_ms', 'word_id']);
}

function bank_row(PDO $pdo, int $bankId): array {
    ensure_word_bank($pdo);
    $s = $pdo->prepare('SELECT * FROM word_bank WHERE bank_id = ?');
    $s->execute([$bankId]);
    $row = $s->fetch();
    if (!$row) fail('That word is not in the word bank.', 404);
    return $row;
}

/** A native speaker's recording of a bank word (same folder and format as the lesson words' recordings). */
function save_bank_recording(PDO $pdo, string $by, int $bankId, string $wav, int $ms): string {
    $w = bank_row($pdo, $bankId);
    if ($w['status'] === 'adopted') fail('This word is already in the lessons: record it in Voice check.', 409);
    check_wav($wav, 4 * 1024 * 1024);
    $ms = max(0, min(10000, $ms));
    $dir = recordings_dir();
    if (!is_dir($dir) && !@mkdir($dir, 0775, true)) fail('Cannot create igiya/audio/words on the server. Check the folder permissions.', 500);
    $name = audio_slug((string)$w['pangasinan']) . '_' . date('YmdHis') . '_' . bin2hex(random_bytes(6)) . '.wav';
    if (@file_put_contents($dir . '/' . $name, $wav, LOCK_EX) !== strlen($wav)) {
        @unlink($dir . '/' . $name);
        fail('Cannot save the recording on the server.', 500);
    }
    $old = (string)($w['audio_file'] ?? '');
    $pdo->prepare("UPDATE word_bank SET audio_file = ?, recording_ms = ?, status = IF(status = 'removed', 'removed', 'recorded'), updated_by = ?
                    WHERE bank_id = ?")->execute(['words/' . $name, $ms ?: null, mb_substr($by, 0, 60), $bankId]);
    if (preg_match('#^words/[a-z_]+_\d{14}_[a-f0-9]{12}\.wav$#', $old)) @unlink(dirname(__DIR__) . '/audio/' . $old);
    admin_log($pdo, $by, 'bank_recording', (string)$w['pangasinan'] . " ($ms ms)");
    return 'words/' . $name;
}

function delete_bank_recording(PDO $pdo, string $by, int $bankId): void {
    $w = bank_row($pdo, $bankId);
    if ($w['status'] === 'adopted') fail('This word is already in the lessons: change its recording in Voice check.', 409);
    $old = (string)($w['audio_file'] ?? '');
    if (preg_match('#^words/[a-z_]+_\d{14}_[a-f0-9]{12}\.wav$#', $old)) @unlink(dirname(__DIR__) . '/audio/' . $old);
    $pdo->prepare("UPDATE word_bank SET audio_file = NULL, recording_ms = NULL,
                          status = IF(status = 'removed', 'removed', 'waiting'), updated_by = ? WHERE bank_id = ?")
        ->execute([mb_substr($by, 0, 60), $bankId]);
    admin_log($pdo, $by, 'bank_delete_recording', (string)$w['pangasinan']);
}

/**
 * Moves bank words into the lessons: each goes into a lesson of its category (a new lesson is made after the
 * last one when that is full, so existing Word Map levels and saved stars stay the same) with its recording.
 * $allowUnrecorded: also words without a native recording (they then use Giya's AI voice until recorded).
 */
function adopt_bank_words(PDO $pdo, string $by, array $bankIds, bool $allowUnrecorded): array {
    ensure_word_bank($pdo);
    $adopted = $skipped = 0;
    $lessons = 0;
    $find = $pdo->prepare('SELECT word_id FROM words WHERE pangasinan = ? AND english = ? ORDER BY word_id DESC LIMIT 1');
    $pdo->beginTransaction();
    try {
        foreach (array_unique(array_map('intval', $bankIds)) as $id) {
            $s = $pdo->prepare('SELECT * FROM word_bank WHERE bank_id = ? FOR UPDATE');
            $s->execute([$id]);
            $w = $s->fetch();
            if (!$w || $w['status'] === 'adopted' || $w['status'] === 'removed') { $skipped++; continue; }
            if ($w['status'] !== 'recorded' && !$allowUnrecorded) { $skipped++; continue; }
            $r = import_words($pdo, [[
                'pangasinan' => $w['pangasinan'], 'english' => mb_substr((string)$w['english'], 0, 60), 'category' => $w['category'],
                'syllables' => $w['syllables'], 'stress' => $w['stress'],
            ]], mb_substr('Word bank (' . ($w['source'] ?: 'teacher') . ') adopted by ' . $by, 0, 120));
            $lessons += $r['lessons'];
            $find->execute([$w['pangasinan'], mb_substr((string)$w['english'], 0, 60)]);
            $wordId = (int)$find->fetchColumn();
            if (!$wordId) { $skipped++; continue; }
            if (!empty($w['audio_file'])) {
                $pdo->prepare('UPDATE words SET audio_file = ?, recording_ms = ? WHERE word_id = ? AND (audio_file IS NULL OR audio_file = \'\')')
                    ->execute([$w['audio_file'], $w['recording_ms'], $wordId]);
            }
            $pdo->prepare("UPDATE word_bank SET status = 'adopted', word_id = ?, updated_by = ? WHERE bank_id = ?")
                ->execute([$wordId, mb_substr($by, 0, 60), $id]);
            $adopted++;
        }
        $pdo->commit();
    } catch (Throwable $e) {
        $pdo->rollBack();
        throw $e;
    }
    if ($adopted) {
        save_settings($pdo, ['voice_version' => class_rules($pdo)['voice_version'] + 1], $by);
        admin_log($pdo, $by, 'bank_adopt', "$adopted word(s) moved into the lessons" . ($lessons ? ", $lessons new lesson(s)" : ''));
    }
    return ['adopted' => $adopted, 'skipped' => $skipped, 'new_lessons' => $lessons];
}

/** Pull from the list (removed) or put back (waiting / recorded, from its recording). Adopted words are not changed. */
function set_bank_removed(PDO $pdo, string $by, array $bankIds, bool $removed): int {
    ensure_word_bank($pdo);
    $ids = array_values(array_unique(array_map('intval', $bankIds)));
    if (!$ids) return 0;
    $in = implode(',', array_fill(0, count($ids), '?'));
    $sql = $removed
        ? "UPDATE word_bank SET status = 'removed', updated_by = ? WHERE status <> 'adopted' AND bank_id IN ($in)"
        : "UPDATE word_bank SET status = IF(audio_file IS NULL OR audio_file = '', 'waiting', 'recorded'), updated_by = ?
            WHERE status = 'removed' AND bank_id IN ($in)";
    $s = $pdo->prepare($sql);
    $s->execute(array_merge([mb_substr($by, 0, 60)], $ids));
    $n = $s->rowCount();
    if ($n) admin_log($pdo, $by, $removed ? 'bank_remove' : 'bank_restore', "$n word(s)");
    return $n;
}

function set_bank_category(PDO $pdo, string $by, int $bankId, string $category): void {
    $w = bank_row($pdo, $bankId);
    $category = mb_substr(clean_name($category), 0, 34);
    if ($category === '') fail('Choose a class (category).', 422);
    $pdo->prepare('UPDATE word_bank SET category = ?, updated_by = ? WHERE bank_id = ?')->execute([$category, mb_substr($by, 0, 60), $bankId]);
    admin_log($pdo, $by, 'bank_category', (string)$w['pangasinan'] . " → $category");
}
