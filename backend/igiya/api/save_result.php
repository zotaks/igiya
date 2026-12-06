<?php
// POST /igiya/api/save_result.php
// body: {"student_id": 1, "word_id": 18, "activity": "build_word",
//        "is_correct": true, "answer_given": "ba-to", "session_code": "optional",
//        "difficulty": "easy|medium|hard (quiz only)", "token": "<from login>"}
// The token (body "token" or header X-Igiya-Token) must belong to this student,
// so one learner can never save answers into another learner's progress.
// activity: learn_words | listen_find | say_it | build_word | quiz | review (Smart Review)
//           | memory_match | animal_sounds | yes_no | map (a Word Map question) | map_done (a finished level, answer "L12 S3")
// For a quiz, send the same session_code for all answers in one quiz run.
// "client_ref" (optional, from the app's outbox) makes a repeated send harmless:
// the same answer is saved only once ("duplicate": true).
// The reply's "quests_completed" lists 'daily' / 'weekly' when this answer finished
// all of today's (or this week's) quests, so the app can celebrate.
require_once __DIR__ . '/levels_lib.php';
require_method('POST');

$in = input();
$studentId = int_param($in['student_id'] ?? null, 'student_id');
$wordId    = int_param($in['word_id'] ?? null, 'word_id');
$activity  = (string)($in['activity'] ?? '');
$allowed   = ['learn_words', 'listen_find', 'say_it', 'build_word', 'quiz', 'review', 'memory_match', 'animal_sounds', 'yes_no',
              'map', 'map_done'];
if (!in_array($activity, $allowed, true)) fail('activity must be one of: ' . implode(', ', $allowed));

$isCorrect = filter_var($in['is_correct'] ?? false, FILTER_VALIDATE_BOOLEAN) ? 1 : 0;
if ($activity === 'learn_words') $isCorrect = 0; // viewing a word card is not graded
if ($activity === 'map_done') {                    // a finished Word Map level: "L<level> S<stars>"
    $isCorrect = 0;
    if (!preg_match('/^L\d{1,4} S[1-3]$/', (string)($in['answer_given'] ?? ''))) fail('answer_given must be like "L12 S3".');
}
$answer  = isset($in['answer_given']) ? mb_substr(trim((string)$in['answer_given']), 0, 100) : null;
$difficulty = null;
if ($activity === 'quiz' && isset($in['difficulty'])) {
    $difficulty = (string)$in['difficulty'];
    if (!in_array($difficulty, ['easy', 'medium', 'hard'], true)) fail('difficulty must be easy, medium or hard.');
}
require_student($studentId);
$session = isset($in['session_code']) ? mb_substr(trim((string)$in['session_code']), 0, 40) : null;
$clientRef = isset($in['client_ref']) ? preg_replace('/[^A-Za-z0-9_.:-]/', '', mb_substr((string)$in['client_ref'], 0, 60)) : null;
if ($clientRef === '') $clientRef = null;

$pdo = db();
ensure_admin_schema($pdo); // adds 'review' to older databases
$check = $pdo->prepare('SELECT (SELECT COUNT(*) FROM students WHERE student_id = ?) AS s, (SELECT COUNT(*) FROM words WHERE word_id = ?) AS w');
$check->execute([$studentId, $wordId]);
$c = $check->fetch();
if (!$c['s']) fail('Student not found. Log in again.', 404);
if (!$c['w']) fail('Word not found.', 404);

$stmt = $pdo->prepare(
    'INSERT INTO activity_results (student_id, word_id, activity, is_correct, difficulty, answer_given, session_code, client_ref)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
);
$duplicate = false;
try {
    $stmt->execute([$studentId, $wordId, $activity, $isCorrect, $difficulty, $answer, $session, $clientRef]);
} catch (PDOException $e) {
    // 1062 = this client_ref was already saved: the app sent it again after a lost reply.
    if ((int)($e->errorInfo[1] ?? 0) !== 1062) throw $e;
    $duplicate = true;
}
$resultId = $duplicate ? 0 : (int)$pdo->lastInsertId();
touch_student($pdo, $studentId);

// Did this answer finish today's or this week's quests? (Never blocks saving the answer.)
$completed = [];
try {
    $completed = quest_board($pdo, $studentId, class_rules($pdo))['just_completed'];
} catch (Throwable $e) {
    error_log('iGiya quests: ' . $e->getMessage());
}
respond(['ok' => true, 'result_id' => $resultId, 'duplicate' => $duplicate, 'quests_completed' => $completed]);
