# Update notes — review of 5–12 November 2026 (server 20261112, app 1.3.6)

## Sixteenth update (12 November 2026, server 20261112, app 1.3.6) — the speaker's recordings, a safer word list, dark mode

- **The native speaker's recordings are in iGiya** (from `iGiya_recordings_2026-11-08.zip`): 712 words and phrases are
  built into the app (`assets/audio/words/`, `assets/data/voice_overrides.json`, so they play even offline) and 473
  syllables plus the words are in `backend/igiya/audio/`. The first time the app reaches the updated server, every word
  without a recording gets hers (`audio/recordings_manifest.json`, words_lib.php `ensure_bundled_recordings`); a
  teacher's own recording is kept. Rebuild with `python tool/bundle_recordings.py <unzipped ZIP folder>`.
- **Wrong recordings removed:** a recording says the spelling the speaker saw. A word whose spelling changed after it
  was recorded no longer plays the old word (it was recorded as "tila la", now "onpatanir"; "kanen" vs "baaw").
  Editing a word's spelling in Teacher Dashboard → Words now removes its old recording too. Record those again.
- **Word list version 5/6 (child-safety review):** 30 words removed: insults and teasing words (e.g. "tanga", "emel",
  "bungis"), crude words or words that sound like crude Tagalog slang ("pokpok", "bolbol"), violence, weapons,
  gambling and crime ("bitay", "paltik", "bulang", "poslit"), and three broken dictionary entries. 19 meanings that
  were cut off in the source are fixed ("sawali" = woven bamboo wall panels …). The full list with reasons is in
  `tool/vocab_v5.py`; the server applies it by itself (`removals`, `fixes`).
- **Syllables rechecked for every word:** all 1,099 follow the syllable rule. Only b/p/k/d/t + w starts a syllable
  (ka-bwa-san); other consonants before w or y are split (ban-wa, wag-wag, pal-ya, bun-yag). Phrases keep their words
  apart: the syllable boxes of "maabig ya agew" are ma · a · big   ya   a · gew (before: "big ya a"). Teacher
  Dashboard → Words keeps the spaces of a phrase's syllables.
- **Pictures checked one by one:** 52 pictures that showed something else (a beetle for "louse", a cloud for
  "cotton", a bucket for "well", a house for "roof" …): 19 replaced, 33 taken away; a word without a fitting picture
  shows the word itself and is left out of the picture games. Phrases each have their own picture (two children:
  🧒🧒).
- **3D pictures instead of emoji:** the 119 pictures the words use are now lifelike 3D pictures, the same on every
  tablet (`assets/images/pictures`, Microsoft Fluent UI Emoji, MIT license; credit in Settings and `CREDITS.txt`).
  Each was checked against its word; pictures that were not clear were taken away (river, slippers, fog, "thank
  you"), and 22 words that had none got an exact one (cooked rice, peanuts, mushroom, toothbrush, chick, piglet,
  duck, crabs, rice plant, fan, spiderweb …): 137 pictures in all. Word list version 7 applies these picture changes
  on the server. **Your own photos:** put `aso.jpg`,
  `manok.png` … in `igiya/images/words/` (names like the recordings; see the README there);
  `docs/PICTURE_CHECKLIST.csv` lists every word with its file name. Order: a picture uploaded in Teacher Dashboard →
  Words, then a photo in that folder, then the 3D picture.
- **Lesson locks (Learn Words):** a lesson opens when the lesson before it in the same topic is finished: 75 % of its
  word cards seen (the class pass rate; Teacher Dashboard → Levels & quests). The first lesson of every topic is open;
  a lesson a learner already looked at stays open. Home → Phrases shows the phrases of the open lessons.
- **No two learners with the same name:** a nickname another learner already has is refused on the nickname page
  ("Another learner is already called …"), when renaming in Settings and in the Teacher Dashboard; capital letters
  don't count ("Ana" = "ana"). No more "Ana B". Learners who already share a name: rename one in Teacher Dashboard →
  Learners (open the learner → Rename).
