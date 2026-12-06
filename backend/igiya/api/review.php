<?php
// GET /igiya/api/review.php?student_id=1   header X-Igiya-Token: <from login>
// Smart Review: the words this student needs to practise most (see review_words()
// in progress_lib.php). The app turns them into a short practice game.
require_once __DIR__ . '/progress_lib.php';
require_method('GET');

$studentId = int_param($_GET['student_id'] ?? null, 'student_id');
if (!is_teacher()) require_student($studentId);
$pdo = db();
respond(['ok' => true, 'words' => review_words($pdo, $studentId, 6)]);
