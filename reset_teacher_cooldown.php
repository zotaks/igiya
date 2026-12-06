<?php
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

$configPath = $argv[1] ?? '';
if (!is_file($configPath)) {
    fwrite(STDERR, "The deployed iGiya config.php could not be found.\n");
    exit(1);
}

try {
    require $configPath;

    $dsn = 'mysql:host=' . DB_HOST . ';port=' . DB_PORT . ';dbname=' . DB_NAME . ';charset=utf8mb4';
    $pdo = new PDO($dsn, DB_USER, DB_PASS, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);

    $minutes = defined('LOCK_MINUTES') ? (int)LOCK_MINUTES : 15;
    $reset = $pdo->prepare(
        "DELETE FROM login_attempts
         WHERE kind = 'admin_fail' AND created_at > DATE_SUB(NOW(), INTERVAL ? MINUTE)"
    );
    $reset->bindValue(1, $minutes, PDO::PARAM_INT);
    $reset->execute();

    if ($reset->rowCount() === 0) {
        echo "There are no recent failed teacher-key attempts to clear.\n";
    } else {
        echo "Teacher cooldowns cleared. You can try signing in again.\n";
    }
} catch (Throwable $error) {
    fwrite(STDERR, "Check that MySQL is running in XAMPP and that the deployed iGiya database settings are correct.\n");
    exit(1);
}
