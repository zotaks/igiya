<?php
// GET /igiya/api/library.php   How many words iGiya has (no login needed: numbers only, never the words).
//   in_lessons          words in the lessons (what learners study)
//   with_native_voice   of those, words with a native speaker's recording
//   bank_waiting        word-bank words still waiting for a native speaker's recording (not in the lessons)
//   bank_recorded       word-bank words recorded, waiting for a teacher to add them to the lessons
// Every number is counted from the database at the moment of the request.
require_once __DIR__ . '/word_bank_lib.php';
require_method('GET');
respond(['ok' => true] + library_counts(db()));
