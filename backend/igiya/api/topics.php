<?php
// GET /igiya/api/topics.php   → lessons with their word counts (Learn Words screen)
//   topic_id, name ("Animals 2"), category ("Animals"), lesson (2), sort_order, word_count
// Lessons are shown grouped by category and opened in sort_order (locked levels).
require_once __DIR__ . '/words_lib.php';
require_method('GET');

$pdo = db();
ensure_vocabulary($pdo);   // adds the newest word list to an older database (once)
$rows = $pdo->query(
    'SELECT t.topic_id, t.name, COALESCE(t.category, t.name) AS category, COALESCE(t.lesson, 1) AS lesson,
            t.sort_order, COUNT(w.word_id) AS word_count
       FROM topics t LEFT JOIN words w ON w.topic_id = t.topic_id
      GROUP BY t.topic_id, t.name, t.category, t.lesson, t.sort_order
     HAVING word_count > 0
      ORDER BY t.sort_order, t.topic_id'
)->fetchAll();

$selections = lesson_word_selections($pdo);
$plans = $selections ? array_column(learn_lesson_progress($pdo, null, $selections), 'word_ids', 'topic_id') : [];
foreach ($rows as &$r) {
    if ($selections) $r['learn_word_ids'] = $plans[$r['topic_id']] ?? [];
    foreach (['topic_id', 'lesson', 'sort_order', 'word_count'] as $k) $r[$k] = (int)$r[$k];
}
respond(['ok' => true, 'topics' => $rows]);
