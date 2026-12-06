<?php
// POST /igiya/api/ping.php   body: {"student_id": 1}   header X-Igiya-Token: <from login>
// Sent by the app about once a minute while a learner has it open,
// so the Admin Dashboard can show who is "online now".
require_once __DIR__ . '/auth.php';
require_method('POST');

$studentId = int_param(input()['student_id'] ?? null, 'student_id');
require_student($studentId);
touch_student(db(), $studentId);
respond(['ok' => true]);
