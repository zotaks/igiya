<?php
// GET /igiya/api/progress.php?student_id=1
// Full progress report for one student (the app's "My Progress" screen).
// See progress_lib.php for what the report contains.
// Privacy: a learner's tablet must send its login token (header X-Igiya-Token);
// the teacher (XAMPP computer, teacher key or Admin Dashboard) may open any learner.
require_once __DIR__ . '/progress_lib.php';
require_method('GET');

$studentId = int_param($_GET['student_id'] ?? null, 'student_id');
$teacher = is_teacher();
if (!$teacher) require_student($studentId);
$pdo = db();
$report = student_report($pdo, $studentId, $teacher);
if ($report === null) fail('Student not found.', 404);
if (!$teacher) touch_student($pdo, $studentId);
respond(['ok' => true] + $report);
