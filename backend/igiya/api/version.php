<?php
// GET /igiya/api/version.php   (open it in a browser to check the server copy in XAMPP)
// Says which version of the iGiya server files is installed and whether the database
// and the newest tables are ready. The app needs server_version 20261028 or newer.
require_once __DIR__ . '/auth.php';
require_method('GET');

$files = ['word_bank_lib.php', 'library.php', 'quests.php', 'levels_lib.php', 'words_lib.php', 'avatar.php', 'review.php', 'ai.php', 'export.php', 'version.php', 'syllables_lib.php', 'game_lib.php', 'guest.php', 'shop.php', 'leaderboard.php', 'recorder.php', 'recordings_lib.php'];
$missing = array_values(array_filter($files, fn($f) => !is_file(__DIR__ . '/' . $f)));
$database = 'ok';
try {
    $pdo = db();
    ensure_device_columns($pdo);
    ensure_admin_schema($pdo); // creates any new tables (quests, Voice check, …)
} catch (Throwable $e) {
    error_log('iGiya version check: ' . $e->getMessage());
    $database = 'error: check that MySQL is running and igiya.sql was imported';
}
// The address(es) tablets on the same Wi-Fi should use (this computer's private IPv4 addresses).
$tablet = [];
$port = (int)($_SERVER['SERVER_PORT'] ?? 80);
$folder = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/igiya/api/version.php')), '/');
foreach ((array)@gethostbynamel((string)gethostname()) as $ip) {
    if (preg_match('/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/', (string)$ip)) {
        $tablet[] = 'http://' . $ip . ($port !== 80 ? ':' . $port : '') . $folder;
    }
}
respond(['ok' => $missing === [] && $database === 'ok', 'server_version' => IGIYA_SERVER_VERSION,
         'php' => PHP_VERSION, 'database' => $database, 'missing_files' => $missing,
         'tablet_addresses' => array_values(array_unique($tablet)),
         'message' => $missing === [] && $database === 'ok'
             ? 'The iGiya server is up to date.'
             : 'Copy the whole backend/igiya folder from the newest zip into C:/xampp/htdocs/igiya.']);
