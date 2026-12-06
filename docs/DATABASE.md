# iGiya database

![Entity diagram](diagrams/entity-diagram.png)

| Table | Purpose | Key columns |
|---|---|---|
| `students` | One row per learner (with their `avatar` as JSON). Name-only login, no passwords. A name is linked to one tablet. | `student_id`, `full_name` (unique), `created_at`, `last_login`, `last_seen` (for "online now"), `device_id` (linked tablet), `token_hash` (SHA-256 of the login token), `device_linked_at` |
| `topics` | Lessons of about 10 words, e.g. "Animals 2" (117 lessons in 19 categories) | `topic_id`, `name`, `category`, `lesson`, `sort_order` |
| `words` | One Pangasinan word (1,095; sources in `docs/WORD_LIST.md`) | `word_id`, `topic_id`, `pangasinan`, `syllables` (`ba-to`), `stress` (1 = first syllable), `say_as` (how the voice reads it), `english`, `picture`, `color_hex`, `image_file`, `audio_file`, `source` |
| `activity_results` | Every saved answer (activity includes `review` for Smart Review) | `student_id`, `word_id`, `activity`, `is_correct`, `difficulty`, `answer_given`, `session_code`, `created_at`, `client_ref` (from the app's outbox; unique per student, so a repeated send is saved once) |
| `admins` | Teachers added from the dashboard | `admin_id`, `label` (teacher name), `passkey_hash` (only a hash of the secret key), `created_at` |
| `admin_sessions` | Open dashboards | `token_hash` (SHA-256 of the token), `admin_label`, `expires_at` |
| `pronunciation_scores` | Meta MMS pronunciation scores from Say It! (no recordings are kept) | `student_id`, `word_id`, `heard`, `score` (0–100), `created_at` |
| `export_tickets` | One-time links for teacher report downloads | `ticket_hash`, `admin_label`, `kind`, `student_id`, `expires_at` |
| `app_settings` | Class rules and voice settings set in the Teacher Dashboard → Levels & quests and Voice check (empty = `config.php` defaults) | `name` (`lock_levels`, `pass_rate`, `ai_pass_score`, `device_match`, `voice_speed`, `slow_speed`, `voice_version`, `voice_seed_<word>`), `value`, `updated_by`, `updated_at` |
| `quest_completions` | Days / weeks a student finished all 3 quests (for quest badges and the streak) | `student_id`, `period` (`daily` / `weekly`), `period_start` (the day, or the Monday), `completed_at` |
| `voice_tests` | Voice check listening tests: what Giya AI or the tablet recognizer heard and scored, and whether the teacher says it was really said right (for the pass scores and the accuracy study) | `engine` (`ai` / `device`), `word_id`, `heard`, `score`, `said_right`, `speaker` (child / adult), `tester`, `created_at` |
| `admin_log` | Activity log: every admin change | `admin_label`, `action`, `details`, `ip`, `created_at` |
| `login_attempts` | Logins and wrong secret keys per device, for the lock-out | `ip`, `kind` (`login` / `admin_fail`), `created_at` |
| `student_progress` (view) | Totals per student | words seen and learned, correct answers per activity, quiz totals, last activity, `last_seen` |

Relationships:

- One **topic** contains many **words**.
- One **student** records many **activity results**.
- Each **activity result** is for one **word**.
- One **student** has many **pronunciation scores** (each for one word) and many **quest completions**.
- One **word** has many **voice tests** (Voice check).
- Locked levels and quests are worked out from `activity_results` and `app_settings` (see `docs/API.md`).

Teachers don't have student accounts. A teacher opens the **Teacher Dashboard** by typing their teacher name on the
Start page and then their secret key. The main teacher is in `api/config.php`; the `admins` table holds the others. The admin
tables have no foreign keys to the student tables.

**Already imported an older `igiya.sql`?** The API adds the new columns and tables by itself, or run
`database/upgrade_admin_dashboard.sql`. Both keep every student and answer.

![System architecture](diagrams/system-architecture.png)
