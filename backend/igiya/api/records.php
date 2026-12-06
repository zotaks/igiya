<?php
// GET /igiya/api/records.php              → progress of every student
// GET /igiya/api/records.php?student_id=1 → that student's last 100 saved answers
// Teacher only (XAMPP computer, teacher key or Admin Dashboard token).
require_once __DIR__ . '/progress_lib.php';
require_method('GET');
require_teacher();

$pdo = db();
ensure_device_columns($pdo);
ensure_admin_schema($pdo);
if (isset($_GET['student_id'])) {
    $stmt = $pdo->prepare(
        'SELECT r.result_id, r.activity, w.pangasinan, w.english, r.is_correct, r.difficulty, r.answer_given, r.session_code, r.created_at
           FROM activity_results r JOIN words w ON w.word_id = r.word_id
          WHERE r.student_id = ? ORDER BY r.created_at DESC, r.result_id DESC LIMIT 100'
    );
    $stmt->execute([int_param($_GET['student_id'], 'student_id')]);
    respond(['ok' => true, 'results' => $stmt->fetchAll()]);
}

$rows = $pdo->query(
    'SELECT p.*, TIMESTAMPDIFF(SECOND, p.last_seen, NOW()) AS seconds_since_seen,
            (st.device_id IS NOT NULL) AS tablet_linked, st.device_linked_at AS tablet_linked_at
       FROM student_progress p JOIN students st ON st.student_id = p.student_id
      ORDER BY p.full_name')->fetchAll();
$students = [];
foreach ($rows as $s) {
    $linked = (bool)$s['tablet_linked'];
    $at = $s['tablet_linked_at'];
    unset($s['tablet_linked'], $s['tablet_linked_at']);
    $s = progress_row($s);
    $s['tablet_linked'] = $linked;
    $s['tablet_linked_at'] = $at;
    $students[] = $s;
}
respond(['ok' => true, 'students' => $students]);
