<?php
// Meta MMS (Pangasinan voice + speech recognition), through the AI service that
// runs on this computer (backend/ai_service). The app only talks to this file.
//
// GET  ai.php?action=status                         is the AI service running? → {ok, running, tts, asr}
// GET  ai.php?action=tts&word_id=12[&slow=1][&mode=syllables]
//                                                   Pangasinan voice for a word (audio/wav), with its
//                                                   stressed syllable; mode=syllables: a … SO
// GET  ai.php?action=tts&text=maong[&slow=1]        … or for a phrase listed in AI_PHRASES
// POST ai.php?action=score&student_id=1&word_id=12  body: the child's recording (WAV)
//      header X-Igiya-Token: <from login>           → {ok, heard, score, passed, pass_score,
//                                                      heard_word, acoustic, text_match, hint}
// POST ai.php?action=calibrate&word_id=12           body: a recording (WAV); teachers only
//      header X-Admin-Token: <dashboard token>      → {ok, heard, score, passed, confidence, level_db, seconds}
//      (Voice check: nothing is saved here; the teacher then saves the test in admin.php)
//
// The pass score and the voice speed come from the Teacher Dashboard → Voice check
// (class_rules() in levels_lib.php; starting values in config.php).
//
// Voice files are saved in igiya/audio/mms/ the first time, so each word is made
// only once and keeps working when the AI service is off.
// Recordings of children's voices are NOT saved, only the score.
require_once __DIR__ . '/levels_lib.php';
require_once __DIR__ . '/syllables_lib.php';

/** Calls the AI service. Returns [http status, body, content type, test mode]; [0, …] when it is not running. */
function ai_call(string $path, ?string $body = null, string $type = 'audio/wav', int $timeout = AI_TIMEOUT): array {
    $opts = ['http' => [
        'method' => $body === null ? 'GET' : 'POST',
        'timeout' => $timeout,
        'ignore_errors' => true,
        'header' => $body === null ? '' : "Content-Type: $type\r\nContent-Length: " . strlen($body) . "\r\n",
        'content' => $body ?? '',
    ]];
    $res = @file_get_contents(rtrim(AI_SERVICE_URL, '/') . $path, false, stream_context_create($opts));
    if ($res === false) return [0, '', '', false, ''];
    $status = 0; $ctype = ''; $fake = false; $style = ''; $extra = [];
    foreach ($http_response_header ?? [] as $h) {
        if (preg_match('#^HTTP/\S+\s+(\d+)#', $h, $m)) $status = (int)$m[1];
        if (stripos($h, 'Content-Type:') === 0) $ctype = trim(substr($h, 13));
        if (stripos($h, 'X-Igiya-Fake:') === 0) $fake = trim(substr($h, 13)) === '1';
        if (stripos($h, 'X-Igiya-Style:') === 0) $style = trim(substr($h, 14));
        if (preg_match('/^X-Igiya-(Check|Clearer-Original):\s*(.*)$/i', $h, $m)) $extra[strtolower($m[1])] = trim($m[2]);
    }
    return [$status, $res, $ctype, $fake, $style, $extra];
}

/**
 * Words a child could say instead of $word (similar spelling, or from the same lesson), for the
 * "did they say another word?" check of the pronunciation score. At most 30.
 */
function similar_words(PDO $pdo, int $wordId, string $word): array {
    $len = mb_strlen($word);
    $key = audio_slug($word);
    $stmt = $pdo->prepare('SELECT pangasinan FROM words WHERE word_id <> ? AND CHAR_LENGTH(pangasinan) BETWEEN ? AND ?');
    $stmt->execute([$wordId, max(1, $len - 2), $len + 2]);
    $near = [];
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $w) {
        $d = levenshtein(audio_slug((string)$w), $key);
        if ($d > 0 && $d <= max(2, intdiv($len, 2))) $near[(string)$w] = $d;
    }
    asort($near);
    $out = array_slice(array_keys($near), 0, 20);
    $same = $pdo->prepare('SELECT w.pangasinan FROM words w JOIN words t ON t.topic_id = w.topic_id
                            WHERE t.word_id = ? AND w.word_id <> ? LIMIT 10');
    $same->execute([$wordId, $wordId]);
    foreach ($same->fetchAll(PDO::FETCH_COLUMN) as $w) if (!in_array($w, $out, true)) $out[] = (string)$w;
    return array_values(array_filter($out, fn($w) => audio_slug($w) !== $key && strpos($w, ',') === false));
}

