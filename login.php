<?php
// POST /igiya/api/login.php   body: {"name": "Juan Dela Cruz", "device_id": "<id of this tablet>"}
// Name-only login: finds the student by name, or creates them the first time.
// Names may contain letters only (including ñ, ë and accented letters) and spaces.
// Numbers and special characters are rejected with a warning message.
//
// One name = one tablet: the first tablet that logs in with a name keeps it.
// The same name on a different tablet is refused (code "name_in_use") so two
// learners with the same name never share or see each other's progress.
// The teacher can free the name in the Progress Monitor ("Unlink tablet").
// Every login returns a new secret token; the app sends it with every answer.
require_once __DIR__ . '/auth.php';
require_method('POST');
// Teachers: typing a TEACHER NAME here does not log in a student. The answer is
//   {"ok":true, "role":"teacher", "teacher":{"name":"…"}, "needs_passkey":true}
// and the app then asks for the secret key and sends it to teacher_login.php.
$in = input();
$name = trim((string)($in['name'] ?? ''));
$name = preg_replace('/\s+/u', ' ', $name);
$deviceId = trim((string)($in['device_id'] ?? ''));

if ($name === '') fail('Please type your name.');

preg_match_all('/[^\p{L} ]/u', $name, $m);
$bad = array_values(array_unique($m[0]));
if ($bad) {
    respond([
        'ok' => false,
        'error' => 'Letters only, please! Your name can’t have numbers or symbols.',
        'invalid_characters' => $bad,
    ], 422);
}

limit_logins(db());

// Teacher name? Checked first, so it can never become a student name.
$teacher = find_teacher(db(), $name);
if ($teacher !== null) {
    if (admin_locked(db())) {
        respond(['ok' => false, 'code' => 'locked',
                 'error' => 'Too many wrong secret keys from this device. Wait ' . LOCK_MINUTES . ' minutes and try again.'], 429);
    }
    respond(['ok' => true, 'role' => 'teacher', 'needs_passkey' => true, 'teacher' => ['name' => $teacher['label']]]);
}
// Since v17 learners use guest profiles (guest.php); the app's "I'm a teacher" button sends teacher_only,
// so a name that is not a teacher's never makes a student here.
if (!empty($in['teacher_only'])) {
    // Learner names are never doubled: say now (on the nickname page) when another learner already has it,
    // not after the level and Ready pages. The learner of this tablet keeps their own name.
    $owner = db()->prepare('SELECT device_id FROM students WHERE full_name = ?');
    $owner->execute([$name]);
    $row = $owner->fetch();
    if ($row && !empty($row['device_id']) && !hash_equals((string)$row['device_id'], $deviceId)) {
        respond(['ok' => false, 'code' => 'name_taken',
                 'error' => "Another learner is already called “{$name}”. Please choose a different name."], 409);
    }
    respond(['ok' => false, 'code' => 'not_teacher', 'error' => 'That is not a teacher name. Check the spelling and try again.'], 400);
}
if (mb_strlen($name) < 2) fail('Your name needs at least 2 letters.');
if (mb_strlen($name) > 40) fail('Your name is too long (40 letters at most).');
if (!preg_match('/^[A-Za-z0-9-]{16,64}$/', $deviceId)) {
    respond(['ok' => false, 'code' => 'old_app',
             'error' => 'This app is out of date. Please install the newest iGiya app.'], 400);
}

$pdo = db();
ensure_device_columns($pdo);
ensure_admin_schema($pdo);
$token = bin2hex(random_bytes(24));
$hash = hash('sha256', $token);

$pdo->beginTransaction();
try {
    $find = $pdo->prepare('SELECT student_id, full_name, device_id, last_login, avatar FROM students WHERE full_name = ? FOR UPDATE');
    $find->execute([$name]);
    $student = $find->fetch();
    $isNew = false;
    $lastLogin = null;

    if (!$student) {
        $pdo->prepare('INSERT INTO students (full_name, last_login, last_seen, device_id, token_hash, device_linked_at)
                       VALUES (?, NOW(), NOW(), ?, ?, NOW())')->execute([$name, $deviceId, $hash]);
        $student = ['student_id' => (int)$pdo->lastInsertId(), 'full_name' => $name];
        $isNew = true;
    } else {
        if (!empty($student['device_id']) && !hash_equals($student['device_id'], $deviceId)) {
            $pdo->rollBack();
            respond([
                'ok' => false,
                'code' => 'name_in_use',
                'error' => 'Another learner is already called “' . $student['full_name'] . '”. Please choose a different name. '
                         . 'If it is you, ask your teacher to unlink your old tablet.',
            ], 409);
        }
        $lastLogin = $student['last_login'];
        $pdo->prepare('UPDATE students
                          SET last_login = NOW(), last_seen = NOW(), token_hash = ?, device_id = ?,
                              device_linked_at = COALESCE(device_linked_at, NOW())
                        WHERE student_id = ?')
            ->execute([$hash, $deviceId, $student['student_id']]);
        $student = ['student_id' => (int)$student['student_id'], 'full_name' => $student['full_name'],
                    'avatar' => avatar_decode($student['avatar'] ?? null)];
    }
    $pdo->commit();
} catch (PDOException $e) {
    if ($pdo->inTransaction()) $pdo->rollBack();
    // Two tablets created the same new name at the same moment.
    if ($e->getCode() === '23000') {
        respond(['ok' => false, 'code' => 'name_in_use',
                 'error' => 'Another learner is already called that. Please choose a different name.'], 409);
    }
    fail('Could not log in. Please try again.', 500);
}

respond([
    'ok' => true,
    'role' => 'student',
    'new_student' => $isNew,
    'last_login' => $lastLogin,
    'student' => $student,
    'token' => $token,
]);
