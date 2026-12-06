<?php
// POST /igiya/api/avatar.php   {"student_id": 1, "token": "<from login>", "avatar": {"skin": "s3", "hair": "curly", "shirt": "teal", …}}
// Saves the learner's own avatar (Home → tap the avatar → My avatar). Only that learner's
// tablet can change it. Allowed keys: skin, hair, hair_color, eyes, mouth, shirt, hat, item, bg, frame (short names chosen in the app).
require_once __DIR__ . '/auth.php';
require_method('POST');

$in = input();
$studentId = int_param($in['student_id'] ?? null, 'student_id');
require_student($studentId);
$avatar = avatar_clean($in['avatar'] ?? null);
if ($avatar === null) fail('Choose your avatar first.');
$pdo = db();
ensure_admin_schema($pdo);
$pdo->prepare('UPDATE students SET avatar = ? WHERE student_id = ?')->execute([json_encode($avatar), $studentId]);
touch_student($pdo, $studentId);
respond(['ok' => true, 'avatar' => $avatar]);