$action = (string)($_GET['action'] ?? 'status');

switch ($action) {

case 'status':
    $rules = class_rules(db());
    [$code, $body] = ai_call('/health', null, 'audio/wav', 3);
    $h = $code === 200 ? json_decode($body, true) : null;
    $dir = dirname(__DIR__) . '/audio/mms';
    respond([
        'ok' => true,
        'running' => is_array($h),
        'tts' => $h['tts']['state'] ?? 'off',
        'asr' => $h['asr']['state'] ?? 'off',
        'test_mode' => (bool)($h['fake'] ?? false),
        'teacher_voice' => $h['teacher_voice']['state'] ?? 'off',   // ready / preparing / waiting / error / off
        'woman_voice' => $rules['woman_voice'] ? ($h['woman_voice']['state'] ?? 'off') : 'off',   // ready / missing / off
        'saved_voices' => is_dir($dir) ? count(glob($dir . '/*.wav')) : 0,
        'pass_score' => $rules['ai_pass_score'],
        'voice_version' => $rules['voice_version'],
    ]);

case 'tts':
    require_method('GET');
    $pdo = db();
    $sayAs = null;
    if (isset($_GET['word_id'])) {
        ensure_admin_schema($pdo);
        $stmt = $pdo->prepare('SELECT pangasinan, syllables, stress, say_as FROM words WHERE word_id = ?');
        $stmt->execute([int_param($_GET['word_id'], 'word_id')]);
        $row = $stmt->fetch();
        if (!$row) fail('Word not found.', 404);
        $text = $row['pangasinan'];
        $sayAs = $row['say_as'];   // "Say it like" (Voice check / Words): what the AI voice reads instead
        $wordRow = $row;
    } else {
        // Only words and phrases of the app, so the voice can't be used for anything else.
        $text = clean_name((string)($_GET['text'] ?? ''));
        $known = $pdo->prepare('SELECT COUNT(*) FROM words WHERE pangasinan = ?');
        $known->execute([$text]);
        if (!$known->fetchColumn() && !in_array(nickname_key($text), AI_PHRASES, true)) fail('Unknown word.', 404);
    }
    $slow = !empty($_GET['slow']);
    $bySyllable = ($_GET['mode'] ?? '') === 'syllables';   // a … SO (Build the Word, "By syllable")
    $spoken = ($sayAs !== null && trim($sayAs) !== '') ? $sayAs : (string)$text;
    $slug = audio_slug($spoken);
    if ($slug === '') fail('Unknown word.', 404);
    $dir = dirname(__DIR__) . '/audio/mms';
    $rules = class_rules($pdo);
    $speed = $slow ? $rules['slow_speed'] : $rules['voice_speed'];
    // The syllable voice first: built from a native speaker's recorded syllables (syllables_lib.php),
    // when every syllable of this word is recorded. Its sounds are real, so it is the most accurate.
    $sylFiles = (isset($wordRow) && $rules['syllable_voice'])
        ? word_syllable_files((string)$wordRow['syllables'], (string)$wordRow['pangasinan']) : null;
    if ($sylFiles !== null) {
        $file = $dir . '/v2_' . $slug . ($slow ? '_slow' : '') . ($bySyllable ? '_syl' : '') . '_sv.wav';
        if (is_file($file)) {
            $wav = file_get_contents($file);
        } else {
            $plan = ['words' => $sylFiles, 'stress' => $wordRow['stress'] ? (int)$wordRow['stress'] : null];
            [$code, $body] = ai_call('/syllable_voice?plan=' . rawurlencode(json_encode($plan, JSON_UNESCAPED_SLASHES))
                                     . '&syl_rate=' . $rules['syllable_rate'] . '&speed=' . $speed
                                     . '&mode=' . ($bySyllable ? 'syllables' : 'word'));
            if ($code === 200 && strncmp($body, 'RIFF', 4) === 0) {
                if (!is_dir($dir)) @mkdir($dir, 0775, true);
                @file_put_contents($file, $body, LOCK_EX);
                $wav = $body;
            }
        }
        if (isset($wav)) {
            header('Content-Type: audio/wav');
            header('Cache-Control: public, max-age=604800');
            header('X-Igiya-Voice: syllables');
            header('Content-Length: ' . strlen($wav));
            echo $wav;
            exit;
        }
        // The AI service is off and this word isn't saved yet: Giya AI's voice below (also needs the service).
    }
    $teacherVoice = (bool)$rules['teacher_voice'];     // sounds like the native speaker recorded in Voice check
    $womanVoice = (bool)$rules['woman_voice'];         // a woman's voice (when not the recorded speaker's)
    $file = $dir . '/v2_' . $slug . ($slow ? '_slow' : '') . ($bySyllable ? '_syl' : '') . ($teacherVoice ? '_t' : '')
          . ($womanVoice ? '_w' : '') . '.wav';
    if (!is_file($file)) {
        $seed = voice_seed($pdo, $slug);   // "Remake this word" (Voice check) picks a new one
        [$code, $body, $ctype, $fake, $style, $extra] = ai_call('/tts?text=' . rawurlencode($spoken) . '&slow=' . ($slow ? 1 : 0)
                                         . '&speed=' . $speed . '&seed=' . $seed
                                         . '&noise=' . $rules['voice_noise'] . '&rhythm=' . $rules['voice_rhythm']
                                         . (isset($wordRow) ? '&word=' . rawurlencode((string)$wordRow['pangasinan'])
                                             . '&syllables=' . rawurlencode((string)$wordRow['syllables'])
                                             . ($wordRow['stress'] ? '&stress=' . (int)$wordRow['stress'] : '') : '')
                                         . '&mode=' . ($bySyllable ? 'syllables' : 'word')
                                         . '&syl_rate=' . $rules['syllable_rate']
                                         . ($teacherVoice ? '&style=teacher&ref_dir=' . rawurlencode(dirname(__DIR__) . '/audio/words') : '')
                                         . ($womanVoice ? '&woman=1' : ''));
        if ($code !== 200 || strncmp($body, 'RIFF', 4) !== 0) {
            respond(['ok' => false, 'code' => 'ai_offline',
                     'error' => 'The Pangasinan voice is not available right now.'], 503);
        }
        // Not saved: test-mode beeps, and a voice that isn't the one asked for yet: the recorded teacher's
        // (the AI service is still learning her voice), or a woman's (praat-parselmouth missing in the AI
        // service); it is asked again next time.
        $want = $teacherVoice ? ['teacher'] : ($womanVoice ? ['woman'] : ['mms', '']);
        if ($teacherVoice && $womanVoice) $want = ['teacher'];
        // Meta's own voice kept on purpose because the woman's voice made this word unclear: save it too.
        $keep = !$fake && (in_array($style, $want, true) || ($extra['clearer-original'] ?? '0') === '1');
        if ($keep) {
            if (!is_dir($dir)) @mkdir($dir, 0775, true);
            @file_put_contents($file, $body, LOCK_EX);
            // How well the speech recognizer heard Giya's own word ("92 aso take 1"): the Syllable voice
            // page lists unclear words first, so a speaker can record them.
            if (!$slow && !$bySyllable && preg_match('/^(\d+)\s+(\S+)\s+take\s+(\d+)/', $extra['check'] ?? '', $c)) {
                save_voice_quality($pdo, $slug, (int)$c[1], $c[2] === '-' ? '' : $c[2]);
            }
        }
        $wav = $body;
    } else {
        $wav = file_get_contents($file);
    }
    header('Content-Type: audio/wav');
    header(isset($keep) && !$keep ? 'Cache-Control: no-store' : 'Cache-Control: public, max-age=604800');
    header('Content-Length: ' . strlen($wav));
    echo $wav;
    exit;

case 'score':
case 'calibrate':
    require_method('POST');
    $pdo = db();
    ensure_admin_schema($pdo);
    $calibrate = $action === 'calibrate';
    $studentId = 0;
    if ($calibrate) {
        require_admin($pdo);                       // Voice check in the Teacher Dashboard
    } else {
        $studentId = int_param($_GET['student_id'] ?? null, 'student_id');
        require_student($studentId);
    }
    $wordId = int_param($_GET['word_id'] ?? null, 'word_id');
    $stmt = $pdo->prepare('SELECT pangasinan, say_as FROM words WHERE word_id = ?');
    $stmt->execute([$wordId]);
    $wrow = $stmt->fetch();
    if (!$wrow) fail('Word not found.', 404);
    $word = $wrow['pangasinan'];
    $also = (string)($wrow['say_as'] ?? '');   // "say it like" is accepted too
    $audio = file_get_contents('php://input');
    if ($audio === '' || $audio === false) fail('No recording received.');
    if (strlen($audio) > 3 * 1024 * 1024) fail('The recording is too long.', 413);
    $passScore = class_rules($pdo)['ai_pass_score'];
    $type = (string)($_SERVER['CONTENT_TYPE'] ?? 'audio/wav');
    $others = implode(',', similar_words($pdo, $wordId, (string)$word));
    [$code, $body] = ai_call('/score?expected=' . rawurlencode((string)$word) . '&pass_score=' . $passScore
                             . ($also !== '' ? '&also=' . rawurlencode($also) : '')
                             . ($others !== '' ? '&others=' . rawurlencode($others) : ''), $audio, $type);
    if ($code === 0 || $code === 503) {
        respond(['ok' => false, 'code' => 'ai_offline', 'error' => 'Giya’s ears are resting (the AI service is off).'], 503);
    }
    $r = json_decode($body, true);
    if ($code !== 200 || !is_array($r) || empty($r['ok'])) {
        fail((string)($r['error'] ?? 'Could not check the recording.'), $code >= 400 && $code < 500 ? 422 : 502);
    }
    $score = max(0, min(100, (int)$r['score']));
    $heard = mb_substr((string)($r['heard'] ?? ''), 0, 100);
    $extra = [
        'heard_word' => mb_substr((string)($r['heard_word'] ?? ''), 0, 60),   // another word of the lesson was said
        'acoustic'   => isset($r['acoustic']) ? (float)$r['acoustic'] : null,  // 0-1 how well the audio fits the word
        'text_match' => isset($r['text_match']) ? (float)$r['text_match'] : null,
        'hint'       => in_array($r['hint'] ?? '', ['too_quiet', 'too_loud', 'too_short'], true) ? $r['hint'] : '',
    ];
    if ($calibrate) {
        respond(['ok' => true, 'heard' => $heard, 'score' => $score, 'passed' => $score >= $passScore, 'pass_score' => $passScore,
                 'confidence' => (float)($r['confidence'] ?? 0), 'level_db' => isset($r['level_db']) ? (float)$r['level_db'] : null,
                 'seconds' => isset($r['seconds']) ? (float)$r['seconds'] : null] + $extra);
    }
    $pdo->prepare('INSERT INTO pronunciation_scores (student_id, word_id, heard, score) VALUES (?, ?, ?, ?)')
        ->execute([$studentId, $wordId, $heard, $score]);
    touch_student($pdo, $studentId);
    respond(['ok' => true, 'heard' => $heard, 'score' => $score, 'passed' => $score >= $passScore, 'pass_score' => $passScore] + $extra);

default:
    fail('Unknown action.', 400);
}
