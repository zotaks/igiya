<?php
// Shared helpers: database connection, JSON input/output, CORS.
require_once __DIR__ . '/config.php';

// Version of these server files. The app refuses to work with an older copy in XAMPP
// (it then says to copy the new backend/igiya folder into htdocs). Check it in a browser:
// http://localhost/igiya/api/version.php
const IGIYA_SERVER_VERSION = 20261112;

// Settings added after the first config.php. If an older config.php was kept when the
// new files were copied, these defaults are used instead of stopping with an error.
foreach ([
    'ALLOWED_ORIGIN' => '*', 'TEACHER_KEY' => '', 'ADMIN_NAME' => '', 'ADMIN_PASSKEY' => '',
    'PASSKEY_MIN_LENGTH' => 6, 'ADMIN_SESSION_HOURS' => 12, 'ONLINE_SECONDS' => 120,
    'ADMIN_IDLE_MINUTES' => 30, 'MAX_ADMIN_TRIES' => 5, 'LOCK_MINUTES' => 15, 'MAX_LOGINS_PER_MINUTE' => 20,
    'AI_SERVICE_URL' => 'http://127.0.0.1:8765', 'AI_PASS_SCORE' => 75, 'AI_TIMEOUT' => 60,
    'AI_PHRASES' => ['maabig ya agew', 'maong', 'sige ni'],
    'DEFAULT_LOCK_LEVELS' => true, 'DEFAULT_PASS_RATE' => 75, 'QUIZ_QUESTIONS' => ['easy' => 5, 'medium' => 8, 'hard' => 10],
    'DEFAULT_DEVICE_MATCH' => 70, 'DEFAULT_VOICE_SPEED' => 1.0, 'DEFAULT_SLOW_SPEED' => 0.75,
    'DEFAULT_VOICE_NOISE' => 0.55, 'DEFAULT_VOICE_RHYTHM' => 0.65,
    'DEFAULT_SYLLABLE_RATE' => 3.0, 'DEFAULT_TEACHER_VOICE' => 0, 'DEFAULT_WOMAN_VOICE' => 1,
] as $name => $value) {
    if (!defined($name)) define($name, $value);
}

// Never show PHP errors (file paths, SQL) to the app or browser.
ini_set('display_errors', '0');
error_reporting(E_ALL);

header('Content-Type: application/json; charset=utf-8');
// Security headers: no caching of student data, no framing, no MIME sniffing, no referrer leaks.
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: DENY');
header('Referrer-Policy: no-referrer');
header('Access-Control-Allow-Origin: ' . ALLOWED_ORIGIN);
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
// Allow the headers the app sends (login token, teacher key, admin token). Any other
// header the browser asks about is allowed too, so an older/newer app never fails CORS.
$askedHeaders = preg_replace('/[^A-Za-z0-9,\- ]/', '', (string)($_SERVER['HTTP_ACCESS_CONTROL_REQUEST_HEADERS'] ?? ''));
header('Access-Control-Allow-Headers: Content-Type, X-Igiya-Token, X-Igiya-Teacher-Key, X-Admin-Token' . ($askedHeaders !== '' ? ', ' . $askedHeaders : ''));
header('X-Igiya-Server: ' . IGIYA_SERVER_VERSION);
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') { http_response_code(204); exit; }

// A database or code error the endpoint didn't catch: answer with JSON (the app shows
// the message) instead of an empty page. The details go to the Apache error log only.
set_exception_handler(function (Throwable $e) {
    error_log('iGiya API: ' . $e);
    if (!headers_sent()) {
        http_response_code(500);
        echo json_encode(['ok' => false, 'server_version' => IGIYA_SERVER_VERSION, 'error' => 'The iGiya server had a problem. Check that MySQL is running in XAMPP (details are in the Apache error log).']);
    }
    exit;
});

