-- =====================================================================
-- iGiya: update a database you ALREADY imported, WITHOUT deleting the
-- students and their saved answers. Adds:
--   * one name = one tablet (device_id, token_hash, device_linked_at)
--   * Admin Dashboard (last_seen, admins, admin_sessions)
--   * Security (admin_log, login_attempts)
--   * AI features (pronunciation_scores, export_tickets, Smart Review activity)
--   * Levels & quests (app_settings, quest_completions)
--   * Voice check (voice_tests)
-- phpMyAdmin → SQL tab → paste this → Go   (safe to run more than once)
-- A fresh install only needs igiya.sql, which already has all of this.
-- The PHP API also adds these by itself the first time they are needed.
-- =====================================================================
SET NAMES utf8mb4;
USE igiya;

ALTER TABLE students ADD COLUMN IF NOT EXISTS last_seen        DATETIME    NULL AFTER last_login;
ALTER TABLE students ADD COLUMN IF NOT EXISTS device_id        VARCHAR(64) NULL AFTER last_seen;
ALTER TABLE students ADD COLUMN IF NOT EXISTS token_hash       CHAR(64)    NULL AFTER device_id;
ALTER TABLE students ADD COLUMN IF NOT EXISTS device_linked_at DATETIME    NULL AFTER token_hash;
ALTER TABLE students ADD INDEX  IF NOT EXISTS idx_students_seen (last_seen);

CREATE TABLE IF NOT EXISTS admins (
  admin_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  label         VARCHAR(60)  NOT NULL,
  passkey_hash  VARCHAR(255) NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_admin_label (label)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Teachers now log in with name + secret key (older versions used a nickname)
ALTER TABLE admins ADD COLUMN IF NOT EXISTS passkey_hash VARCHAR(255) NULL AFTER label;
ALTER TABLE admins MODIFY COLUMN IF EXISTS nickname_hash VARCHAR(255) NULL;

CREATE TABLE IF NOT EXISTS admin_sessions (
  token_hash   CHAR(64) PRIMARY KEY,
  admin_label  VARCHAR(60) NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expires_at   DATETIME NOT NULL,
  KEY idx_admin_sessions_exp (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Activity log: what each admin did in the dashboard (security)
CREATE TABLE IF NOT EXISTS admin_log (
  log_id       INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  admin_label  VARCHAR(60)  NOT NULL,
  action       VARCHAR(40)  NOT NULL,             -- e.g. reset_progress, delete_student
  details      VARCHAR(255) NULL,
  ip           VARCHAR(45)  NULL,                 -- which computer/tablet did it
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_admin_log_time (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Login attempts per device, used to slow down guessing (security)
CREATE TABLE IF NOT EXISTS login_attempts (
  attempt_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ip           VARCHAR(45) NOT NULL,
  kind         ENUM('login','admin_fail') NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_attempts (ip, kind, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- AI pronunciation scores from Say It! (Meta MMS). Recordings are never stored.
CREATE TABLE IF NOT EXISTS pronunciation_scores (
  score_id     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  student_id   INT UNSIGNED NOT NULL,
  word_id      INT UNSIGNED NOT NULL,
  heard        VARCHAR(100) NULL,                 -- what the AI heard
  score        TINYINT UNSIGNED NOT NULL,         -- 0-100
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_pron_student (student_id, word_id),
  CONSTRAINT fk_pron_student FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE,
  CONSTRAINT fk_pron_word FOREIGN KEY (word_id) REFERENCES words(word_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- One-time links for downloading teacher reports (CSV)
CREATE TABLE IF NOT EXISTS export_tickets (
  ticket_hash  CHAR(64) PRIMARY KEY,
  admin_label  VARCHAR(60) NOT NULL,
  kind         VARCHAR(20) NOT NULL,              -- class or student
  student_id   INT UNSIGNED NULL,
  expires_at   DATETIME NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Class rules set by teachers in the Teacher Dashboard → Levels & quests
--   lock_levels: '1' = levels/topics open in order, '0' = everything open
--   pass_rate:   % of a quiz that must be right to pass it (50-100)
CREATE TABLE IF NOT EXISTS app_settings (
  name         VARCHAR(40) PRIMARY KEY,
  value        VARCHAR(255) NOT NULL,
  updated_by   VARCHAR(60) NULL,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Daily / weekly quest sets a student finished (all 3 quests of that day or week)
CREATE TABLE IF NOT EXISTS quest_completions (
  student_id    INT UNSIGNED NOT NULL,
  period        ENUM('daily','weekly') NOT NULL,
  period_start  DATE NOT NULL,                     -- the day, or the Monday of the week
  completed_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (student_id, period, period_start),
  CONSTRAINT fk_quest_student FOREIGN KEY (student_id) REFERENCES students(student_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Voice check (calibration) tests: what Giya AI or the tablet heard, its score, and whether
-- the word was really said right (the teacher's judgement). Used to suggest pass scores.
CREATE TABLE IF NOT EXISTS voice_tests (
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
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- The app's outbox: each answer has a client_ref so a repeated send is saved only once
ALTER TABLE activity_results ADD COLUMN IF NOT EXISTS client_ref VARCHAR(60) NULL;
ALTER TABLE activity_results ADD UNIQUE KEY IF NOT EXISTS uq_results_client_ref (student_id, client_ref);

ALTER TABLE activity_results MODIFY activity
  ENUM('learn_words','listen_find','say_it','build_word','quiz','review') NOT NULL;

CREATE OR REPLACE VIEW student_progress AS
SELECT
  s.student_id,
  s.full_name,
  s.last_seen,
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
GROUP BY s.student_id, s.full_name, s.last_seen;