- **Example sentences:** under the word card, the word used in a sentence: the one a teacher writes in Teacher
  Dashboard → Words (✍️ Example sentence), else an Everyday Phrase that has the word ("danom" → "makakainom ak lay
  danom"), with Listen and Practise. After each answer in the quizzes, Word Map levels, Listen & Find and Smart Review,
  the word is shown **in a sentence** too (an everyday phrase is its own sentence). iGiya never makes sentences up.
- **Pictures on answers:** in Word Map levels, meaning answers show their picture too (not on Pangasinan-word answers,
  where the picture would give the answer away).
- **Nothing hidden on the cards:** the word, syllables and meaning always show (no "Reveal word").
- **Yes or No made fair:** only words the native speaker recorded (Giya's word can always be heard; Listen & Find
  too), and the wrong word comes from another topic, so it never means nearly the same (before: "onla kami la" for
  the goodbye picture). The picture's word in a sentence shows as a help before answering.
- **Memory Match:** all cards show face up for 4 seconds first; a wrong pair stays open longer.
- **Every activity plays differently:** Smart Review now asks for the missing syllable ("a · ? " → so), so it no longer
  looks like the quizzes. Animal Sounds: a real animal sound, and each animal shows its Pangasinan name under its
  picture (only animals with a picture: dog, hen, rooster, crow, cat, bird, cricket, piglet).
- **Merged with your two patches** (*v7 Leaderboard, Reports & Pictures* and *Teacher Cooldown Reset*): Teacher
  Dashboard → Leaderboard (daily / weekly / monthly), the printable progress report with the ISUdD logo, word picture
  upload (Words → edit a word), the longer learner leaderboard, and `Reset Teacher Cooldown.bat` (project folder). The
  word counts show the real number of words. Learn Words shows the word again (no "Reveal word"), as asked.
- **Dark mode:** Settings → Screen → Look: ☀️ Light, 🌙 Dark or 📱 Device setting (follows the phone's or tablet's own light / dark mode). Pages, cards, text and soft colors
  change; buttons keep their colors. Fixed after the first try: Giya's speech bubbles and chat, the welcome pages,
  Giya's eyes, the Word of the day and avatar cards, and dark text on yellow buttons and chips.


## Fifteenth update (8 November 2026, server 20261109) — Recording Studio for a native speaker far away

- **Recording Studio** (`igiya/record/`): make a link on the teacher page (`record/teacher.html`, or Teacher
  Dashboard → Recording Studio) and send it to the native speaker. She opens it in Chrome or Safari, records each
  word, phrase and syllable (Record → Stop → listen → Save), and every recording is saved into iGiya at once
  (`igiya/audio/words`, `igiya/audio/syllables`), so the app plays it before any AI voice. Phrases first, then the
  lessons in Word Map order; syllables most-used first. The link only records; links expire and can be turned off.
- **Free hosting:** `docs/RECORDING_STUDIO.md`: InfinityFree (online copy for a few weeks, then "Download all
  recordings (ZIP)" → "Add recordings from a ZIP" on the school computer) or a Cloudflare Quick Tunnel to your own
  XAMPP (saves straight into it; phpMyAdmin protection step included).
- **Security:** requests through a tunnel (Cloudflare, ngrok) are no longer treated as "the XAMPP computer itself"
  (teacher-only pages, tools/); lock-outs use the visitor's real address behind a tunnel.
- **Words (version 4):** "masantos ya kabwasan" (good morning) and "onpatanir" (goodbye) corrected; 28 everyday
  phrases from J. S. Trinidad's *Learn Pangasinan Words* (Parents Abroad) in Everyday Phrases 1–4 (lessons 2–4 at the
  end of the Word Map, so saved stars keep their levels). Syllables: a consonant + w/y starts a syllable (ka-bwa-san).
- **Giya's voice:** words that start with a vowel ("aso") are also tried after a carrier word ("ya aso") and cut out at
  the first letter, so the first vowel isn't swallowed; the self-check keeps the clearest take (voice engine 5:
  saved AI voices are remade). Native recordings remain the accurate voice.
