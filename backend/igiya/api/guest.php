<?php
// POST /igiya/api/guest.php   body: {"device_id": "<id of this device>", "nickname": "Ana", "experience": "new|some|fluent"}
// Learners don't log in any more: on first open the app asks a nickname (letters only, no password) and how
// much Pangasinan the learner knows, and this page makes a guest profile tied to the device. The same
// device always gets the same profile back (a new token each time), so progress, quests and the Teacher
// Dashboard keep working. Sent again later it changes the nickname or the level (Settings).
//   → {"ok":true, "role":"student", "new_student":bool, "student":{student_id, full_name, avatar, experience}, "token":"…"}
// Every learner's name is different: a nickname another learner already has is refused (pick another one).
// Teachers don't use this page: they open the Teacher Dashboard with their name and secret key.
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/game_lib.php';
require_method('POST');

$in = input();
$deviceId = trim((string)($in['device_id'] ?? ''));
if (!preg_match('/^[A-Za-z0-9-]{16,64}$/', $deviceId)) {
    respond(['ok' => false, 'code' => 'old_app', 'error' => 'This app is out of date. Please install the newest iGiya app.'], 400);
}
$nickname = preg_replace('/\s+/u', ' ', trim((string)($in['nickname'] ?? '')));
$experience = (string)($in['experience'] ?? '');
if ($experience !== '' && !in_array($experience, ['new', 'some', 'fluent'], true)) fail('experience must be new, some or fluent.');
if ($nickname !== '') {
    preg_match_all('/[^\p{L} ]/u', $nickname, $m);
    if ($m[0]) respond(['ok' => false, 'error' => 'Letters only, please! Your nickname can’t have numbers or symbols.',
                        'invalid_characters' => array_values(array_unique($m[0]))], 422);
    if (mb_strlen($nickname) < 2) fail('Your nickname needs at least 2 letters.');
    if (mb_strlen($nickname) > 20) fail('Your nickname is too long (20 letters at most).');
}

$pdo = db();
limit_logins($pdo);
ensure_device_columns($pdo);
ensure_admin_schema($pdo);
ensure_game_schema($pdo);
// A nickname that is a teacher's name never becomes a learner's name.
if ($nickname !== '' && find_teacher($pdo, $nickname) !== null) fail('Please choose another nickname.');

$token = bin2hex(random_bytes(24));
$hash = hash('sha256', $token);

/**
 * The nickname, when no other learner has it. Names are never doubled (no more "Ana B"): the learner picks another
 * one. Capital letters and extra spaces don't make a name different ("Ana" = "ana").
 */
function free_name(PDO $pdo, string $nick, ?int $exceptId): string {
    $stmt = $pdo->prepare('SELECT student_id FROM students WHERE full_name = ?');
    $stmt->execute([$nick]);
    $owner = $stmt->fetchColumn();
    if ($owner !== false && (int)$owner !== $exceptId) {
        respond(['ok' => false, 'code' => 'name_taken',
                 'error' => "Another learner is already called “{$nick}”. Please choose a different name."], 409);
    }
    return $nick;
}

$pdo->beginTransaction();
try {
    $find = $pdo->prepare('SELECT student_id, full_name, avatar, experience FROM students WHERE device_id = ? ORDER BY last_seen DESC LIMIT 1 FOR UPDATE');
    $find->execute([$deviceId]);
    $student = $find->fetch();
    $isNew = !$student;
    if ($isNew) {
        if ($nickname === '') { $pdo->rollBack(); fail('Please type a nickname.'); }

        // A teacher's Unlink tablet action clears device_id, token_hash and
        // device_linked_at, but must NOT delete the learner's progress.
        // Reclaim the existing record instead of inserting a duplicate name.
        $byName = $pdo->prepare('SELECT student_id, full_name, avatar, experience, device_id, token_hash, device_linked_at
                                 FROM students WHERE full_name = ? FOR UPDATE');
        $byName->execute([$nickname]);
        $previous = $byName->fetch();
        if ($previous) {
            // A linked nickname belongs to its existing tablet and is never
            // reassigned merely because someone typed the same name.
            if ($previous['device_id'] !== null && $previous['device_id'] !== '') {
                $pdo->rollBack();
                respond(['ok' => false, 'code' => 'name_taken',
                         'error' => 'Another learner is already called “' . $previous['full_name'] . '”. Please choose a different name.'], 409);
            }
            // Require all unlink fields cleared. An incomplete/legacy record
            // should be reviewed by the teacher instead of silently claimed.
            if ($previous['token_hash'] !== null || $previous['device_linked_at'] !== null) {
                $pdo->rollBack();
                respond(['ok' => false, 'code' => 'relink_required',
                         'error' => 'Ask your teacher to unlink the old tablet again before continuing.'], 409);
            }
            $id = (int)$previous['student_id'];
            $exp = $previous['experience'] ?: ($experience ?: 'new');
            $pdo->prepare('UPDATE students SET device_id = ?, token_hash = ?, device_linked_at = NOW(),
                           last_login = NOW(), last_seen = NOW() WHERE student_id = ?')
                ->execute([$deviceId, $hash, $id]);
            $student = ['student_id' => $id, 'full_name' => $previous['full_name'],
                        'avatar' => avatar_decode($previous['avatar'] ?? null), 'experience' => $exp];
            $isNew = false;
        } else {
            $name = free_name($pdo, $nickname, null);
            $pdo->prepare('INSERT INTO students (full_name, last_login, last_seen, device_id, token_hash, device_linked_at, experience)
                           VALUES (?, NOW(), NOW(), ?, ?, NOW(), ?)')->execute([$name, $deviceId, $hash, $experience ?: 'new']);
            $student = ['student_id' => (int)$pdo->lastInsertId(), 'full_name' => $name, 'avatar' => null, 'experience' => $experience ?: 'new'];
        }
    } else {
        $id = (int)$student['student_id'];
        $name = $nickname !== '' && $nickname !== $student['full_name'] ? free_name($pdo, $nickname, $id) : $student['full_name'];
        $exp = $experience ?: ($student['experience'] ?: 'new');
        $pdo->prepare('UPDATE students SET full_name = ?, experience = ?, token_hash = ?, last_login = NOW(), last_seen = NOW() WHERE student_id = ?')
            ->execute([$name, $exp, $hash, $id]);
        $student = ['student_id' => $id, 'full_name' => $name, 'avatar' => avatar_decode($student['avatar'] ?? null), 'experience' => $exp];
    }
    $pdo->commit();
} catch (PDOException $e) {
    if ($pdo->inTransaction()) $pdo->rollBack();
    if ($e->getCode() === '23000') fail('Another learner is already called that. Please choose a different nickname.', 409);
    fail('Could not start. Please try again.', 500);
}
respond(['ok' => true, 'role' => 'student', 'new_student' => $isNew, 'student' => $student, 'token' => $token]);
