<?php
// First-time setup without phpMyAdmin: creates the igiya database from tools/igiya.sql
// (a copy of backend/database/igiya.sql). Open http://localhost/igiya/tools/install_db.php
// on the XAMPP computer.
//   * Opens only on the XAMPP computer itself (tools/.htaccess: Require local).
//   * Does nothing when the igiya database already has tables (never erases records).
require_once __DIR__ . '/../api/config.php';
header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$sqlFile = __DIR__ . '/igiya.sql';
try {
    $pdo = new PDO('mysql:host=' . DB_HOST . ';port=' . DB_PORT . ';charset=utf8mb4', DB_USER, DB_PASS,
                   [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
} catch (PDOException $e) {
    echo "Cannot connect to MySQL. Press Start next to MySQL in the XAMPP Control Panel, then reload this page.\n";
    echo "(If MySQL has a password or uses port 3307, set DB_PASS / DB_PORT in igiya/api/config.php.)\n";
    exit;
}
$tables = (int)$pdo->query('SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = ' . $pdo->quote(DB_NAME))->fetchColumn();
if ($tables > 0) {
    echo "The " . DB_NAME . " database already exists ($tables tables). Nothing was changed.\n";
    echo "Check it: http://localhost/igiya/api/version.php\n";
    exit;
}
if (!is_file($sqlFile)) {
    echo "Copy backend/database/igiya.sql into this folder (igiya/tools/igiya.sql), then reload this page.\n";
    exit;
}
$done = 0;
foreach (preg_split('/;\s*\R/', (string)file_get_contents($sqlFile)) as $stmt) {
    $stmt = trim(preg_replace('/^\s*--.*$/m', '', $stmt));
    if ($stmt === '') continue;
    try {
        $pdo->exec($stmt);
        $done++;
    } catch (PDOException $e) {
        echo "Stopped at a statement that failed: " . $e->getMessage() . "\n" . mb_substr($stmt, 0, 200) . "\n";
        exit;
    }
}
$words = (int)$pdo->query('SELECT COUNT(*) FROM ' . DB_NAME . '.words')->fetchColumn();
echo "Done: the " . DB_NAME . " database was created ($done statements, $words words).\n";
echo "Check it: http://localhost/igiya/api/version.php\n";
