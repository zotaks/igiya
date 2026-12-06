# iGiya API

The base URL is `http://<server>/igiya/api`. Every response is JSON with `"ok": true` or
`"ok": false, "error": "…"`, plus `"server_version"` (`IGIYA_SERVER_VERSION` in `db.php`). The app refuses a server
older than `AppConfig.minServerVersion` with "The iGiya server in XAMPP is older than this app". Every query uses prepared statements.

| Method | Endpoint | Body / query | Returns |
|---|---|---|---|
| POST | `guest.php` | `{"device_id": "tab-…", "nickname": "Ana", "experience": "new\|some\|fluent"}` | Learners' guest profile (no login, v17): the device's profile is made on first use and given back every time (a new `token` each time); sent again it changes the nickname or the level. A nickname another learner has gets a letter ("Ana B"). Same answer shape as `login.php`, with `student.experience` |
| POST | `login.php` | `{"name": "Juan Dela Cruz", "device_id": "tab-…"}`; the app's "I'm a teacher" button adds `"teacher_only": true` (a learner name is then refused with `"code":"not_teacher"` instead of making a student) | `student {student_id, full_name}`, `new_student`, `last_login`, `token` (older apps) |
| POST | `shop.php` 🔑 | `{"student_id":1, "token":"…", "item":"shirt:red"}` | avatar shop: `coins` left and `owned` items; HTTP 402 `"code":"not_enough_coins"`. Items and prices: `SHOP_ITEMS` in `game_lib.php` |
| GET | `leaderboard.php` 🔑 | `?student_id=1` | this week's class ranking by XP: `top [{rank, name, avatar, xp, me}]`, `me`, `players`, `week_starts` |
| GET | `topics.php` | none | `topics [{topic_id, name, category, lesson, sort_order, word_count}]` (lessons of ~10 words) |
| GET | `words.php` | `?topic_id=1`, `?random=5`, or none for all words | `words [{word_id, topic_id, pangasinan, syllables, syllable_list, stress, say_as, english, picture, color_hex, image_file, audio_file}]` (`stress`: stressed syllable, 1 = first; `say_as`: how the voice reads it) |
| POST | `save_result.php` 🔑 | `{"student_id":1, "token":"…", "word_id":18, "activity":"build_word", "is_correct":true, "answer_given":"ba-to", "session_code":"…", "difficulty":"easy"}` | `result_id`, `duplicate` (true when this `client_ref` was already saved), `quests_completed` (`["daily"]` / `["weekly"]` when this answer finished all of today's / this week's quests) |
| GET | `progress.php` 🔑 | `?student_id=1` + header `X-Igiya-Token` | `summary`, `rules`, `quests`, `topics`, `activities`, `quiz_levels`, `quiz_history`, `recent`, `mastered_words`, `badges`, `review`, `pronunciation`, `game {experience, xp, xp_week, coins, owned, streak {current, best, today}, map {"1": 3, …}}` |
| GET | `quests.php` 🔑 | `?student_id=1` | `quests` (see below), `badges` (the 4 quest badges), `rules {lock_levels, pass_rate}` |
| GET | `records.php` 👩‍🏫 | none, or `?student_id=1` | every student's totals (with `tablet_linked`), or one student's last 100 answers |
| POST | `release_device.php` 👩‍🏫 | `{"student_id":1}` | unlinks the learner's tablet (progress is kept) |
| GET | `ai.php?action=status` | none | is the Meta MMS AI service running: `running`, `tts`, `asr` (`ready`/`loading`/`error`/`off`), `saved_voices` |
| GET | `ai.php?action=tts` | `&word_id=12` or `&text=maong` (only words and `AI_PHRASES`), `&slow=1` | Pangasinan voice, `audio/wav` (saved in `igiya/audio/mms/`) |
| POST | `ai.php?action=calibrate` (admin) | `&word_id=18`, header `X-Admin-Token`, body: a test recording (WAV) | Voice check: `heard`, `score`, `passed`, `confidence`, `level_db`, `seconds`; nothing is saved |
| POST | `ai.php?action=score` 🔑 | `&student_id=1&word_id=18`, body: the recording (WAV) | `heard`, `score` (0–100), `passed`; saved in `pronunciation_scores`. HTTP 503 `"code":"ai_offline"` when the AI service is off |
| GET | `review.php` 🔑 | `?student_id=1` | Smart Review: `words [{word_id, pangasinan, english, reason, need}]` |
| GET | `export.php` | `?ticket=…` (from `admin.php` `export_ticket`) | CSV report (class or one student) |
| POST | `avatar.php` 🔑 | `{"student_id":1, "token":"…", "avatar":{"skin":"s3","hair":"curly","hair_color":"black","eyes":"happy","mouth":"smile","shirt":"teal","hat":"none","item":"none","bg":"sky","frame":"none"}}` | saves the learner's avatar (unknown keys are dropped); login and progress return it |
| GET | `version.php` | none | `server_version` (the app needs 20261108 or newer), `php`, `database`, `missing_files`; open it in a browser to check the copy in XAMPP |
| POST | `ping.php` 🔑 | `{"student_id":1}` | sent about once a minute while the app is open ("online now") |

