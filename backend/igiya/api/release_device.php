<?php
// POST /igiya/api/release_device.php   body: {"student_id": 1}
// Teacher only. Unlinks a learner's name from their tablet (lost/broken/new
// tablet). The old tablet is logged out; the learner's progress is kept and the
// next tablet that logs in with this name becomes the linked one.
require_once __DIR__ . '/auth.php';
require_method('POST');
require_teacher();

$studentId = int_param(input()['student_id'] ?? null, 'student_id');
$pdo = db();
ensure_device_columns($pdo);
$stmt = $pdo->prepare('UPDATE students SET device_id = NULL, token_hash = NULL, device_linked_at = NULL WHERE student_id = ?');
$stmt->execute([$studentId]);
$found = $pdo->prepare('SELECT full_name FROM students WHERE student_id = ?');
$found->execute([$studentId]);
$row = $found->fetch();
if (!$row) fail('Student not found.', 404);
respond(['ok' => true, 'student_id' => $studentId, 'full_name' => $row['full_name']]);
