<?php
// Syllable voice (included by admin.php and ai.php, never opened directly).
//
// The most accurate way for Giya to say a word without recording every word: a native speaker records
// each SYLLABLE once (Teacher Dashboard → Syllable voice). Pangasinan is written as it is said, and the
// 1,095 words of iGiya use only about 460 different syllables (a, ma, la, ta, … ; the 100 most common
// cover 72 % of all syllables). Giya then builds every word from those real syllables, in the order of
// the word list's syllables (a-so), with the stressed syllable longer and a little higher, at the class
// pace (backend/ai_service/syllable_voice.py). The sounds are the speaker's own, so they are right;
// only the joins between syllables are made by the computer.
//
// Files: htdocs/igiya/audio/syllables/<file>.wav (one per syllable). Order of the voices a learner hears:
//   1. the speaker's recording of the whole word (Voice check → Native speaker recordings)
//   2. the syllable voice, when every syllable of the word is recorded (and it is turned on)
//   3. Giya AI's voice (Meta MMS), 4. the tablet's own voice.
require_once __DIR__ . '/levels_lib.php';

function syllables_dir(): string {
    return dirname(__DIR__) . '/audio/syllables';
}

/** A syllable as it is stored: lower case, stress accents removed (á → a), ë and ñ kept, letters and ' only. */
function syllable_key(string $s): string {
    $map = ['à'=>'a','á'=>'a','â'=>'a','ä'=>'a','ã'=>'a','è'=>'e','é'=>'e','ê'=>'e','ì'=>'i','í'=>'i','î'=>'i','ï'=>'i',
            'ò'=>'o','ó'=>'o','ô'=>'o','ö'=>'o','õ'=>'o','ù'=>'u','ú'=>'u','û'=>'u','ü'=>'u', '’'=>"'", '`'=>"'"];
    $s = strtr(mb_strtolower(trim($s), 'UTF-8'), $map);
    return preg_replace("/[^a-zëñ']/u", '', $s);
}

/** File name of a syllable's recording (ë and e are different sounds, so they get different names). */
function syllable_file(string $key): string {
    $f = strtr($key, ['ë' => '_e', 'ñ' => 'ny', "'" => 'q']);
    return preg_replace('/[^a-z_]/', '', $f) . '.wav';
}

/**
 * A word's syllables, word by word: "i-sa pu-lo" → [["i","sa"],["pu","lo"]].
 * Without a syllable split the word counts as one syllable.
 */
function word_syllable_groups(string $syllables, string $word): array {
    $source = trim($syllables) !== '' ? $syllables : $word;
    $groups = [];
    foreach (preg_split('/\s+/u', trim($source)) as $part) {
        $keys = [];
        foreach (preg_split('/[-·.‧]/u', $part) as $s) {
            $k = syllable_key($s);
            if ($k !== '') $keys[] = $k;
        }
        if ($keys) $groups[] = $keys;
    }
    return $groups;
}

/** Absolute paths of a word's syllable recordings, grouped by word, or null if one is missing. */
function word_syllable_files(string $syllables, string $word): ?array {
    $dir = syllables_dir();
    $out = [];
    foreach (word_syllable_groups($syllables, $word) as $group) {
        $files = [];
        foreach ($group as $k) {
            $path = $dir . '/' . syllable_file($k);
            if (!is_file($path)) return null;
            $files[] = $path;
        }
        $out[] = $files;
    }
    return $out ?: null;
}

/**
 * Every syllable of the word list: how many words use it, a few example words, and whether it is
 * recorded; most used first (recording those first makes the most words ready).
 */
