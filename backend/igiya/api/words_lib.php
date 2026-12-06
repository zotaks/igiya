<?php
// Words: the Pangasinan vocabulary, syllables and stress (included by other files).
//
// The full word list is in igiya/data/pangasinan_words.json. A database made from an
// older igiya.sql gets the new lessons and words automatically the first time the app
// asks for topics or words (ensure_vocabulary). Words a teacher added or changed are kept.
require_once __DIR__ . '/levels_lib.php';   // audio_slug(), auth

const VOCAB_FILE = __DIR__ . '/../data/pangasinan_words.json';
const LESSON_SIZE = 10;   // words per lesson when words are imported

/** Adds the newest word list to the database once (words are never deleted or overwritten). */
function ensure_vocabulary(PDO $pdo): void {
    static $done = false;
    if ($done) return;
    $done = true;
    ensure_admin_schema($pdo);
    if (!is_file(VOCAB_FILE)) return;
    $have = (int)($pdo->query("SELECT value FROM app_settings WHERE name = 'vocab_version'")->fetchColumn() ?: 0);
    $data = json_decode((string)file_get_contents(VOCAB_FILE), true);
    if (!is_array($data) || (int)($data['version'] ?? 0) <= $have) {
        ensure_bundled_recordings($pdo);
        return;
    }

    $pdo->beginTransaction();
    try {
        $t = $pdo->prepare('INSERT INTO topics (topic_id, name, category, lesson, sort_order) VALUES (?, ?, ?, ?, ?)
                            ON DUPLICATE KEY UPDATE category = COALESCE(topics.category, VALUES(category)),
                                                    lesson = COALESCE(topics.lesson, VALUES(lesson))');
        $byName = $pdo->prepare('SELECT topic_id FROM topics WHERE name = ?');
        $topicMap = [];   // id in the file -> id in this database
        foreach ($data['topics'] as $row) {
            $byName->execute([$row['name']]);
            $existing = $byName->fetchColumn();
            if ($existing !== false && (int)$existing !== (int)$row['topic_id']) {   // same lesson name, other id
                $topicMap[(int)$row['topic_id']] = (int)$existing;
                continue;
            }
            $t->execute([$row['topic_id'], $row['name'], $row['category'], $row['lesson'], $row['sort_order']]);
            $topicMap[(int)$row['topic_id']] = (int)$row['topic_id'];
        }
        // Corrections first (e.g. "masantos a kabuasan" → "masantos ya kabwasan"), so the corrected word is not
        // added a second time below.
        $fix = $pdo->prepare('UPDATE words SET pangasinan = ?, syllables = ?, stress = NULL, english = ?, picture = ?, source = ?
                              WHERE topic_id = ? AND pangasinan = ?');
        foreach ($data['corrections'] ?? [] as $c) {
            $tid = $topicMap[(int)$c['topic_id']] ?? null;
            if ($tid === null) continue;
            try {
                $fix->execute([$c['pangasinan'], $c['syllables'], $c['english'], $c['picture'], $c['source'], $tid, $c['from']]);
            } catch (PDOException $e) {
                error_log('iGiya word correction skipped: ' . $c['from'] . ' (' . $e->getMessage() . ')');
            }
        }
        // Words taken out of the list (insults, teasing and crude words, violence: not for young learners). Only the
        // exact word and meaning, so a word a teacher added or changed stays. Their results go with them.
        $del = $pdo->prepare('DELETE FROM words WHERE pangasinan = ? AND english = ?');
        foreach ($data['removals'] ?? [] as $r) {
            $del->execute([(string)$r['pangasinan'], (string)$r['english']]);
        }
        // Meanings cut off in the source dictionary, syllables, pictures, and a spelling some databases still have.
        $pic = $pdo->prepare('UPDATE words SET picture = ? WHERE pangasinan = ? AND english = ? AND picture <=> ?');
        foreach ($data['fixes'] ?? [] as $f) {
            if (array_key_exists('picture_from', $f)) {
                // A picture that showed something else ("louse" with a beetle): changed or taken away. A picture a
                // teacher chose stays (only the old picture is replaced).
                $pic->execute([$f['picture'], $f['pangasinan'], $f['english_from'], $f['picture_from']]);
                continue;
            }
            $sets = [];
            $args = [];
            if (isset($f['pangasinan_from'])) { $sets[] = 'pangasinan = ?'; $args[] = $f['pangasinan']; }
            if (isset($f['english'])) { $sets[] = 'english = ?'; $args[] = $f['english']; }
            if (isset($f['syllables'])) { $sets[] = 'syllables = ?, stress = NULL'; $args[] = $f['syllables']; }
            if (!$sets) continue;
            $where = 'pangasinan = ?';
            $args[] = $f['pangasinan_from'] ?? $f['pangasinan'];
            if (isset($f['english_from'])) { $where .= ' AND english = ?'; $args[] = $f['english_from']; }
            if (isset($f['syllables'])) { $where .= ' AND syllables <> ?'; $args[] = $f['syllables']; }
            try {
                $pdo->prepare('UPDATE words SET ' . implode(', ', $sets) . ' WHERE ' . $where)->execute($args);
            } catch (PDOException $e) {
                error_log('iGiya word fix skipped: ' . ($f['pangasinan_from'] ?? $f['pangasinan']) . ' (' . $e->getMessage() . ')');
            }
        }
        $w = $pdo->prepare('INSERT IGNORE INTO words (word_id, topic_id, pangasinan, syllables, stress, english, picture, color_hex, source)
                            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)');
        $stress = $pdo->prepare('UPDATE words SET stress = ? WHERE word_id = ? AND stress IS NULL AND syllables = ?');
        $have = $pdo->prepare('SELECT word_id FROM words WHERE topic_id = ? AND pangasinan = ?');
        $wNew = $pdo->prepare('INSERT IGNORE INTO words (topic_id, pangasinan, syllables, stress, english, picture, color_hex, source)
                               VALUES (?, ?, ?, ?, ?, ?, ?, ?)');
        foreach ($data['words'] as $row) {
            $tid = $topicMap[(int)$row['topic_id']] ?? null;
            if ($tid === null) continue;
            $w->execute([$row['word_id'], $tid, $row['pangasinan'], $row['syllables'], $row['stress'], $row['english'],
                         $row['picture'], $row['color_hex'], $row['source']]);
            if ($w->rowCount() === 0) {
                $have->execute([$tid, $row['pangasinan']]);
                if ($have->fetchColumn() === false) {
                    // Its id is used by a word a teacher added: add it with a new id.
                    $wNew->execute([$tid, $row['pangasinan'], $row['syllables'], $row['stress'], $row['english'],
                                    $row['picture'], $row['color_hex'], $row['source']]);
                } elseif ($row['stress'] !== null) {
                    $stress->execute([$row['stress'], $row['word_id'], $row['syllables']]);
                }
            }
        }
        $pdo->prepare("INSERT INTO app_settings (name, value) VALUES ('vocab_version', ?)
                       ON DUPLICATE KEY UPDATE value = VALUES(value)")->execute([(string)(int)$data['version']]);
        $pdo->commit();
    } catch (Throwable $e) {
        $pdo->rollBack();
        error_log('iGiya vocabulary import: ' . $e->getMessage());
    }
    ensure_bundled_recordings($pdo);
}

/**
 * The name a recording was saved under says which spelling the speaker saw and said: "kanen_20261108085543.wav".
 * Spellings that are said the same are one sound ("buaya" / "buwaya").
 */
function recording_sound(string $slug): string {
    static $same = ['buwaya' => 'buaya', 'masantos_ya_kabuasan' => 'masantos_ya_kabwasan',
                    'masantos_a_kabuasan' => 'masantos_ya_kabwasan'];
    return $same[$slug] ?? $slug;
}

/** "words/kanen_20261108085543.wav" → "kanen" (null for another kind of file name). */
function recording_slug(string $file): ?string {
    return preg_match('#^words/([a-z_]+)_\d{14}(?:_[a-f0-9]{12})?\.wav$#', $file, $m) ? $m[1] : null;
}

/**
 * The native-speaker recordings that come with iGiya (audio/recordings_manifest.json, audio/words/), once per
 * manifest:
 *  1. a word whose spelling was changed after it was recorded ("kanen" recorded, then the word changed to "baaw")
 *     loses that recording: it says another word (record it again in the Recording Studio or Voice check);
 *  2. a word with no recording gets the bundled recording of the same spelling (found by the file name, i.e. the
 *     spelling the speaker saw, so it works whatever the word ids are). A teacher's own recording stays.
 */
function ensure_bundled_recordings(PDO $pdo): void {
    $base = dirname(__DIR__) . '/audio/';
    $file = $base . 'recordings_manifest.json';
    if (!is_file($file)) return;
    $raw = (string)file_get_contents($file);
    $stamp = substr(sha1($raw), 0, 16);
    $have = $pdo->query("SELECT value FROM app_settings WHERE name = 'bundled_recordings'")->fetchColumn();
    if ($have === $stamp) return;
    $m = json_decode($raw, true);
    if (!is_array($m)) return;
    try {
        $words = $pdo->query('SELECT word_id, pangasinan, audio_file FROM words')->fetchAll();
        $clear = $pdo->prepare('UPDATE words SET audio_file = NULL, recording_ms = NULL WHERE word_id = ?');
        $cleared = [];
        foreach ($words as &$w) {
            $slug = recording_slug((string)($w['audio_file'] ?? ''));
            if ($slug !== null && recording_sound($slug) !== recording_sound(audio_slug((string)$w['pangasinan']))) {
                $clear->execute([$w['word_id']]);
                $cleared[] = $w['pangasinan'];
                $w['audio_file'] = null;
            }
        }
        unset($w);
        $bySound = [];
        foreach ($m['words'] ?? [] as $r) {
            $f = (string)($r['file'] ?? '');
            $slug = recording_slug($f);
            if ($slug === null || !is_file($base . $f)) continue;
            $bySound[recording_sound($slug)] = ['file' => $f, 'ms' => (int)($r['ms'] ?? 0) ?: null];
        }
        $set = $pdo->prepare('UPDATE words SET audio_file = ?, recording_ms = ? WHERE word_id = ? AND audio_file IS NULL');
        $added = 0;
        foreach ($words as $w) {
            if (!empty($w['audio_file'])) continue;
            $r = $bySound[recording_sound(audio_slug((string)$w['pangasinan']))] ?? null;
            if ($r === null) continue;
            $set->execute([$r['file'], $r['ms'], $w['word_id']]);
            $added += $set->rowCount();
        }
        $pdo->prepare("INSERT INTO app_settings (name, value) VALUES ('bundled_recordings', ?)
                       ON DUPLICATE KEY UPDATE value = VALUES(value)")->execute([$stamp]);
        if ($cleared) admin_log($pdo, 'iGiya', 'recording_removed', mb_substr('Spelling changed after recording: ' . implode(', ', $cleared), 0, 250));
        if ($added) admin_log($pdo, 'iGiya', 'bundled_recordings', "$added words");
    } catch (Throwable $e) {
        error_log('iGiya bundled recordings: ' . $e->getMessage());
    }
}

/**
 * Pangasinan syllables, the same rule as backend/vocab/build_vocab.py:
 * (C)V(C), one vowel per syllable, "ng" counts as one consonant. One consonant between vowels
 * starts the next syllable (a-so), two are split (am-pe), of three the last two stay together
 * when they are like "pl", "tr" (sam-plo); b/p/k/d/t + w starts a syllable (ka-bwa-san, where "bw" is said like "bu"), other consonants
 * before w or y are split (ban-wa, wag-wag, pal-ya, bun-yag, tik-yab). Returns "a-so".
 */
function syllabify_word(string $word): string {
    $word = mb_strtolower(trim($word));
    if (strpos($word, ' ') !== false) {
        return implode(' ', array_map('syllabify_word', preg_split('/\s+/', $word)));
    }
    if (strpos($word, '-') !== false) {                       // "man-aral": the hyphen is a syllable break too
        return implode('-', array_filter(array_map('syllabify_word', explode('-', $word)), fn($p) => $p !== ''));
    }
    $ph = [];
    $chars = preg_split('//u', $word, -1, PREG_SPLIT_NO_EMPTY);
    for ($i = 0; $i < count($chars); $i++) {
        if ($chars[$i] === 'n' && ($chars[$i + 1] ?? '') === 'g') { $ph[] = 'ng'; $i++; }
        elseif ($chars[$i] !== '-' && $chars[$i] !== "'") $ph[] = $chars[$i];
    }
    $isVowel = fn($p) => in_array($p, ['a', 'e', 'i', 'o', 'u', 'ë', 'á', 'é', 'í', 'ó', 'ú'], true);
    $vowels = [];
    foreach ($ph as $i => $p) if ($isVowel($p)) $vowels[] = $i;
    if (count($vowels) <= 1) return implode('', $ph);
    $onset2 = ['br', 'dr', 'gr', 'kr', 'pr', 'tr', 'fr', 'bl', 'kl', 'gl', 'pl', 'fl', 'ts'];
    $bounds = [];
    for ($k = 0; $k + 1 < count($vowels); $k++) {
        [$a, $b] = [$vowels[$k], $vowels[$k + 1]];
        $n = $b - $a - 1;
        if ($n <= 0) $bounds[] = $b;
        elseif ($n === 2 && $ph[$b - 1] === 'w' && in_array($ph[$b - 2], ['b', 'p', 'k', 'd', 't'], true)) $bounds[] = $b - 2;   // ka-bwa-san
        elseif ($n <= 2) $bounds[] = $b - 1;
        else $bounds[] = in_array($ph[$b - 2] . $ph[$b - 1], $onset2, true) ? $b - 2 : $b - 1;
    }
    $parts = [];
    $start = 0;
    foreach ($bounds as $bnd) { $parts[] = implode('', array_slice($ph, $start, $bnd - $start)); $start = $bnd; }
    $parts[] = implode('', array_slice($ph, $start));
    return implode('-', $parts);
}

/** The file name Giya's voice for a word is saved under (it changes when "say it like" changes). */
function voice_slug(string $word, ?string $sayAs = null): string {
    return audio_slug(($sayAs !== null && trim($sayAs) !== '') ? $sayAs : $word);
}

/**
 * Adds words to lessons of their category (LESSON_SIZE per lesson), making new lessons at the end.
 * $rows: [['pangasinan','english','category','syllables'?,'stress'?,'picture'?,'say_as'?], …]
 * Returns ['added' => n, 'skipped' => n, 'lessons' => n new lessons, 'errors' => [..]].
 */
function import_words(PDO $pdo, array $rows, string $source): array {
    ensure_vocabulary($pdo);
    $added = $skipped = $newLessons = 0;
    $errors = [];
    $exists = $pdo->prepare('SELECT COUNT(*) FROM words WHERE pangasinan = ? AND english = ?');
    $last = $pdo->prepare('SELECT t.topic_id, t.lesson, COUNT(w.word_id) AS n FROM topics t
                             LEFT JOIN words w ON w.topic_id = t.topic_id
                            WHERE t.category = ? GROUP BY t.topic_id, t.lesson ORDER BY t.lesson DESC LIMIT 1');
    $inTopic = $pdo->prepare('SELECT COUNT(*) FROM words WHERE topic_id = ? AND pangasinan = ?');
    $newTopic = $pdo->prepare('INSERT INTO topics (name, category, lesson, sort_order) VALUES (?, ?, ?, ?)');
    $ins = $pdo->prepare('INSERT INTO words (topic_id, pangasinan, syllables, stress, say_as, english, picture, source)
                          VALUES (?, ?, ?, ?, ?, ?, ?, ?)');
    foreach ($rows as $i => $r) {
        $line = $i + 2;
        $word = mb_strtolower(clean_name((string)($r['pangasinan'] ?? '')));
        $english = clean_name((string)($r['english'] ?? ''));
        $category = mb_substr(clean_name((string)($r['category'] ?? '')), 0, 34) ?: 'Everyday Words';
        if ($word === '' || $english === '') { $errors[] = "Line $line: the Pangasinan word and the English meaning are needed."; continue; }
        if (preg_match('/[^\p{L} \'’-]/u', $word) || mb_strlen($word) > 60) { $errors[] = "Line $line: \"$word\" can only have letters (60 at most)."; continue; }
        if (mb_strlen($english) > 60) $english = mb_substr($english, 0, 60);
        $exists->execute([$word, $english]);
        if ($exists->fetchColumn()) { $skipped++; continue; }
        $syll = mb_strtolower(preg_replace('/\s+/u', '', (string)($r['syllables'] ?? '')));
        if ($syll === '' || str_replace('-', '', $syll) !== str_replace([' ', '-'], '', $word)) $syll = syllabify_word($word);
        $stress = (isset($r['stress']) && ctype_digit((string)$r['stress'])) ? (int)$r['stress'] : null;
        if ($stress !== null && ($stress < 1 || $stress > count(preg_split('/[-\s]+/u', trim($syll), -1, PREG_SPLIT_NO_EMPTY)))) $stress = null;
        $sayAs = trim((string)($r['say_as'] ?? '')) ?: null;
        $picture = mb_substr(trim((string)($r['picture'] ?? '')), 0, 16) ?: null;

        $last->execute([$category]);
        $l = $last->fetch();
        $topicId = null;
        if ($l && (int)$l['n'] < LESSON_SIZE) {
            $inTopic->execute([(int)$l['topic_id'], $word]);
            if (!$inTopic->fetchColumn()) $topicId = (int)$l['topic_id'];
        }
        if ($topicId === null) {
            $lesson = $l ? (int)$l['lesson'] + 1 : 1;
            $order = (int)$pdo->query('SELECT COALESCE(MAX(sort_order), 0) + 1 FROM topics')->fetchColumn();
            $name = mb_substr("$category $lesson", 0, 50);
            while ((int)$pdo->query('SELECT COUNT(*) FROM topics WHERE name = ' . $pdo->quote($name))->fetchColumn()) {
                $lesson++;
                $name = mb_substr("$category $lesson", 0, 50);
            }
            $newTopic->execute([$name, $category, $lesson, min(65535, $order)]);
            $topicId = (int)$pdo->lastInsertId();
            $newLessons++;
        }
        $ins->execute([$topicId, $word, $syll, $stress, $sayAs, $english, $picture, mb_substr($source, 0, 120)]);
        $added++;
    }
    return ['added' => $added, 'skipped' => $skipped, 'lessons' => $newLessons, 'errors' => $errors];
}