- **Welcome:** Giya introduces herself page by page (Next … Let's start) before the nickname, and "I'm ready!" after
  the level; a soft owl "hoo-hoo" plays with her messages (Click sound volume).

## Fourteenth update (8 November 2026, app 1.3.3) — Giya stays as a chatbot, Log out in Settings

- **Giya never leaves:** after her tips she stays on every learner screen, hovering small in a bottom corner
  (left at first). Learners can **drag her** to the other side or higher if she is in the way; iGiya remembers the
  spot. She waits behind dialogs and is not on the Welcome page or the Teacher Dashboard.
- **"Ask Giya" (tap her):** a small chat. Learners tap a place (🗺️ Word Map, 📖 Learn Words, 🧩 Activities,
  ❓ Quizzes, 🎤 Say It!, 💬 Phrases, 🎯 Quests, 🏆 Leaderboard, 📊 My Progress, 🧒 My avatar, ⚙️ Settings, 🏠 Home)
  and she takes them there, or type a question:
  - a word: "What is aso?" → "aso means dog 🐶" with **Listen** and **Say it**; "How do you say dog?" → aso;
  - their game: "What's my streak?", "How do I get coins?", "How many hearts?", "How do I get stars?";
  - "Take me to the quiz", "I want to play", "help", "hello", "salamat" …
  She answers from the app itself (no internet or AI service), so replies are instant and safe for children.
- Tips now end with **No more tips** (turns off tips and cheers; Giya stays to help). Settings → Me →
  **Giya's tips and cheers** turns them back on.
- **Log out** button in Settings → Me (asks first). The learner's nickname stays on "Who is learning today?", so
  they tap it to come back with all their stars.

## Thirteenth update (8 November 2026, app 1.3.2) — Giya flies everywhere, e-jeep loading, hidden teacher entry

- **Welcome page:** Giya flies in from the side with flapping wings, hovers, and her words type themselves for
  each step ("Hello! I'm Giya. What should I call you?" → "Nice to meet you, Ana! …").
- **Teacher entry hidden:** the "I'm a teacher" button is gone. Teachers **hold the iGiya logo for 3 seconds** →
  "For teachers" → Teacher Dashboard (teacher name, then secret key) or Server setup.
- **Giya the buddy:** after a tip she flies down to the bottom-left corner and stays there, small and hovering. In
  every game she says hello ("New game! You can do it, Ana!") and reacts to every answer: wrong → "Almost, Ana! Try
  it once more." / "Nice try! One more time."; right → "Maong! You got it!" / "Galing! Keep going!"; 3 in a row →
  "You're on fire! 🔥". Tap her for a cheer. Her bubbles never block a button; Settings → Me → Owl guide tips turns
  her off.
- **Loading animation:** instead of a spinning circle, Giya drives the iGiya e-jeep (wheels turning, road, trees
  and clouds passing, an electric spark) or dances sideways with music notes. The app opens with the e-jeep while
  the words load (about 2 seconds). Drawn in code; a still picture on basic tablets.

## Twelfth update (8 November 2026, app 1.3.1) — background music and button clicks

- **Background music:** two original, cheerful tracks made for iGiya (no copyright): "Giya's Garden" (calm and
  bouncy) on the Welcome page, Home and the menus, and "Word Map Hop" (a little brighter) on the Word Map. Quiet by
  design for young learners: Settings → Sounds → **Music** starts at 35 % and, even at 100 %, plays at half volume.
  The music goes quieter while Giya speaks, stops in Say It! (so the microphone hears only the child), on the Teacher
  Dashboard and when the app goes to the background. In a browser it starts with the first tap.
- **Button clicks everywhere:** a new soft bubble "pop" for every button, also dialog buttons, switches and links
  (one click, never two). Starting volumes are a little lower: Click 50 %, Game sound 70 %.
- Clicks, game sounds and music play together without cutting each other off (Android audio focus).

## Eleventh update (8 November 2026, app 1.3.0, server 20261108) — Word Map, no more name login, owl guide

- **No name login for learners:** the first time, Giya asks a **nickname** (letters only, no password) and **"How much
  Pangasinan do you know?"** (🌱 new · 🌿 some words · 🌳 I speak it at home). The app makes a guest profile for the
  device (`guest.php`); progress, quests and the Teacher Dashboard keep working. A shared tablet remembers its
  learners: **"Who is learning today?"** shows their nicknames, and **New learner** adds one. Nickname, level and the
  owl guide can be changed in Settings → Me. Teachers tap **I'm a teacher** (teacher name, then secret key).
- **Word Map (main game, like a candy game):** a winding, colorful path of levels from the bottom up, one per lesson
  (Everyday Phrases first), grouped in worlds (🐾 Animals, 🖐️ Body …). Each level: about 6–7 quick mixed questions
  (hear → picture, read → meaning, meaning → word, yes or no, build it with candy syllables), hearts, combos,
  +10 XP per right answer, and up to 3 stars (no mistakes 3★, 1–2 mistakes 2★). The level the learner's experience
  allows opens first (new: 1, some: 6, fluent: 16); fluent learners get 4 choices and no hints.
- **Giya the owl flies in as a guide:** she flies sideways onto the screen, hovers with flapping wings, and a message
  types itself next to her with the learner's nickname and what to do here (Home, Word Map, levels, finished levels,
  combos, the leaderboard). She never speaks. **Got it!** closes a tip (each shows once per learner), **Turn off
  guide** stops them; still on basic tablets (animations off).
