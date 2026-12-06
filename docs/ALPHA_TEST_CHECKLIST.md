# Alpha test checklist

Use this during the live demo. Main feature: **Say It! (voice recognition)**.

| # | Feature | Steps | Expected result |
|---|---|---|---|
| 1 | Start page name check | Type `Mar1a@` | Red banner "Letters only, please!" lists `1 @`; **Let's Go!** is disabled |
| 2 | Name-only login | Type `Maria Santos`, tap **Let's Go!** | Home opens with "Hi, Maria Santos!" and the stars / words learned / days played strip; the student appears in the Admin Dashboard |
| 3 | Learn Words | Open a topic, tap **Listen**, then **Next word** | Topic cards show "x of y words learned"; picture, word, syllables and meaning show; the word is read aloud |
| 4 | Listen & Find | Play 5 rounds | Correct picture turns green with "Maong!"; a wrong one turns orange; a score appears at the end |
| 5 | **Say It!** | Tap the mic and say the word | "Maong!" when it matches, "Almost!" when not; "I heard: …" is shown |
| 6 | Build the Word | Tap the syllables in order | The slots turn green and show "ba + to = bato" |
| 7 | Quizzes: levels | Open Quizzes | Easy, Medium and Hard cards with 1 to 3 stars, the time limit, and "Best: x / y" or "New!" |
| 8 | Quizzes: scoring | Finish an Easy quiz | Stars, score, time left and every answer are shown, and the score is saved |
| 8b | Quizzes: timer | Start a quiz and wait for the clock | The clock turns red at 0:10; at 0:00 "Time's up!" shows and unanswered questions are marked as missed |
| 9 | My Progress | Open My Progress | Words learned, stars, days played, topic bars, activity totals and best quiz scores |
| 9b | Settings | Tap the gear on Home; move each slider, switch Text size, Animations and Decorations | Each slider plays a sample (Off = silent); text gets bigger or smaller; bubbles and confetti hide; settings stay after restarting the app |
| 5a | **Giya AI voice** | With `start_ai_service.bat` running, open a word and tap **Listen** | A Pangasinan voice (Meta MMS) reads the word |
| 5b | **Pronunciation score** | Say It! shows "Giya AI"; tap the mic, say the word, tap again | Score 0–100% with stars, "Giya heard: …", **My voice** and **Giya's voice** buttons |
| 5c | AI off | Close the AI service window, open Say It! | It switches to the device recognition ("Online") or Teacher check; nothing crashes |
| 9c | Smart Review | Answer some words wrong, then Activities → **Smart Review** | Those words come first ("Missed last time"); a missed word comes back once |
| 9d | Badges | Open My Progress | 14 badges with progress, e.g. 🌱 First word **Earned!**, 📚 1 / 10, 🎓 Level master 1 / 3 |
| 9e | Locked quiz levels | New student → Quizzes | Easy is open; Medium and Hard are grey with 🔒 "Pass Easy with 70% to open"; tapping Medium shows Giya's "Medium is locked" |
| 9f | Pass to unlock | Finish Easy with 4 of 5 (80%) | Results say "You passed with 80%! Medium is open now."; back on Quizzes Giya says "New level open!" and Medium opens. With 3 of 5 (60%): "Get 70% to pass", Medium stays locked |
| 9g | Locked topics | New student → Learn Words | Only the first topic is open ("0 of 4 cards seen"); others show 🔒 "Finish Animals first". Look at every Animals card, go back: "New level open! Body" |
| 9h | Daily quests | Home → **Quests** | 3 daily and 3 weekly quests with progress bars; **Go** opens the right game; answers raise the bars |
| 9i | Quests done | Finish all 3 daily quests | "Maong! You finished all of today's quests!" pops up; Quests shows 🎉 and 🎯 Quest starter is **Earned!** on My Progress |
| 9j | Screen fits | Open Home, Learn Words, a quiz and the dashboard upright, then turn the tablet sideways (or use Chrome's device toolbar: 800×1280 and 1280×800) | Upright: one column. Sideways: menus in 2 columns; in games the question is left and the answers right; nothing is cut off |
| 9k | My avatar | Home → tap the avatar → change hair, shirt, hat → **Save my avatar** | Home shows the new avatar with "Hi, name!" and achievements; 🔒 choices say which badge opens them; the teacher sees the avatar |
| 9l | More words | Learn Words → pick a category → a lesson | Lessons of ~10 words by category; words without a picture show the word in a circle; tapping a picture says the word |
| 9m | Syllables under answers | Easy or Medium quiz, Smart Review | A small "a·SO" line under each Pangasinan answer; Listen & Find pictures and Hard (English) answers have none |
| 10 | Teacher login | On the Welcome page, hold the iGiya logo for 3 seconds → **Teacher Dashboard**, type the teacher name from `config.php`, then the secret key | "Teacher check" asks for the key; the right key opens the Teacher Dashboard (not the student home) |
| 10a | Wrong key | Type the teacher name, then a wrong key | "Wrong secret key. 4 tries left."; the dashboard does not open |
| 10b | Student progress (admin) | Tap a student in the dashboard | Words per topic, activity and quiz scores, saved answers, tablet link |
| 10c | Admin powers | Rename a test student, unlink their tablet, reset their progress, then delete them | Each change shows at once |
| 10l | Levels & quests | Dashboard → **Levels & quests**: turn Locked levels off, Save; on a student tablet open Quizzes | All levels open; turn it back on with pass rate 80%: a student with 70–79% on Easy sees Medium locked again unless they already played it |
| 10m | Student levels & quests | Dashboard → a student | Quiz rows show "Best 4 of 5 · 80% ✓ passed" or "🔒 Locked"; topics show ✓/🔒; the Quests card shows today's and this week's quests |
| 10n | Voice check: microphone | Dashboard → **Voice check** → 1. Microphone check → Start, stay quiet 2 s, say the word | Room noise, voice, voice above noise and clipping are shown with Good / a tip; **Play it back** plays the recording |
| 10o | Voice check: speaker | Pick a word → **Giya voice**, **Giya slow**, **Tablet voice**; change Normal speed, **Save voice speed** | The word is read at the new speed on every tablet; **Remake this word** gives a new take |
| 10p | Voice check: listening tests | 3. Listening tests → **Say the word** → Stop and check → **Said right / Said wrong**, 10+ times (some said wrong on purpose) | Each test appears in Latest tests; 4. Pass scores shows "agrees with you …%" and a **Best** score; **Use** then **Save pass scores** |
| 10q | Answers in order | As a student, finish 5 Listen & Find rounds, then open **Quests** at once | "Get 10 answers right" already counts the 5 new answers (no refresh needed) |
| 10r | Word manager | Dashboard → Words: search "aso", filter a category, **Import words** (paste 3 rows from Excel), **Download list** | Search and filters work; the import says how many were added/skipped; the CSV opens in Excel |
| 10s | Fix how a word is said | Voice check → pick a word → **Fix how it's said** → type a "say it like" spelling and the stressed syllable → Save → **Giya voice** | Giya reads the new spelling; learners still see the normal word |
| 10k | Reports | Dashboard → **Reports**; a student → **Download report** | A CSV downloads and opens in Excel with ñ/ë shown correctly |
| 10d | Admin lock | Open `http://localhost/igiya/api/admin.php` in a browser | "Admin access only…" (HTTP 401) |
| 10f | Settings hide the server | Open Settings as a student | Only Sounds and Screen; no server address or teacher tools |
| 10g | Hidden teacher setup | Hold the iGiya logo on the Welcome page for 3 seconds → **Server setup** | "Teacher setup" opens with the server address |
| 10h | Welcome page | Open the app on a new tablet | The e-jeep drives in while loading; Giya flies in and types "Hello! I'm Giya…"; no teacher button anywhere |
| 10j | Ask Giya | Tap Giya in the corner → tap 🗺️ Word Map; tap her again → type "what is aso" | She takes you to the Word Map; then "aso means dog" with Listen and Say it |
| 10k | Log out | Settings → Me → Log out → Log out | Back to "Who is learning today?" with the nickname; tapping it brings the stars back |
| 10i | Owl buddy | Play any game: answer once wrong, then right | Giya flies to the bottom-left corner: "Almost, … Try it once more." then "Maong! You got it!"; her bubble never blocks a button |
| 10h | Delete needs the name | In the dashboard, tap Delete student and type a different name | The Delete button stays grey; nothing is deleted |
| 10i | Lock-out | Type a wrong secret key 5 times | "This device is locked out for 15 minutes" |
| 10j | Activity log | Dashboard → Security | Every reset, delete and rename appears with the time and computer |
| 11 | Offline | Stop Apache, answer a question, start Apache, open My Progress | The answer saved while offline appears |