🔑 needs the learner's login token. 👩‍🏫 teacher only: works on the XAMPP computer (localhost), or from another
computer that sends header `X-Igiya-Teacher-Key` equal to `TEACHER_KEY` in `api/config.php`, or with an Admin
Dashboard token (header `X-Admin-Token`).

**Teacher login (two steps):**
1. `login.php` checks for a teacher name first (`ADMIN_NAME` in `api/config.php`, or a teacher in `admins`; capitals
   and spaces don't matter). Instead of logging in a student it answers
   `{"ok":true, "role":"teacher", "needs_passkey":true, "teacher":{"name":"…"}}`.
2. The app asks for the secret key and sends `POST teacher_login.php {"name":"…","passkey":"…"}`. The right key
   answers `{"ok":true, "role":"admin", "admin":{"label":"…"}, "token":"…"}`; a wrong one answers HTTP 401
   `"code":"wrong_passkey"` with `tries_left`.

Student logins answer `"role":"student"`.

## Word Map, streaks, XP, coins (`game_lib.php`)

Everything is counted from `activity_results`, so answers saved offline count too:

- **Word Map:** each question of a level is saved as activity `map`; a finished level as `map_done` with
  `answer_given` `"L<level> S<stars>"` (stars 1–3, `is_correct` false, so it never counts as an answer).
- **XP:** 10 for every right answer (not word cards) + 5 for every star of a finished level.
- **Coins:** 5 per star, 10 per finished daily quest set, 30 per weekly set, minus what was bought (`students.shop_items`).
- **Streak:** days in a row with at least one answer, up to today (or yesterday while today has none yet). Badges at
  7, 14, 30 and 100 days (3 days is "On fire"), plus `map10` and `map_stars`.
- **Hearts** live on the device only (5, one back every 10 minutes, one back for every 2 right answers outside the map).

## Admin Dashboard: `admin.php`

Every request needs the header `X-Admin-Token: <token>`. Without a valid token the answer is HTTP 401 with
`"code":"admin_only"`. Tokens last 12 hours (`ADMIN_SESSION_HOURS`) and end at logout.

| Method | Action | Body / query | What it does |
|---|---|---|---|
| GET | `overview` | `?action=overview` | `rules`, `stats` (students, online now, active today, answers and quizzes today, `daily_quests_done`), every student with progress, stars, `online`, `seconds_since_seen`, `tablet_linked`, and the 20 latest answers |
| GET | `student` | `?action=student&student_id=1` | full progress report (with tablet link) plus the last 100 answers |
| POST | `rename_student` | `{student_id, name}` | letters and spaces only, must be unique |
| POST | `release_device` | `{student_id}` | unlinks the tablet (progress kept) |
| POST | `reset_progress` | `{student_id}` | deletes the student's saved answers, pronunciation scores and finished quests |
| POST | `delete_student` | `{student_id}` | deletes the student and their answers |
| GET | `words` | `?action=words` | topics and every word, with how many times it was answered |
| POST | `add_word` / `update_word` | `{word_id?, topic_id, pangasinan, syllables, english, picture, color_hex}` | the syllables must spell the word (`ba-to` for `bato`) |
| POST | `delete_word` | `{word_id}` | also deletes the saved answers for that word |
| GET | `admins` | `?action=admins` | teacher names (secret keys are never sent back) |
| POST | `add_admin` | `{label, passkey}` | teacher name: letters and spaces, 2–40, not a student's name; key: 6–64 characters |
| POST | `change_passkey` | `{passkey}` | changes your own secret key (the config.php teacher changes it in config.php) |
| POST | `remove_admin` | `{admin_id}` | you can't remove yourself or the Main Admin from config.php |
| POST | `logout` | none | ends this token |
| GET | `log` | `?action=log` | activity log (last 150 admin changes), open dashboards, devices with wrong secret keys |
| POST | `sign_out_others` | none | closes every other open dashboard |
| GET | `voice_settings` | `?action=voice_settings` | Voice check: `voice` (pass scores, speeds, voice version), test `stats` per engine (accuracy, false accepts/rejects, suggested pass score, curve), latest tests, words |
| POST | `save_voice_settings` | `{ai_pass_score?, device_match?, voice_speed?, slow_speed?, voice_noise?, voice_rhythm?}` | saves only the values sent; a new speed deletes the saved voices (`voices_cleared`) and raises `voice_version` |
| POST | `save_voice_test` | `{engine: "ai"|"device", word_id, heard, score, said_right, speaker?}` | saves one listening test in `voice_tests`; answers the new `stats` |
| POST | `clear_voice_tests` | `{engine: "ai"|"device"|"all"}` | deletes listening tests |
| POST | `import_words` | `{rows: [{pangasinan, english, category?, syllables?, stress?, say_as?, picture?}]}` | up to 6000 rows; answers `added`, `skipped`, `lessons`, `errors` |
| POST | `save_pronunciation` | `{word_id, say_as, stress}` | "say it like" + stressed syllable; remakes that word's voice |
| POST | `remake_voice` | `{word_id?}` | deletes one word's saved voice (new take) or all of them |
| GET | `settings` | `?action=settings` | `rules {lock_levels, pass_rate, updated_by, updated_at}`, `quiz_questions`, the quest pools |
| POST | `save_settings` | `{lock_levels: true, pass_rate: 70}` | pass rate 50–100; saved in `app_settings`, logged as `save_settings` |
| POST | `export_ticket` | `{kind: "class"|"student", student_id?}` | `path` to `export.php?ticket=…`, works once for 2 minutes |

Every action that changes data must be sent with POST (HTTP 405 otherwise).

## Security limits

- `login.php`: at most `MAX_LOGINS_PER_MINUTE` (20) logins a minute per device → HTTP 429 `"code":"too_many"`.
- `teacher_login.php`: each wrong secret key is counted; after `MAX_ADMIN_TRIES` (5) in `LOCK_MINUTES` (15) the
  device gets HTTP 429 `"code":"locked"`, even for the right key.
- Admin tokens close after `ADMIN_IDLE_MINUTES` (30) without use and after `ADMIN_SESSION_HOURS` (12) at most.
- Every admin change is written to `admin_log`.

## Rules the server enforces

- **Names:** letters (any alphabet, including ñ and ë) and spaces only, 2 to 40 characters. A bad name returns
  HTTP 422 and `"invalid_characters": ["2", "@"]`. The app shows these in its red warning banner.
- **`activity`** must be one of `learn_words`, `listen_find`, `say_it`, `build_word` or `quiz`.
  `learn_words` (viewing a word card) is never graded.
- **`difficulty`** is only stored for quizzes and must be `easy`, `medium` or `hard`.
- Quiz answers from one run share a `session_code`, which is how the score per run is computed.

## One name = one tablet (privacy)

- The app makes a random **tablet id** once and sends it with every login. The first tablet that logs in with a
  name is **linked** to it. The same name (any capitals) on another tablet returns HTTP 409 with
  `"code": "name_in_use"`, so two learners with the same name never share or see each other's progress.
  The app tells the learner to add their last name or its first letter (e.g. “Ana R.”).
- Each login returns a new secret **token** (only its SHA-256 hash is stored). `save_result.php` and
  `progress.php` refuse requests without the right token (HTTP 401, `"code": "not_signed_in"`), so knowing a
  `student_id` is not enough to read or change someone's progress.
- On a shared tablet, a returning name gets a **“Welcome back, Ana! Is this you?”** check in the app.
- **Lost, broken or new tablet:** the teacher opens the Teacher Dashboard → Students, picks the learner
  and taps **Unlink tablet**. The old tablet is logged out; the next tablet that logs in with the name is linked.
- An older database gets the new `students` columns automatically on the first login
  (or run `backend/database/upgrade_admin_dashboard.sql`, which also adds the Admin Dashboard tables).

## Progress rules

- **Badges** (`student_report` → `badges`): `key, emoji, title, description, progress, goal, earned`.
- **Smart Review** need score: `2×wrong − right + 3 (last answer wrong) + 2 (AI pronunciation < 70) + 0.2×days since practice`.
- A word counts as **learned** once the student answers it correctly in any activity or quiz.
- **Stars** are the correct answers in the best run of each quiz level: up to 5 for Easy, 8 for Medium and 10 for Hard.
- **Days played** is the number of different days the student saved answers.

## Locked levels (`levels_lib.php`)

Class rules: `lock_levels` (default `DEFAULT_LOCK_LEVELS` = on) and `pass_rate` (default `DEFAULT_PASS_RATE` = 70),
changed in the Teacher Dashboard → **Levels & quests** (`app_settings`).

- **Quiz score** of a run = `round(100 × correct ÷ max(questions of the level, answers saved))`, so questions left
  when the time ran out count as wrong (`QUIZ_QUESTIONS`: easy 5, medium 8, hard 10).
- `quiz_levels[]` gets `best_percent`, `passed` (best ≥ pass rate), `questions`, `unlocked`, `needs`
  ("Easy" / "Medium"). Easy is always open; Medium needs Easy passed, Hard needs Medium passed.
- `topics[]` gets `seen` (word cards looked at), `finished` (all cards seen), `unlocked`, `needs` (topic name).
  The first topic is always open; the next opens when the one before is finished.
- A level or topic the student already played stays open. With `lock_levels` off everything is open.
- `summary` gets `levels_passed`, `topics_finished`, `topics_unlocked`.
- The app follows `unlocked`; the server does not refuse answers for a locked level (offline answers can arrive late).

## Quests (`levels_lib.php`)

`quests` = `{daily, weekly, daily_sets, weekly_sets, streak}`; `daily` / `weekly` =
`{starts, ends_in_seconds, done, quests: [{key, metric, emoji, title, progress, goal, done}]}`.

- 3 daily quests (today) and 3 weekly quests (Monday–Sunday). The first quest of each pool is always included;
  the other 2 are picked by `crc32(period start | student_id | quest key)`, so they differ per learner but stay
  the same all day/week.
- Daily pool: ✅ 10 right answers · 📖 5 word cards · 👂 5 Listen & Find · 🎤 3 Say It! · 🧩 3 Build the Word ·
  🔁 4 Smart Review · 📝 take a quiz (3+ answers).
- Weekly pool: 📅 play on 4 days · ✅ 60 right answers · 🏁 pass 2 quizzes · 🎤 15 Say It! · 📖 20 word cards
  (a card counts once a day) · 🔁 15 Smart Review · 🧩 12 Build the Word · 👂 20 Listen & Find.
- Everything is counted from `activity_results`, so answers sent later (offline) still count.
- When all 3 are done the set is saved once in `quest_completions`; `save_result.php` then answers
  `quests_completed`. `daily_sets` / `weekly_sets` count finished sets; `streak` counts days in a row (up to today,
  or yesterday if today isn't finished yet).
- Quest badges: 🎯 Quest starter (1 day), 🗓️ Quest hero (7 days), 🏅 Weekly champion (1 week), 👑 Quest legend (4 weeks).
  🎓 Level master = Easy, Medium and Hard passed.

## Saving answers (the app's outbox)

The app puts every answer in an outbox on the tablet first, then sends the outbox **in order, one answer at a
time**. `progress.php`, `quests.php` and `review.php` are only called after the outbox is empty (or the server
can't be reached), so they always include the newest answers. Each answer carries a `client_ref`; if a reply is
lost and the app sends the same answer again, `save_result.php` answers `"duplicate": true` and saves nothing
(unique key `student_id + client_ref`). Without Wi-Fi the answers stay in the outbox and are sent by the next
answer, the next screen that reads progress, or the once-a-minute heartbeat.

## Voice check (calibration)

See `docs/CALIBRATION.md`. Class settings in `app_settings`: `ai_pass_score` (Giya AI score that counts as right,
40–95), `device_match` (% the tablet recognizer must match, 50–95), `voice_speed` (0.6–1.4) and `slow_speed`
(0.5–0.9) for Giya's voice, `voice_version` (raised when voices are remade; the app adds it to voice URLs) and
`voice_seed_<word>` (a new take of one word). `progress.php` and `quests.php` send `ai_pass_score`,
`device_match` and `voice_version` in `rules`. Test-mode (`IGIYA_AI_FAKE=1`) beeps are never saved as voices.