function syllable_bank(PDO $pdo): array {
    $dir = syllables_dir();
    $rows = $pdo->query('SELECT word_id, pangasinan, syllables FROM words ORDER BY word_id')->fetchAll();
    $bank = [];
    $wordsReady = 0;
    foreach ($rows as $r) {
        $keys = array_merge(...(word_syllable_groups((string)$r['syllables'], (string)$r['pangasinan']) ?: [[]]));
        $ready = (bool)$keys;
        foreach (array_unique($keys) as $k) {
            $bank[$k] ??= ['syllable' => $k, 'file' => 'syllables/' . syllable_file($k), 'words' => 0, 'examples' => [],
                           'example_ids' => [], 'recorded' => is_file($dir . '/' . syllable_file($k))];
            $bank[$k]['words']++;
            if (count($bank[$k]['examples']) < 3) {
                $bank[$k]['examples'][] = (string)$r['pangasinan'];
                $bank[$k]['example_ids'][] = (int)$r['word_id'];
            }
            if (!$bank[$k]['recorded']) $ready = false;
        }
        if ($ready) $wordsReady++;
    }
    $list = array_values($bank);
    usort($list, fn($a, $b) => [$b['words'], $a['syllable']] <=> [$a['words'], $b['syllable']]);
    return ['syllables' => $list, 'recorded' => count(array_filter($list, fn($s) => $s['recorded'])),
            'words_total' => count($rows), 'words_ready' => $wordsReady];
}

/** Remembers how well the speech recognizer heard Giya AI's voice of a word (0-100). */
function save_voice_quality(PDO $pdo, string $slug, int $score, string $heard): void {
    try {
        $pdo->exec('CREATE TABLE IF NOT EXISTS voice_quality (
            slug        VARCHAR(120) PRIMARY KEY,
            score       TINYINT UNSIGNED NOT NULL,
            heard       VARCHAR(100) NULL,
            updated_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
          ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
        $pdo->prepare('INSERT INTO voice_quality (slug, score, heard) VALUES (?, ?, ?)
                       ON DUPLICATE KEY UPDATE score = VALUES(score), heard = VALUES(heard)')
            ->execute([$slug, max(0, min(100, $score)), mb_substr($heard, 0, 100)]);
    } catch (PDOException $e) {
        error_log('iGiya voice_quality: ' . $e->getMessage());   // never stops the voice
    }
}

/**
 * Words whose Giya AI voice the speech recognizer did not hear well (score under 85), worst first,
 * with their syllables: these are the words to fix first (record the word, or its syllables).
 */
function unclear_words(PDO $pdo, int $limit = 40): array {
    try {
        $rows = $pdo->query('SELECT slug, score, heard FROM voice_quality WHERE score < 85 ORDER BY score, slug')->fetchAll();
    } catch (PDOException $e) {
        return [];                                                // no voice made yet
    }
    if (!$rows) return [];
    $bySlug = [];
    foreach ($pdo->query('SELECT word_id, pangasinan, syllables, say_as, audio_file FROM words')->fetchAll() as $w) {
        $spoken = trim((string)($w['say_as'] ?? '')) !== '' ? (string)$w['say_as'] : (string)$w['pangasinan'];
        $bySlug[audio_slug($spoken)] = $w;
    }
    $dir = syllables_dir();
    $out = [];
    foreach ($rows as $r) {
        $w = $bySlug[$r['slug']] ?? null;
        if (!$w || !empty($w['audio_file'])) continue;          // gone, or a speaker already recorded the word
        $syl = [];
        foreach (word_syllable_groups((string)$w['syllables'], (string)$w['pangasinan']) as $g) {
            foreach ($g as $k) $syl[] = ['syllable' => $k, 'recorded' => is_file($dir . '/' . syllable_file($k))];
        }
        $out[] = ['word_id' => (int)$w['word_id'], 'word' => (string)$w['pangasinan'], 'score' => (int)$r['score'],
                  'heard' => (string)$r['heard'], 'syllables' => $syl];
        if (count($out) >= $limit) break;
    }
    return $out;
}

/** Deletes the saved syllable voices (after a syllable recording changed) and makes tablets fetch them again. */
function clear_syllable_voices(PDO $pdo, string $by): int {
    $n = 0;
    $dir = dirname(__DIR__) . '/audio/mms';
    foreach (is_dir($dir) ? (glob($dir . '/*_sv.wav') ?: []) : [] as $f) if (@unlink($f)) $n++;
    save_settings($pdo, ['voice_version' => class_rules($pdo)['voice_version'] + 1], $by);
    return $n;
}
