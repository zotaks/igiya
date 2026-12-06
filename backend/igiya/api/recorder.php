<?php
// Recording Studio for a native speaker far away (igiya/record/?k=<key>). The teacher makes the link in the
// Recording Studio's teacher page (record/teacher.html) or with admin.php create_recorder_link; the key in the
// link only lets someone record words and syllables: nothing else in iGiya can be seen or changed with it.
//
// GET  recorder.php?k=<key>                         what to record: words & phrases, syllables, how many are done
// POST recorder.php?k=<key>  {"word_id":12, "wav_base64":"<WAV>", "ms":830}     a word or phrase
// POST recorder.php?k=<key>  {"syllable":"so", "wav_base64":"<WAV>"}            a syllable of the syllable voice
// POST recorder.php?k=<key>  {"bank_id":3, "wav_base64":"<WAV>", "ms":830}      a word-bank word (not in the lessons yet)
// Recordings are saved exactly like the Teacher Dashboard's (igiya/audio/words, igiya/audio/syllables), so the
// app plays them at once (they come before every AI voice).
require_once __DIR__ . '/recordings_lib.php';
require_once __DIR__ . '/word_bank_lib.php';

$pdo = db();
ensure_admin_schema($pdo);
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$link = recorder_link_or_fail($pdo, (string)($_GET['k'] ?? ''));
$by = mb_substr('Studio: ' . $link['label'], 0, 60);   // shows in the Teacher Dashboard's activity log

if ($method === 'GET') {
    respond(['ok' => true, 'speaker' => $link['label'], 'expires_at' => $link['expires_at'], 'saved' => (int)$link['saved']]
            + recording_worklist($pdo));
}
require_method('POST');

// A free host or a busy speaker: no more than 30 saves a minute per link.
$recent = $pdo->prepare("SELECT COUNT(*) FROM admin_log WHERE admin_label = ? AND created_at > DATE_SUB(NOW(), INTERVAL 1 MINUTE)");
$recent->execute([$by]);
if ((int)$recent->fetchColumn() >= 30) fail('Saving too fast. Wait a moment and try again.', 429);

$in = input();
$wav = base64_decode((string)($in['wav_base64'] ?? ''), true);
if ($wav === false) fail('The recording is not a WAV file.', 422);
if (isset($in['word_id'])) {
    $wordId = int_param($in['word_id'], 'word_id');
    $file = save_word_recording($pdo, $by, $wordId, $wav, (int)($in['ms'] ?? 0));
    $result = ['ok' => true, 'word_id' => $wordId, 'audio_file' => $file];
} elseif (isset($in['bank_id'])) {
    $bankId = int_param($in['bank_id'], 'bank_id');
    $file = save_bank_recording($pdo, $by, $bankId, $wav, (int)($in['ms'] ?? 0));
    $result = ['ok' => true, 'bank_id' => $bankId, 'audio_file' => $file];
} elseif (isset($in['syllable'])) {
    $key = save_syllable_recording($pdo, $by, (string)$in['syllable'], $wav);
    $result = ['ok' => true, 'syllable' => $key];
} else {
    fail('Send word_id or syllable.');
}
$pdo->prepare('UPDATE recorder_links SET saved = saved + 1, last_used = NOW() WHERE link_id = ?')->execute([(int)$link['link_id']]);
respond($result);
