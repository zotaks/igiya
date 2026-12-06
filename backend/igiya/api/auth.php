<?php
// Who is calling? Keeps every learner's progress private.
//
//  • A learner's name is linked to ONE tablet (device_id) the first time they log in.
//    The same name on another tablet is refused until the teacher unlinks it.
//  • Each login gives the tablet a secret token. Saving answers and reading
//    progress need that token, so nobody can read or change another learner's
//    progress just by knowing their student_id.
//  • Teacher pages (records, unlink) work on the XAMPP computer itself, from another
//    computer that sends the TEACHER_KEY set in config.php, or with an Admin Dashboard
//    token (teacher name + secret key, header X-Admin-Token).
require_once __DIR__ . '/db.php';

// Adds the device columns to an older database automatically (no re-import needed).
function ensure_device_columns(PDO $pdo): void {
    static $done = false;
    if ($done) return;
    $cols = $pdo->query("SHOW COLUMNS FROM students LIKE 'device_id'")->fetchAll();
    if (!$cols) {
        $pdo->exec('ALTER TABLE students
            ADD COLUMN device_id        VARCHAR(64) NULL AFTER last_login,
            ADD COLUMN token_hash       CHAR(64)    NULL AFTER device_id,
            ADD COLUMN device_linked_at DATETIME    NULL AFTER token_hash');
    }
    $done = true;
}

// The token sent in the body wins (answers saved offline carry their own
// learner's token); otherwise the X-Igiya-Token header is used.
function request_token(): string {
    $in = input();
    $t = is_scalar($in['token'] ?? null) ? (string)$in['token'] : '';
    if ($t === '') $t = (string)($_SERVER['HTTP_X_IGIYA_TOKEN'] ?? '');
    return trim($t);
}

function is_teacher(): bool {
    if (admin_from_request(db()) !== null) return true;     // Teacher Dashboard (name + secret key)
    $ip = $_SERVER['REMOTE_ADDR'] ?? '';
    // Opened in a browser on the XAMPP computer (records.php, export). Not when the request
    // carries a student's login token: that is the app running on this computer (Chrome),
    // and a student must only ever see their own progress (Data Privacy Act).
    $studentToken = (string)($_SERVER['HTTP_X_IGIYA_TOKEN'] ?? '');
    // Through a tunnel (Recording Studio online) the request also comes from 127.0.0.1: that is NOT this computer.
    if (($ip === '127.0.0.1' || $ip === '::1') && $studentToken === '' && !request_is_proxied()) return true;
    $key = defined('TEACHER_KEY') ? (string)TEACHER_KEY : '';
    $sent = (string)($_SERVER['HTTP_X_IGIYA_TEACHER_KEY'] ?? '');
    return $key !== '' && $sent !== '' && hash_equals($key, $sent);
}

function require_teacher(): void {
    if (!is_teacher()) {
        respond(['ok' => false, 'code' => 'teacher_only',
                 'error' => 'Only the teacher can open this. Use the XAMPP computer or enter the teacher key.'], 403);
    }
}

// Stops the request unless the token belongs to this student.
function require_student(int $studentId): void {
    $pdo = db();
    ensure_device_columns($pdo);
    $token = request_token();
    $stmt = $pdo->prepare('SELECT token_hash FROM students WHERE student_id = ?');
    $stmt->execute([$studentId]);
    $row = $stmt->fetch();
    if (!$row) fail('Student not found. Log in again.', 404);
    if ($token === '' || empty($row['token_hash']) || !hash_equals($row['token_hash'], hash('sha256', $token))) {
        respond(['ok' => false, 'code' => 'not_signed_in',
                 'error' => 'Please log in again on this tablet.'], 401);
    }
}
