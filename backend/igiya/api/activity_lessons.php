<?php
// Activity-specific teacher word assignments. Empty/unconfigured lessons retain defaults.
require_once __DIR__ . '/words_lib.php';
$pdo = db();
ensure_vocabulary($pdo);
$pdo->exec('CREATE TABLE IF NOT EXISTS igiya_activity_words (
    activity VARCHAR(32) NOT NULL, topic_id INT UNSIGNED NOT NULL, word_id INT UNSIGNED NOT NULL,
    PRIMARY KEY (activity, topic_id, word_id), INDEX(topic_id, word_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
$allowed = ['learn_words','listen_find','say_it','build_word','quiz_easy','quiz_medium','quiz_hard','memory_match','animal_sounds','yes_no','map'];
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$in = $method === 'POST' ? input() : $_GET;
$activity = (string)($in['activity'] ?? '');
if (!in_array($activity, $allowed, true)) fail('Invalid activity.', 422);
if ($method === 'GET') {
    $topicId = isset($in['topic_id']) ? int_param($in['topic_id'], 'topic_id') : 0;
    $stmt = $pdo->prepare('SELECT topic_id, word_id FROM igiya_activity_words WHERE activity = ?' . ($topicId ? ' AND topic_id = ?' : '') . ' ORDER BY topic_id, word_id');
    $stmt->execute($topicId ? [$activity, $topicId] : [$activity]);
    $rows = $stmt->fetchAll();
    respond(['ok' => true, 'activity' => $activity, 'topic_id' => $topicId,
        'word_ids' => array_map('intval', array_column($rows, 'word_id')),
        'by_topic' => array_reduce($rows, function($acc, $row) {
            $acc[(string)$row['topic_id']][] = (int)$row['word_id']; return $acc;
        }, [])]);
}
if ($method !== 'POST') fail('Use POST.', 405);
$teacher = require_admin($pdo);
$topicId = int_param($in['topic_id'] ?? null, 'topic_id');
$ids = $in['word_ids'] ?? [];
if (!is_array($ids) || count($ids) > 500) fail('Choose up to 500 words.', 422);
$ids = array_values(array_unique(array_map('intval', $ids)));
if (in_array(0, $ids, true) || count(array_filter($ids, fn($id) => $id < 1)) > 0) fail('Invalid word ID.', 422);
$check = $pdo->prepare('SELECT COUNT(*) FROM words WHERE word_id = ? AND topic_id = ?');
foreach ($ids as $id) { $check->execute([$id, $topicId]); if (!(int)$check->fetchColumn()) fail('Selected word is not in this lesson.', 422); }
$pdo->beginTransaction();
try {
    $pdo->prepare('DELETE FROM igiya_activity_words WHERE activity = ? AND topic_id = ?')->execute([$activity, $topicId]);
    $insert = $pdo->prepare('INSERT INTO igiya_activity_words (activity, topic_id, word_id) VALUES (?, ?, ?)');
    foreach ($ids as $id) $insert->execute([$activity, $topicId, $id]);
    $pdo->commit();
} catch(Throwable $e) { $pdo->rollBack(); throw $e; }
admin_log($pdo, $teacher, 'lesson_activity_words', "$activity topic $topicId: " . count($ids) . ' words');
respond(['ok' => true, 'word_ids' => $ids, 'default_fallback' => !$ids]);
