<?php
// POST /igiya/api/shop.php   {"student_id": 1, "token": "<from guest.php>", "item": "bg:ocean"}
// Buys an avatar item with coins (game_lib.php: SHOP_ITEMS and how coins are earned).
//   → {"ok":true, "coins": left, "owned": [...]}
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/game_lib.php';
require_method('POST');

$in = input();
$studentId = int_param($in['student_id'] ?? null, 'student_id');
require_student($studentId);
$item = (string)($in['item'] ?? '');
if (!isset(SHOP_ITEMS[$item])) fail('That item is not in the shop.', 400);
$pdo = db();
ensure_admin_schema($pdo);
$owned = owned_items($pdo, $studentId);
if (in_array($item, $owned, true)) respond(['ok' => true, 'coins' => coins_of($pdo, $studentId), 'owned' => $owned]);
$coins = coins_of($pdo, $studentId);
if ($coins < SHOP_ITEMS[$item]) {
    respond(['ok' => false, 'code' => 'not_enough_coins', 'coins' => $coins,
             'error' => 'You need ' . (SHOP_ITEMS[$item] - $coins) . ' more coins. Play the Word Map to earn coins!'], 402);
}
$owned[] = $item;
$pdo->prepare('UPDATE students SET shop_items = ? WHERE student_id = ?')->execute([json_encode($owned), $studentId]);
touch_student($pdo, $studentId);
respond(['ok' => true, 'coins' => coins_of($pdo, $studentId), 'owned' => $owned]);
