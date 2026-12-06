<?php
// GET /igiya/api/quests.php?student_id=1   header X-Igiya-Token: <from login>
// Today's 3 daily quests and this week's 3 weekly quests, with progress, how many
// quest sets the student finished, the quest streak and the class rules
// (locked levels, pass rate). See levels_lib.php.
require_once __DIR__ . '/progress_lib.php';
require_method('GET');

$studentId = int_param($_GET['student_id'] ?? null, 'student_id');
if (!is_teacher()) require_student($studentId);
$pdo = db();
$rules = class_rules($pdo);
$board = quest_board($pdo, $studentId, $rules);
respond(['ok' => true, 'quests' => $board, 'badges' => quest_badges($board),
         'rules' => public_rules($rules)]);