- **Streaks like TikTok:** a 🔥 flame with the number of days in a row on Home and the Word Map, grey until today's
  first answer; then a flame pops in at the top ("🔥 5-day streak!"). Tap it for the streak badges (3, 7, 14, 30,
  100 days).
- **XP, coins, hearts, leaderboard, avatar shop:** XP for right answers and stars; coins for stars and quest sets
  buy new avatar colors (red, black, gold shirts; green, purple hair; ocean, peach, forest, galaxy backgrounds);
  hearts (5) for the Word Map come back every 10 minutes or with practice; a weekly **Leaderboard** (resets every
  Monday) with a podium.
- **Phrases:** a new Home card opens the Everyday Phrases lesson (maabig ya agew, masantos a kabuasan, komosta ka,
  salamat, tila la, onla kami la).
- **Quests:** 3 new Word Map quests (finish 1 or 3 levels today, 10 this week); "Go" opens the Word Map.
- **Teacher Dashboard:** each learner shows their level (🌱/🌿/🌳).
- **Server:** new `guest.php`, `shop.php`, `leaderboard.php`, `game_lib.php`; activities `map` and `map_done`;
  students get `experience` and `shop_items` columns by themselves. Copy the whole `backend/igiya` folder to
  htdocs: this app needs server 20261108.

## Tenth update (7 November 2026, app 1.2.0) — faster Say It!, new games, Word of the day

- **Say It!:** said right → stars, a burst of sparkles and the next word comes by itself (Next is only for the
  impatient). Said wrong → a big **Try again** button (Giya says the word once more) and **Skip**. The microphone
  stops by itself 0.7 s after the child finishes the word: no need to tap it again.
- **Faster recognition:** the second listening pass (the voice shifted lower for children) runs only when the
  first one is unsure (`IGIYA_SURE_ENOUGH`); the model is warmed up at start; `set IGIYA_QUANTIZE=1` makes
  recognition about twice as fast on a slow computer (8-bit, slightly less accurate).
- **Words Giya may say wrong:** Giya now remembers how well the speech recognizer heard her own voice of each word.
  Teacher Dashboard → Syllable voice → **Fix these words first** lists the unclear ones (e.g. aso, 41 %, heard
  "so") with their syllables, and **Next to record** starts with those syllables.
