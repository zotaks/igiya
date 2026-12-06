<?php
// POST /igiya/api/teacher_login.php   body: {"name": "<teacher name>", "passkey": "<secret key>"}
// Step 2 of the teacher login (step 1 is typing the teacher name on the Start page).
// The right secret key opens the Teacher Dashboard:
//   {"ok":true, "role":"admin", "admin":{"label":"…"}, "token":"…"}
// The app sends the token as the X-Admin-Token header to admin.php.
// Wrong keys are counted per device: after MAX_ADMIN_TRIES the device is locked
// out for LOCK_MINUTES (even for the right key).
require_once __DIR__ . '/db.php';
require_method('POST');

$in = input();
$name = clean_name((string)($in['name'] ?? ''));
$passkey = is_scalar($in['passkey'] ?? null) ? (string)$in['passkey'] : '';
if ($name === '' || $passkey === '') fail('Type the teacher name and the secret key.');
if (strlen($passkey) > 128) fail('That secret key is too long.');

$pdo = db();
limit_logins($pdo);
if (admin_locked($pdo)) {
    respond(['ok' => false, 'code' => 'locked',
             'error' => 'Too many wrong secret keys from this device. Wait ' . LOCK_MINUTES . ' minutes and try again.'], 429);
}

$teacher = find_teacher($pdo, $name);
if ($teacher === null || !check_passkey($teacher, $passkey)) {
    record_attempt($pdo, 'admin_fail');
    sleep(1); // slows down guessing
    if (admin_locked($pdo)) {
        respond(['ok' => false, 'code' => 'locked',
                 'error' => 'Too many wrong secret keys. This device is locked out for ' . LOCK_MINUTES . ' minutes.'], 429);
    }
    $left = MAX_ADMIN_TRIES - recent_attempts($pdo, 'admin_fail', LOCK_MINUTES);
    respond(['ok' => false, 'code' => 'wrong_passkey', 'tries_left' => $left,
             'error' => 'Wrong secret key. ' . $left . ($left === 1 ? ' try' : ' tries') . ' left.'], 401);
}

respond([
    'ok' => true,
    'role' => 'admin',
    'admin' => ['label' => $teacher['label']],
    'token' => create_admin_session($pdo, $teacher['label']),
    'expires_in_hours' => ADMIN_SESSION_HOURS,
]);
