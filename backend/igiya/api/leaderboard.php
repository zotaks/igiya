<?php
// GET /igiya/api/leaderboard.php?student_id=1   (header X-Igiya-Token)
// This week's class ranking by XP (Monday to Sunday, like a weekly league): all ranked learners and this learner's place.
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/game_lib.php';
require_method('GET');

$studentId = int_param($_GET['student_id'] ?? null, 'student_id');
if (!is_teacher()) require_student($studentId);
$pdo = db();
ensure_admin_schema($pdo);
respond(['ok' => true] + learner_leaderboard($pdo, $studentId, (string)($_GET['period'] ?? 'weekly')));