function db(): PDO {
    static $pdo = null;
    if ($pdo === null) {
        $dsn = 'mysql:host=' . DB_HOST . ';port=' . DB_PORT . ';dbname=' . DB_NAME . ';charset=utf8mb4';
        try {
            $pdo = new PDO($dsn, DB_USER, DB_PASS, [
                PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES   => false,
            ]);
        } catch (PDOException $e) {
            error_log('iGiya database: ' . $e->getMessage());
            // Say which XAMPP step is missing (no passwords or paths are shown).
            $code = (int)($e->errorInfo[1] ?? 0);
            $msg = $e->getMessage();
            if ($code === 1049 || stripos($msg, 'Unknown database') !== false) {
                $why = 'The igiya database does not exist yet. Open http://localhost/phpmyadmin → Import → choose backend/database/igiya.sql → Go.';
            } elseif ($code === 1045 || stripos($msg, 'Access denied') !== false) {
                $why = 'MySQL refused the user/password. Put your MySQL root password in DB_PASS in htdocs/igiya/api/config.php.';
            } elseif ($code === 2002 || stripos($msg, 'refused') !== false || stripos($msg, 'No connection') !== false) {
                $why = 'MySQL is not running. Press Start next to MySQL in the XAMPP Control Panel'
                     . ' (if XAMPP shows MySQL on port 3307, set DB_PORT = 3307 in config.php).';
            } elseif (stripos($msg, 'could not find driver') !== false) {
                $why = 'PHP has no MySQL driver. In C:\\xampp\\php\\php.ini remove the ; before extension=pdo_mysql, then restart Apache.';
            } else {
                $why = 'Cannot connect to the database. Is MySQL running in XAMPP and was igiya.sql imported?';
            }
            respond(['ok' => false, 'code' => 'database', 'error' => $why], 500);
        }
    }
    return $pdo;
}

function respond(array $data, int $status = 200): void {
    http_response_code($status);
    $data += ['server_version' => IGIYA_SERVER_VERSION]; // the app checks it (see IGIYA_SERVER_VERSION)
    echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}

function fail(string $message, int $status = 400): void {
    respond(['ok' => false, 'error' => $message], $status);
}

// Reads JSON body (from fetch) or normal form fields.
function input(): array {
    $raw = file_get_contents('php://input');
    $json = $raw ? json_decode($raw, true) : null;
    return is_array($json) ? $json : $_POST;
}

function require_method(string $method): void {
    if (($_SERVER['REQUEST_METHOD'] ?? '') !== $method) fail("Use $method for this endpoint.", 405);
}

function int_param($value, string $name): int {
    if (!is_numeric($value) || (int)$value <= 0) fail("Missing or invalid $name.");
    return (int)$value;
}

