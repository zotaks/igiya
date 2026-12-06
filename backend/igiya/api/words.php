<?php
// GET /igiya/api/words.php?topic_id=1   → words in one topic
// GET /igiya/api/words.php?random=5     → 5 random words (for Quiz / activities)
//
// Native-speaker recordings: put a file named after the word in igiya/audio/words/
// (bato.mp3, andeket.wav, … same name rule as audio_slug(): lower case, ë → e, spaces → _).
// Words without an audio_file in the database then use it automatically.
require_once __DIR__ . '/words_lib.php';
require_method('GET');

$cols = 'w.word_id, w.topic_id, t.name AS topic, w.pangasinan, w.syllables, w.stress, w.say_as, w.english, w.picture,
         w.color_hex, w.image_file, w.audio_file, w.example_pag, w.example_en';
$pdo = db();
ensure_vocabulary($pdo);   // adds the newest word list to an older database (once)

if (isset($_GET['topic_id'])) {
    $stmt = $pdo->prepare("SELECT $cols FROM words w JOIN topics t ON t.topic_id = w.topic_id WHERE w.topic_id = ? ORDER BY w.word_id");
    $stmt->execute([int_param($_GET['topic_id'], 'topic_id')]);
} elseif (isset($_GET['random'])) {
    $n = min(20, int_param($_GET['random'], 'random'));
    $stmt = $pdo->prepare("SELECT $cols FROM words w JOIN topics t ON t.topic_id = w.topic_id ORDER BY RAND() LIMIT $n");
    $stmt->execute();
} else {
    $stmt = $pdo->query("SELECT $cols FROM words w JOIN topics t ON t.topic_id = w.topic_id ORDER BY t.sort_order, w.topic_id, w.word_id");
}

$words = $stmt->fetchAll();
// Native-speaker recordings in audio/words/ (read the folder once, not once per word).
$recordings = [];
$dir = dirname(__DIR__) . '/audio/words';
foreach (is_dir($dir) ? (scandir($dir) ?: []) : [] as $f) {
    if (!in_array(strtolower(pathinfo($f, PATHINFO_EXTENSION)), ['mp3', 'wav', 'm4a', 'ogg'], true)) continue;
    $recordings[strtolower(pathinfo($f, PATHINFO_FILENAME))] ??= 'words/' . $f;
}
// Photos a teacher put in igiya/images/words/, named after the word like the recordings (aso.jpg, andeket.png …).
// A picture uploaded in Teacher Dashboard → Words comes first.
$photos = [];
$pdir = dirname(__DIR__) . '/images/words';
foreach (is_dir($pdir) ? (scandir($pdir) ?: []) : [] as $f) {
    if (!in_array(strtolower(pathinfo($f, PATHINFO_EXTENSION)), ['jpg', 'jpeg', 'png', 'webp'], true)) continue;
    $photos[strtolower(pathinfo($f, PATHINFO_FILENAME))] ??= 'server:words/' . rawurlencode($f);
}
foreach ($words as &$w) {
    if ($w['audio_file'] === null) $w['audio_file'] = $recordings[audio_slug((string)$w['pangasinan'])] ?? null;
    if (empty($w['image_file'])) $w['image_file'] = $photos[audio_slug((string)$w['pangasinan'])] ?? null;
    $w['word_id'] = (int)$w['word_id'];
    $w['topic_id'] = (int)$w['topic_id'];
    $w['stress'] = $w['stress'] === null ? null : (int)$w['stress'];
    $w['syllable_list'] = preg_split('/[-\s]+/u', trim((string)$w['syllables']), -1, PREG_SPLIT_NO_EMPTY);
}
unset($w);
respond(['ok' => true, 'words' => $words]);