- **3 new games** (Activities): **Memory Match** (turn cards, find each picture and its word), **Animal Sounds**
  (a real animal sound, find the animal, Giya says its name), **Yes or No** (is Giya's word right for the picture?).
  They count in My Progress, the Teacher Dashboard, reports and 8 new quests.
- **Word of the day** on Home: a new picture word every day, with Listen and Say it.
- All new screens fit phones, tablets and computers (fit-to-screen, phone zoom).

## Ninth update (7 November 2026) — the syllable voice: every word said right

- **Another way for Giya to say words correctly:** a native speaker records each SYLLABLE of the word list once
  (Teacher Dashboard → **Syllable voice**; about 460 syllables for 1,095 words, most used first). Giya then builds
  every word from those real syllables, in the word list's order, with the stressed syllable longer, higher and a
  little louder, one smooth pitch line, at the class pace (Slow voice too), and "a … SO" for the syllable buttons.
- Order of voices: recording of the whole word → syllable voice (when all its syllables are recorded) → Giya AI →
  tablet voice. See `docs/SYLLABLE_VOICE.md` for how to record.
- New: `syllables_lib.php`, admin actions `syllables`, `save_syllable`, `delete_syllable`, setting
  `syllable_voice`, AI service `/syllable_voice` (`syllable_voice.py`, tests in `test_syllable_voice.py`).

## Eighth update (7 November 2026) — clearer voice, higher pass scores, many more quests

- **Why some words didn't sound right:** Meta's Pangasinan voice was trained on one man reading the Bible, and
  iGiya changed it a lot on top: it stretched every sound evenly to slow the word down, made the stressed syllable
  longer and louder, and then moved the pitch and formants for a woman's voice. Each step is small, but together they
  could blur a word. Also, when a new word took longer than 12 seconds to make, the tablet gave up and read the word
  with its own voice, which has no Pangasinan at all.
- **Now:** Giya tries up to 5 takes of each new word — iGiya's way and the model's own natural reading, with other
  seeds and longer first sounds — and LISTENS to each one in the final voice; the clearest one is kept. A slow word
  is slowed down mostly on its vowels (as people do with children) and never more than 2×. The woman's voice is
  milder (195 Hz, formants +10 %); if it still makes a word unclear, that word keeps Meta's own voice. The
  Pangasinan ë (andëkët) is kept when the voice knows it. The tablet waits up to 45 seconds for a new word. Saved
  voices are made again once (`VOICE_ENGINE = 4`). Run `pregenerate_audio.py --normal-only` once so every word is
  ready before class.
- **Pass scores a little above the usual 70:** Giya AI 75, quizzes 75; the tablet's own recognizer stays at 70
  (it has no Pangasinan). Three stars from 90. Teachers can still change them in the Teacher Dashboard.
- **Many more quests:** 4 daily and 4 weekly quests from 28 daily and 26 weekly ones (14 kinds: new words, words in
  a row, different words, different games, practice tries, perfect quiz …). No quest comes back within 3 days (weeks),
  at least half of the kinds change every day, and classmates get different ones.

## Seventh update (7 November 2026, AI service) — Giya checks her own words

- **"aso" still said as "so":** before a word's voice is used and saved, Giya AI now listens to it with the speech
  recognizer (the same scoring as Say It!). If a sound is missing ("so" for "aso"), the word is made again with a
  longer lead-in and first sound, up to 3 takes, and the best take is kept. Saved voices from older versions are
  deleted once and made again (server: `VOICE_ENGINE = 3`). What was heard is in the `X-Igiya-Check` header and in
  http://127.0.0.1:8765/selftest (`voice_takes`).

## Sixth update (7 November 2026, app 1.1.4) — basic class tablets (ABC Tech X10 Plus)

- **Basic tablet mode, automatic:** on a tablet too slow for the animations, they and the background decorations
  are turned off by themselves after the first minute of use (once per tablet; Settings → Screen to change).
- The word list is decoded in the background; Giya's voices kept in memory are limited to the last 60 words;
  fit-to-screen measures a page 2–4 times instead of up to 10.
- `tool\build_tablet_apk.bat` builds the fast release app for the tablets. Never use a `flutter run` (debug) build
  in class. See `docs/TABLET_PERFORMANCE.md`.

## Fifth update (7 November 2026, app 1.1.3) — every activity fits the screen, also on phones

- **Phones and small windows** (narrower than 520 or lower than 560 logical pixels): the whole app is laid out as on
  a small tablet and drawn smaller to fill the screen (`ScreenZoom` in `lib/widgets/fit_to_screen.dart`, set in
  `main.dart`). Before, a phone got the big tablet sizes on a narrow screen: everything looked zoomed in, the
  stars/badges row on Home was squeezed to one letter per line, and pages scrolled.

- Home, Learn Words cards, Listen & Find, Say It!, Build the Word, Quizzes, Smart Review, Quests and the Start page
  now fit the whole screen without scrolling, on tablets, laptops and browser windows of any size. When a page is
  taller than the screen it is drawn smaller (down to 60 %) until all of it fits; when there is room left, its parts
  are spread evenly from top to bottom (`lib/widgets/fit_to_screen.dart`, used by `IgiyaPage(fit: true)`).
- Phones held upright, and windows so small that 60 % is not enough, still scroll. Lists (lessons, My Progress,
  Settings, Teacher Dashboard) scroll as before.

## Fourth update (6 November 2026, server 20261106) — calibration and a woman's voice

- **"aso" said as "so":** the MMS voice sometimes swallowed a short first vowel. The voice now gets a lead-in before
  the word, a minimum length for every sound (first vowel at least 110 ms) and every syllable at least half as loud
  as the stressed one. Voices saved by the older AI service are deleted once and made again.
- **A correct "aso" scored only 52%:** MMS wrote "|aso|" and its word separators counted against the word. They now
  count as silence; small differences between voices are tolerated; a word MMS heard exactly scores at least 85%.
  Saying only part of the word ("so" for "aso") is now caught too ("That sounded like so").
- **Calibration check:** http://127.0.0.1:8765/selftest on the XAMPP computer (see `docs/AI_MMS_SETUP.md`).
- **Woman's voice** for Giya, on by default (Praat "Change gender"; switch in Voice check → Word speaker).
- **No percentages for children:** after Say It! a child sees stars and a kind message ("Maong! Perfect!", "Maong! You
  said it!", "Almost there!"), never a number; My Progress shows stars too. Teachers still see the scores.
- **Lower pass scores:** Giya AI 55 (was 70) and the tablet recognizer 60 (was 70), because MMS knows Pangasinan only
  partly and the tablet recognizer not at all. Classes still at 70 move once; a value a teacher set is kept.

## Third update — Say It! without Giya AI

- When the AI service is not running, Say It! uses the tablet's or Chrome's own recognizer (it needs internet, has no
  Pangasinan, and often gives no final answer for one short word). It now keeps what it heard while the word was
  said, listens in Filipino (fil-PH) in Chrome, waits longer for the answer, and after two misses shows the teacher's
  "Said it right / Try again" buttons so the lesson never gets stuck. The badge says "Browser listening" /
  "Tablet listening" instead of "Online".
- For real Pangasinan voice checking, start the AI service (`backend/ai_service/setup_ai_service.bat` once, then
  `start_ai_service.bat`): the badge then says "Giya AI".

## Second update (same day)

- **Real animal sounds on the picture:** on a word card, tapping the picture of an animal that has a recording
  (aso, manok, lalong, pusa, owak …) now plays the real animal, not the AI voice. The **Animal sound** button stays.
  New sound files are app assets: restart the app fully (`flutter clean`, `flutter pub get`, `flutter run`); hot
  reload does not load them.
- **Native speaker recordings in Voice check:** record, check and save each word in a native speaker's voice; they play
  before Giya's AI voice on every tablet. The speaker's pace is measured.
- **Pace in syllables per second** for Giya's voice, based on Pellegrino et al. (2011) and Shi et al. (2020); default
  3.0, or the recorded speaker's own pace.
- **Optional woman's voice** for unrecorded words: Giya's AI voice changed to sound like the recorded speaker (kNN-VC).
  See `docs/AI_MMS_SETUP.md`.


## What was fixed or added

### 1. XAMPP connection ("does not connect to localhost")
The PHP/MySQL backend itself works: all 49 end-to-end API checks pass (student login, one-name-one-tablet, answers
and the outbox, progress, quests, Smart Review, avatars, every Teacher Dashboard action, CSV export). The failures
came from how the app finds the server:

- **A real tablet started with the emulator address** (`10.0.2.2`), and "localhost" on a tablet is the tablet
  itself. Now the app looks for the XAMPP computer on the Wi-Fi by itself when it can't connect, and teachers have a
  **Find server** button (This tablet / hold the logo).
- **Typing only the IP** (`192.168.1.10`) saved `http://192.168.1.10` without `/igiya/api`, so every request hit a
  404. Addresses are now completed automatically (`lib/services/server_address.dart`, with tests).
- **"No connection" never said why.** The app now names the cause: Apache not running, firewall/timeout, wrong
  folder, MySQL off, database not imported, https instead of http, localhost on a tablet.
- **Server:** clearer database errors (MySQL off, port 3307, password, database missing, PDO driver);
  `version.php` lists the address tablets should use; `xampp_tools/setup_network.bat` (firewall + checks + address)
  and `xampp_tools/update_server.bat` (clean copy into htdocs keeping config.php). Guide: `docs/CONNECTING.md`.
- **Privacy fix:** requests from the XAMPP computer itself were treated as the teacher, so a student using the app
  in Chrome on that computer could read any student's progress. Now only when no student login token is sent.
- **Bulk import:** a 5,000-word import was cut off by the app after 8 seconds and could hit XAMPP's 120-second PHP
  limit. The app now waits up to 15 minutes and the server allows it.

### 2. Meta MMS and voice recognition accuracy
- **Score** = 60% acoustic fit of the target word (CTC forced scoring) + 40% text match, plus a check against up to
  30 similar words of the lesson (`backend/ai_service/scoring.py`). Saying *baso* for *aso* is now caught; an
  unclear but correct word scores higher than with text matching alone; o/u spellings count as one sound.
- **Children's voices:** the recording is also heard 12% lower (frequency warping); the version the model is surer
  about is used (chosen without looking at the target word).
- **Recording tips** (too quiet / too loud / too short) and "That sounded like …" in Say It!.
- **Tablet recognizer fallback:** a heard word that only *contained* the target (kasoy, baso → aso) scored 100%.
  Fixed; also compares by sound and joins a word split in two; uses the short-phrase recognition mode.
- **Fine-tuning script** for Google Colab, as planned in Chapter 1 (`finetune_mms_adapter.py`).

### 3. Syllables and stress in the AI voice
- The stressed vowel is held 30% longer inside the VITS model and made 2 dB louder (`prosody.py`), from the word
  list's stress or an accent in "say it like" (`a-só`).
- **By syllable** voice ("a … SO"): tap the syllable chips on a word card, or the syllables button in Say It!.

### 4. Real animal sounds
There was no animal-sound feature. Added 11 real recordings (ESC-50 / Freesound, CC0 and CC BY only) for 12
animal words, an **Animal sound** button on word cards, credits and a test (`assets/audio/animals/README.md`).

### 5. Word list
1,095 words, not 5,000. No published "5,000 most common Pangasinan words" list exists; `tool/build_common_words.py`
ranks words from the Leipzig Pangasinan corpus (and any other Pangasinan text) for review and import.
`docs/WORD_REVIEW_FLAGS.csv` lists entries to check first.

## Paper (Chapters 1–3) vs. the system — please reconcile before the defense

| Topic | Paper says | System does | Suggestion |
|---|---|---|---|
| Vocabulary | 35 words, 7 topics; "limited to the 35 selected words" | 1,095 words, 117 lessons (5,000 planned) | Keep the 35 as the evaluated study words; describe the rest as an extended, unevaluated vocabulary — or update the scope |
| Stack (Table 3.3 note) | "removes … PHP, MySQL, XAMPP"; "no registration, login, or dashboard"; SQLite on the device | PHP + MySQL on XAMPP, name login with tablet link, Teacher Dashboard, word editor; no SQLite (bundled JSON + on-device outbox) | Update Ch. 3 architecture, Table 3.3 and the scope ("no teacher or administrator accounts or content editor") |
| Speech service | Ch. 3: internet-connected external service (Google Cloud reference) | Meta MMS on a local FastAPI service, reached through PHP on the school Wi-Fi | Ch. 1 scope already says MMS on FastAPI; make Ch. 3 match |
| Teacher tool | "Progress Monitor web page" | Teacher Dashboard inside the app | Rename in Ch. 1 |
| Learners | "Grades 1 to 6" (scope) vs "ages 4–6" (significance, definitions, Ch. 2–3) | — | Pick one |
| Model | RAD with 5 phases (Ch. 1) vs Evolutionary Prototyping / 7 RAD phases (Ch. 3) | — | Use one model consistently |
| Feedback | "returns Correct or Try Again" | 0–100% score with stars and a pass score | Describe the score and the calibration (Voice check) |
| Flutter packages | record, just_audio, http, sqlite, path | record, audioplayers, flutter_tts, speech_to_text, http, shared_preferences, url_launcher | Update Table 3.3 |
| Leftover text | Instrumentation mentions letter tracing, alphabet recognition, pre-elementary, "literacy-learning" | — | Remove (from another project) |
| Recordings | raw voice not kept | recordings never saved (consistent) | Fine-tuning needs a separate, consented recording protocol |