// ---------------------------------------------------------------------------
// Admin Dashboard tables. Created automatically the first time they are
// needed, so an older igiya database works without re-importing igiya.sql.
// ---------------------------------------------------------------------------
function ensure_admin_schema(PDO $pdo): void {
    static $done = false;
    if ($done) return;
    $done = true;
    $pdo->exec('CREATE TABLE IF NOT EXISTS admins (
        admin_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        label         VARCHAR(60)  NOT NULL,
        passkey_hash  VARCHAR(255) NULL,
        created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY uq_admin_label (label)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    $pdo->exec('CREATE TABLE IF NOT EXISTS admin_sessions (
        token_hash   CHAR(64) PRIMARY KEY,
        admin_label  VARCHAR(60) NOT NULL,
        created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        expires_at   DATETIME NOT NULL,
        KEY idx_admin_sessions_exp (expires_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    $pdo->exec("CREATE TABLE IF NOT EXISTS login_attempts (
        attempt_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        ip           VARCHAR(45) NOT NULL,
        kind         ENUM('login','admin_fail') NOT NULL,
        created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY idx_attempts (ip, kind, created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    $pdo->exec('CREATE TABLE IF NOT EXISTS admin_log (
        log_id       INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        admin_label  VARCHAR(60)  NOT NULL,
        action       VARCHAR(40)  NOT NULL,
        details      VARCHAR(255) NULL,
        ip           VARCHAR(45)  NULL,
        created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY idx_admin_log_time (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    // AI pronunciation scores (Say It! with Meta MMS). Recordings are never stored.
    $pdo->exec('CREATE TABLE IF NOT EXISTS pronunciation_scores (
        score_id     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        student_id   INT UNSIGNED NOT NULL,
        word_id      INT UNSIGNED NOT NULL,
        heard        VARCHAR(100) NULL,
        score        TINYINT UNSIGNED NOT NULL,
        created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY idx_pron_student (student_id, word_id),
        CONSTRAINT fk_pron_student FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE,
        CONSTRAINT fk_pron_word FOREIGN KEY (word_id) REFERENCES words(word_id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    // One-time tickets for downloading teacher reports (CSV) in the browser.
    $pdo->exec('CREATE TABLE IF NOT EXISTS export_tickets (
        ticket_hash  CHAR(64) PRIMARY KEY,
        admin_label  VARCHAR(60) NOT NULL,
        kind         VARCHAR(20) NOT NULL,
        student_id   INT UNSIGNED NULL,
        expires_at   DATETIME NOT NULL
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    // Class rules set by teachers (locked levels on/off, quiz pass rate).
    $pdo->exec('CREATE TABLE IF NOT EXISTS app_settings (
        name         VARCHAR(40) PRIMARY KEY,
        value        VARCHAR(255) NOT NULL,
        updated_by   VARCHAR(60) NULL,
        updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    // Daily / weekly quest sets a student finished (all quests of that day or week done).
    $pdo->exec("CREATE TABLE IF NOT EXISTS quest_completions (
        student_id    INT UNSIGNED NOT NULL,
        period        ENUM('daily','weekly') NOT NULL,
        period_start  DATE NOT NULL,
        completed_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (student_id, period, period_start),
        CONSTRAINT fk_quest_student FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    // Voice check (calibration): what Giya AI / the tablet heard and whether the word was
    // really said right (the teacher's judgement). Used to suggest the pass scores.
    $pdo->exec("CREATE TABLE IF NOT EXISTS voice_tests (
        test_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        engine       ENUM('ai','device') NOT NULL,
        word_id      INT UNSIGNED NOT NULL,
        heard        VARCHAR(100) NULL,
        score        TINYINT UNSIGNED NOT NULL,
        said_right   TINYINT(1) NOT NULL,
        speaker      VARCHAR(20) NULL,
        tester       VARCHAR(60) NOT NULL,
        created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY idx_voice_tests (engine, created_at),
        CONSTRAINT fk_voice_word FOREIGN KEY (word_id) REFERENCES words(word_id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    // Smart Review answers are saved as activity "review".
    $type = (string)($pdo->query("SHOW COLUMNS FROM activity_results LIKE 'activity'")->fetch()['Type'] ?? '');
    // … and the newer games: Memory Match, Animal Sounds, Yes or No.
    // … the Word Map: "map" = one question of a level, "map_done" = a finished level ("L12 S3").
    if ($type !== '' && strpos($type, "'map_done'") === false) {
        $pdo->exec("ALTER TABLE activity_results MODIFY activity
                    ENUM('learn_words','listen_find','say_it','build_word','quiz','review',
                         'memory_match','animal_sounds','yes_no','map','map_done') NOT NULL");
    }
    // Bigger word list: lessons grouped by category, stress and "say it like" for each word.
    if (!$pdo->query("SHOW COLUMNS FROM topics LIKE 'category'")->fetchAll()) {
        $pdo->exec('ALTER TABLE topics ADD COLUMN category VARCHAR(40) NULL AFTER name,
                    ADD COLUMN lesson SMALLINT UNSIGNED NULL AFTER category,
                    MODIFY sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0');
        $pdo->exec('UPDATE topics SET category = name, lesson = 1 WHERE category IS NULL');
    }
    if (!$pdo->query("SHOW COLUMNS FROM words LIKE 'stress'")->fetchAll()) {
        $pdo->exec('ALTER TABLE words ADD COLUMN stress TINYINT UNSIGNED NULL AFTER syllables,
                    ADD COLUMN say_as VARCHAR(120) NULL AFTER stress');
    }
    // Native-speaker recordings made in Voice check: how long each is (for the speaker's pace).
    if (!$pdo->query("SHOW COLUMNS FROM words LIKE 'recording_ms'")->fetchAll()) {
        $pdo->exec('ALTER TABLE words ADD COLUMN recording_ms INT UNSIGNED NULL');
    }
    // An example sentence for each word (Teacher Dashboard → Words), shown under the word card.
    if (!$pdo->query("SHOW COLUMNS FROM words LIKE 'example_pag'")->fetchAll()) {
        $pdo->exec('ALTER TABLE words ADD COLUMN example_pag VARCHAR(200) NULL, ADD COLUMN example_en VARCHAR(200) NULL');
    }
    // Each learner's own avatar (JSON).
    if (!$pdo->query("SHOW COLUMNS FROM students LIKE 'avatar'")->fetchAll()) {
        $pdo->exec('ALTER TABLE students ADD COLUMN avatar VARCHAR(400) NULL');
    }
    // The app's outbox sends each answer with a client_ref, so a repeated send is saved only once.
    if (!$pdo->query("SHOW COLUMNS FROM activity_results LIKE 'client_ref'")->fetchAll()) {
        $pdo->exec('ALTER TABLE activity_results ADD COLUMN client_ref VARCHAR(60) NULL,
                    ADD UNIQUE KEY uq_results_client_ref (student_id, client_ref)');
    }
    if (!$pdo->query("SHOW COLUMNS FROM admins LIKE 'passkey_hash'")->fetchAll()) {
        $pdo->exec('ALTER TABLE admins ADD COLUMN passkey_hash VARCHAR(255) NULL AFTER label');
    }
    if ($pdo->query("SHOW COLUMNS FROM admins LIKE 'nickname_hash'")->fetchAll()) {
        $pdo->exec('ALTER TABLE admins MODIFY nickname_hash VARCHAR(255) NULL'); // old column, no longer used
    }
    if (!$pdo->query("SHOW COLUMNS FROM students LIKE 'last_seen'")->fetchAll()) {
        $pdo->exec('ALTER TABLE students ADD COLUMN last_seen DATETIME NULL AFTER last_login, ADD KEY idx_students_seen (last_seen)');
    }
    if (!$pdo->query("SHOW COLUMNS FROM student_progress LIKE 'last_seen'")->fetchAll()) {
        $pdo->exec("CREATE OR REPLACE VIEW student_progress AS
            SELECT s.student_id, s.full_name, s.last_seen,
              COUNT(DISTINCT CASE WHEN r.activity = 'learn_words' THEN r.word_id END) AS words_seen,
              COUNT(DISTINCT CASE WHEN r.is_correct = 1           THEN r.word_id END) AS words_mastered,
              SUM(r.activity = 'listen_find' AND r.is_correct = 1) AS listen_find_correct,
              SUM(r.activity = 'say_it'      AND r.is_correct = 1) AS say_it_correct,
              SUM(r.activity = 'build_word'  AND r.is_correct = 1) AS build_word_correct,
              SUM(r.activity = 'quiz'        AND r.is_correct = 1) AS quiz_correct,
              SUM(r.activity = 'quiz')                             AS quiz_answered,
              MAX(r.created_at)                                    AS last_activity
            FROM students s
            LEFT JOIN activity_results r ON r.student_id = s.student_id
            GROUP BY s.student_id, s.full_name, s.last_seen");
    }
}

// ---------------------------------------------------------------------------
// Names and teacher logins
// ---------------------------------------------------------------------------

/** Trims and collapses spaces: "  Juan   Cruz " -> "Juan Cruz". */
function clean_name(string $name): string {
    return trim(preg_replace('/\s+/u', ' ', $name));
}

/** Lower-case form used to compare names (case and spacing don't matter). */
function nickname_key(string $name): string {
    return mb_strtolower(clean_name($name));
}

/**
 * If $name is a teacher name, returns ['label' => shown name, 'hash' => passkey hash or null,
 * 'built_in' => true for the teacher in config.php]. Otherwise null.
 * Checked on every Start page login, so a teacher name can never become a student.
 */
function find_teacher(PDO $pdo, string $name): ?array {
    $key = nickname_key($name);
    if ($key === '') return null;
    ensure_admin_schema($pdo);
    if (ADMIN_NAME !== '' && hash_equals(nickname_key(ADMIN_NAME), $key)) {
        return ['label' => clean_name(ADMIN_NAME), 'hash' => null, 'built_in' => true];
    }
    $stmt = $pdo->prepare('SELECT label, passkey_hash FROM admins WHERE label = ?'); // case-insensitive collation
    $stmt->execute([clean_name($name)]);
    $row = $stmt->fetch();
    return $row ? ['label' => $row['label'], 'hash' => $row['passkey_hash'], 'built_in' => false] : null;
}

/** True when $passkey is this teacher's secret key. */
function check_passkey(array $teacher, string $passkey): bool {
    if ($teacher['built_in']) {
        return mb_strlen(ADMIN_PASSKEY) >= PASSKEY_MIN_LENGTH && hash_equals(ADMIN_PASSKEY, $passkey);
    }
    return !empty($teacher['hash']) && password_verify($passkey, $teacher['hash']);
}

/** Creates a dashboard session and returns the token the app must send back. */
function create_admin_session(PDO $pdo, string $label): string {
    $pdo->exec('DELETE FROM admin_sessions WHERE expires_at < NOW()');
    $token = bin2hex(random_bytes(32));
    $stmt = $pdo->prepare('INSERT INTO admin_sessions (token_hash, admin_label, expires_at)
                           VALUES (?, ?, DATE_ADD(NOW(), INTERVAL ? MINUTE))');
    $stmt->execute([hash('sha256', $token), $label, ADMIN_IDLE_MINUTES]);
    admin_log($pdo, $label, 'open_dashboard', null);
    return $token;
}

/** Valid admin label for a token, or null. Each use keeps the session open for another
 *  ADMIN_IDLE_MINUTES, but never longer than ADMIN_SESSION_HOURS after it was opened. */
function admin_label_for_token(PDO $pdo, string $token): ?string {
    if (!preg_match('/^[a-f0-9]{64}$/', $token)) return null;
    ensure_admin_schema($pdo);
    $hash = hash('sha256', $token);
    $stmt = $pdo->prepare('SELECT admin_label FROM admin_sessions
                            WHERE token_hash = ? AND expires_at > NOW()
                              AND created_at > DATE_SUB(NOW(), INTERVAL ? HOUR)');
    $stmt->execute([$hash, ADMIN_SESSION_HOURS]);
    $label = $stmt->fetchColumn();
    if ($label === false) return null;
    $pdo->prepare('UPDATE admin_sessions
                      SET expires_at = LEAST(DATE_ADD(created_at, INTERVAL ? HOUR), DATE_ADD(NOW(), INTERVAL ? MINUTE))
                    WHERE token_hash = ?')->execute([ADMIN_SESSION_HOURS, ADMIN_IDLE_MINUTES, $hash]);
    return (string)$label;
}

/** Stops the request unless it carries a valid admin token (header X-Admin-Token). */
function require_admin(PDO $pdo): string {
    $token = $_SERVER['HTTP_X_ADMIN_TOKEN'] ?? '';
    if ($token === '') respond(['ok' => false, 'code' => 'admin_only', 'error' => 'Teachers only. Type your teacher name and secret key on the Start page.'], 401);
    $label = admin_label_for_token($pdo, (string)$token);
    if ($label === null) respond(['ok' => false, 'code' => 'admin_only', 'error' => 'The dashboard closed (not used for a while). Log in again with your teacher name and secret key.'], 401);
    return $label;
}

/** Marks a student as active right now (for "online now" in the dashboard). */
function touch_student(PDO $pdo, int $studentId): void {
    ensure_admin_schema($pdo);
    $pdo->prepare('UPDATE students SET last_seen = NOW() WHERE student_id = ?')->execute([$studentId]);
}

/** Label of the admin when the request carries a valid admin token, otherwise null (never stops the request). */
function admin_from_request(PDO $pdo): ?string {
    return admin_label_for_token($pdo, (string)($_SERVER['HTTP_X_ADMIN_TOKEN'] ?? ''));
}

// ---------------------------------------------------------------------------
// Security: activity log, login limits
// ---------------------------------------------------------------------------

/**
 * True when the request came through a tunnel or proxy on this computer (Cloudflare Tunnel, ngrok …): it arrives
 * from 127.0.0.1 but the person is somewhere on the internet. Such requests are never treated as "the XAMPP
 * computer itself" (see is_teacher()).
 */
function request_is_proxied(): bool {
    foreach (['HTTP_CF_CONNECTING_IP', 'HTTP_X_FORWARDED_FOR', 'HTTP_CF_RAY', 'HTTP_X_REAL_IP', 'HTTP_FORWARDED'] as $h) {
        if (!empty($_SERVER[$h])) return true;
    }
    return false;
}

/** The address of the person (behind a tunnel on this computer: the address the tunnel reports). */
function client_ip(): string {
    $ip = (string)($_SERVER['REMOTE_ADDR'] ?? '');
    if (($ip === '127.0.0.1' || $ip === '::1') && request_is_proxied()) {
        $fwd = (string)($_SERVER['HTTP_CF_CONNECTING_IP'] ?? explode(',', (string)($_SERVER['HTTP_X_FORWARDED_FOR'] ?? ''))[0]);
        if (filter_var(trim($fwd), FILTER_VALIDATE_IP)) $ip = trim($fwd);
    }
    return substr($ip, 0, 45);
}

/** Records what an admin did (shown in the dashboard's Activity log). */
function admin_log(PDO $pdo, string $label, string $action, ?string $details): void {
    ensure_admin_schema($pdo);
    $pdo->prepare('INSERT INTO admin_log (admin_label, action, details, ip) VALUES (?, ?, ?, ?)')
        ->execute([$label, $action, $details === null ? null : mb_substr($details, 0, 255), client_ip()]);
}

/** How many attempts of this kind this device made in the last $minutes. */
function recent_attempts(PDO $pdo, string $kind, int $minutes): int {
    $stmt = $pdo->prepare('SELECT COUNT(*) FROM login_attempts WHERE ip = ? AND kind = ? AND created_at > DATE_SUB(NOW(), INTERVAL ? MINUTE)');
    $stmt->execute([client_ip(), $kind, $minutes]);
    return (int)$stmt->fetchColumn();
}

function record_attempt(PDO $pdo, string $kind): void {
    $pdo->prepare('INSERT INTO login_attempts (ip, kind) VALUES (?, ?)')->execute([client_ip(), $kind]);
    if (random_int(1, 50) === 1) $pdo->exec('DELETE FROM login_attempts WHERE created_at < DATE_SUB(NOW(), INTERVAL 1 DAY)');
}

/** Too many logins from one device in a minute → wait. Stops automated guessing. */
function limit_logins(PDO $pdo): void {
    ensure_admin_schema($pdo);
    if (recent_attempts($pdo, 'login', 1) >= MAX_LOGINS_PER_MINUTE) {
        respond(['ok' => false, 'code' => 'too_many', 'error' => 'Too many tries. Please wait a minute and try again.'], 429);
    }
    record_attempt($pdo, 'login');
}

/** True when this device typed too many wrong teacher secret keys recently. */
function admin_locked(PDO $pdo): bool {
    return recent_attempts($pdo, 'admin_fail', LOCK_MINUTES) >= MAX_ADMIN_TRIES;
}

// ---------------------------------------------------------------------------
// Avatars: each learner designs their own (Home → tap the avatar).
// Stored as JSON: {"skin": "s3", "hair": "curly", "hair_color": "black", "eyes": "happy", "mouth": "smile",
//                  "shirt": "teal", "hat": "crown", "item": "glasses", "bg": "sky", "frame": "gold"}.
// The app knows the choices; the server only keeps short, safe values.
// ---------------------------------------------------------------------------
const AVATAR_KEYS = ['skin', 'hair', 'hair_color', 'eyes', 'mouth', 'shirt', 'hat', 'item', 'bg', 'frame'];

function avatar_clean($value): ?array {
    if (!is_array($value)) return null;
    $out = [];
    foreach (AVATAR_KEYS as $k) {
        if (isset($value[$k]) && is_string($value[$k]) && preg_match('/^[a-z0-9_]{1,20}$/', $value[$k])) $out[$k] = $value[$k];
    }
    return $out ?: null;
}

function avatar_decode(?string $json): ?array {
    if ($json === null || $json === '') return null;
    return avatar_clean(json_decode($json, true));
}

