-- iGiya 23 Nov 2026: pictures for two animal words so Animal Sounds can use them.
-- Only fills an EMPTY picture (a teacher's own picture is kept). Safe to run more than once.
SET NAMES utf8mb4;
UPDATE words SET picture = '🐱' WHERE word_id = 10423 AND pangasinan = 'koting' AND (picture IS NULL OR picture = '') AND (image_file IS NULL OR image_file = '');
UPDATE words SET picture = '🐝' WHERE word_id = 10322 AND pangasinan = 'akot'   AND (picture IS NULL OR picture = '') AND (image_file IS NULL OR image_file = '');
