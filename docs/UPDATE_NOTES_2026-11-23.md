# Latest: offline practice (23 November 2026, night)
- Say It! practice mode: when nothing can check the voice (class computer unreachable and the tablet/browser speech
  recognition needs internet or isn't available), Say It! becomes "listen and repeat": hold the mic, say the word,
  then compare "My voice" with "Giya's voice". Next unlocks. It is saved as "practised offline" (learn_words, not
  correct): it does not count toward Words learned, gives no XP, and is not in accuracy reports. On the class Wi-Fi,
  Giya AI checks words as before. A server that stops answering mid-lesson or a recognizer network error switches
  to practice mode by itself.
- Learn Words cards: a practised word unlocks Next word and shows "Practised offline ✓"; saying it right later
  makes it a learned word.
- Offline mode (Start page): the "Learn Words" button is now "Word Map": the offline Word Map has every level open,
  no hearts, no XP or coins, and stars only for that practice (cleared next time). Nothing is saved, so the next
  learner's progress on the tablet is not touched.
- Home, signed in but the server can't be reached: the Learn Words card becomes "Word Map" (the normal map, which
  runs on the built-in words; answers wait in the outbox). Online, Home shows Learn Words as before.

# Latest: word bank (23 November 2026, evening)
- New Teacher Dashboard → Content → **Word bank**: real Pangasinan words that are not in the lessons yet. Learners never
  get them until a teacher adds them. Record each word (or send the Recording Studio link: bank words are listed after
  the lesson words), change its class, add it to the lessons (one, or all recorded at once: it goes into a lesson of its
  class, new lessons after the last ones), remove it / put it back, or Import more words.
- Live counts (counted by the server, `api/library.php`): Teacher Dashboard shows words in lessons, with native voice,
  needing native voice recording, and recorded-ready-to-add; My Progress shows learners how many words they can learn
  and how many more are waiting for a native speaker's recording.
- First bank words: `backend/igiya/data/word_bank.json` (28), built by `tool/build_word_bank.py` from ACD (Benton 1971) and
  ABVD after removing every word already in the lessons (including other spellings) and unsuitable meanings.
  References and how to grow the bank: `docs/WORD_BANK.md`.
- Server: copy `backend/igiya` to XAMPP (new `api/word_bank_lib.php`, `api/library.php`, `data/word_bank.json`,
  `record/studio.js`). The `word_bank` table is created by itself the first time; no SQL needed for it.
- Tested here on MariaDB 10.11 + PHP: counts, record, reclassify, add to lessons (recording carried over, new lesson
  made when full), remove / put back, import (duplicates and bad rows refused), Recording Studio bank recording.

# Latest: say-it gating, English example sentences, more animals (23 November 2026)
- Say It!: the teacher "Said it right" buttons are removed: only the recognizer (Giya AI or the
  tablet/browser) decides. Wrong or unclear -> only "Try again" (no Skip). Correct -> "Back" and "Next"
  (last word: "See score"); nothing moves on by itself. With no recognizer at all, the screen asks the
  teacher to turn on Giya AI instead of offering buttons.
- Learn Words: no "Mark learned". Listen only plays the word. The card is completed (saved as learned)
  only when the learner says the word right in Say it; then Next word / Done! unlock. Next in Say it
  goes straight to the next card.
- Every word has a simple English example sentence (assets/data/english_examples.json, 1,099 of 1,099).
  Shown on every Learn Words card, as a "Clue (English)" before answering in Yes or No and Smart Review,
  and after answers. A teacher's Pangasinan example or an Everyday Phrase is still shown first when
  there is one. No Pangasinan sentence was invented; clues never contain the Pangasinan answer (test).
- Word Map "Meet the words": Start lesson unlocks after every word was heard.
- Animal Sounds: 3 more animals (mosquito/ageyet with a new real recording; kitten/koting and wasp/akot
  now have pictures) = 11 animals. Frog, sheep and cow recordings are included but not linked, because
  the word list has no checked Pangasinan word for them yet (see assets/audio/animals/animals.json).
  Same-kind animals never appear together; no auto-skip; old-round sounds never overlap; wrong pick
  replays the sound; small teacher selections fall back to the full set.
- Server: run backend/database/upgrade_2026_11_23_animal_pictures.sql once in phpMyAdmin (adds the
  two pictures without touching teacher changes). No other database change.
- Diffs: DIFFS_2026-11-23/. MERGE_SAFE.ps1 accepts the original baseline, the previous patch, or the
  project as uploaded on 23 Nov.
- lib/models/models.dart was NOT in the uploaded ZIP; keep your own copy (it must have `unlockAll`).

# Latest: recordings, safer words, dark mode (12 November 2026)
The native speaker's recordings are built in, the word list was reviewed for children (bad words removed, syllables
and pictures checked), example sentences, distinct activities, and Settings → Look (light / dark). Details in
`docs/UPDATE_NOTES.md` (Sixteenth update). Copy the whole `backend/igiya` folder to XAMPP (it now has `audio/`).

# Latest: Recording Studio (8 November 2026)
A native speaker far away can record every word, phrase and syllable from a link: see `docs/RECORDING_STUDIO.md`
(free hosting: InfinityFree or a Cloudflare Quick Tunnel). Details in `docs/UPDATE_NOTES.md` (Fifteenth update).

# iGiya update — 8 November 2026

## What changed
- Reference-inspired purple, white and sky palette across shared learner pages; Giya retained. This is a visual foundation, not a pixel-for-pixel recreation of Wika or a replacement mascot.
- Say It: long press to start; release stops capture and submits without waiting for the recording limit. Eight-second safety limit. Permission/startup releases discard the attempt instead of leaving the mic open. Short recordings prompt another attempt.
- Activity menu: Listen & Find → Yes or No → Memory Match → Build the Word → Say It → Animal Sounds → Smart Review. Menu remains freely selectable.
- Every map lesson opens with word/meaning/listen preview. Questions progress from listening and recognition to meaning and construction. Existing topic IDs, level numbering and unlock records retained to avoid shifting saved progress. Existing server topic order remains authoritative.
- Speech result headline is Correct / Try Again; removed the graded star row from individual speech results. Existing lesson completion stars remain.
- Word playback prefers native recordings, then MMS Pangasinan. Unrelated-language device TTS no longer teaches missing words or syllables. A notice explains missing audio and identifies AI examples.
- MMS tries the model's natural word timing first; server cache uses a new prefix. This can reduce artificial timing but cannot guarantee correct speech. Existing voice effects remain available in teacher settings.
- Local per-word recording overrides can replace consistently mispronounced words.

## Setup
1. Extract the project into a new working folder and retain your existing project as backup. Do not overwrite your database.
2. Run flutter pub get, flutter analyze, flutter test, then flutter run on your Android device. Flutter/Dart are unavailable in the editing environment, so this source update has not been built or visually checked on a running device.
3. Deploy the updated backend/igiya/api PHP files using your normal XAMPP workflow, and restart the updated Python AI service. No database migration is required.
4. In Teacher Dashboard → Voice check, compare the original MMS voice first; turn off teacher/woman conversion while diagnosing distorted words. Remake problem words and clear voice cache. Native recordings are the preferred final teaching voice.
5. Put a reviewed recording at assets/audio/words/aso.wav, for example; add assets/audio/words/ to pubspec.yaml assets, and map the exact displayed spelling to words/aso.wav in assets/data/voice_overrides.json. Example: {"aso": "words/aso.wav"}. Rebuild the app. The existing dashboard/server audio_file recording workflow also remains available. The empty override file intentionally contains no unverified recordings.
6. Test mic permission acceptance/refusal, release during permission prompt, short hold, long hold, release to check, eight-second cutoff, navigation away, offline server, and repeated attempts. AI upload/inference still takes time after release; release stops recording, not server processing.

## Validation performed
Existing standalone Python prosody tests: 16 passed. Scoring tests: 11 passed. Syllable voice tests: first test passed, existing slow-duration assertion failed. Voice-style test skipped because praat-parselmouth is absent. These checks do not measure actual Pangasinan pronunciation accuracy. The failed syllable module was not changed by this update. Python syntax compilation passed. Android/Flutter, live microphone, PHP runtime and model listening tests remain required.

## Recommendations, in priority order
1. Review and record a core set of 50–100 everyday words with a native speaker before expanding. Keep all planned vocabulary, but label unrevised content internally. Do not select vocabulary solely to flatter the model.
2. Keep synthesis (example audio) separate from recognition (checking the learner). A recognizer agreeing with generated audio is not independent proof of correct pronunciation. Track false accept/reject cases against a native speaker's judgment; do not simply lower thresholds.
3. Add a teacher review queue with word, dialect, stressed syllable, source, recording approval and rejection reason. Use approved recordings for both normal and slow playback; review slowed audio too.
4. Create short contextual lessons: meeting family, buying fruit, naming classroom objects. Use five-word sessions with one visible next step and a final celebration tied to actual completion.
5. Add a brief Giya reaction after a correct answer, optional sound and motion controls, and meaningful collection rewards using existing earned XP. Avoid adding more crowded buttons to Home.
6. Offer listen-and-repeat practice with no penalty before assessed speech; allow replay of learner and example recordings. Do not punish uncertain recognition with lost hearts.
7. Keep map progression stable for existing users. Any future category/lesson reorder needs a migration keyed by persistent topic ID, since current stars are associated with level numbers.
8. Evaluate navigation and enjoyment separately with younger and older elementary learners. A cleaner palette alone is not proof of improved usability.

## Word sources
- Richard A. Benton, Pangasinan Dictionary (1971), University of Hawai‘i Press: https://manifold.uhpress.hawaii.edu/projects/pangasinan-dictionary — primary lexical reference; online reading and PDF. License shown by publisher: CC BY-NC-SA 4.0; follow attribution and reuse terms.
- Dialects of Pangasinan Online Web Dictionary, PSU Lingayen student project: https://dpowd.webcapstone.com/ — supplementary cross-check; select Pangasinan, as it also lists Bolinao and Ilocano. Not every entry is independently validated for iGiya.
- I Love Pangasinan English–Pangasinan Dictionary: https://ilovepangasinan.com/dictionary/ — supplementary everyday lookup; cross-check spelling and meaning with Benton and a native reviewer.
- MMS Pangasinan model: https://huggingface.co/facebook/mms-tts-pag — correct language code pag, distinct from pan (Punjabi) and pam (Kapampangan).

Prefer familiar concrete nouns and short classroom expressions for the first reviewed pack. Existing candidate words include aso, pusa, bato and danum; these are candidates for listening tests, not newly certified vocabulary or guaranteed easy TTS. Keep authentic spelling, schwa and stress. For each candidate, test normal and slow examples with a native speaker; record any problem word instead of replacing it with a different meaning or an invented phonetic spelling. No mass dictionary import or new native-speaker recordings were fabricated in this update.

## Further reference-inspired features
Learn with Giya is now available on Home: a replayable three-step introduction with visible progress, microphone instructions, previous/continue buttons, and a choice that routes to word cards, activities or Word Map. It does not assign fixed learning styles. Android runtime validation remains pending.

## Teacher nickname routing fix
The Welcome form now checks the existing teacher-only login endpoint before advancing to learner setup. A registered teacher name opens the existing secret-key dialog; only a verified admin session opens the dashboard. Unknown teacher names continue to learner setup and retain the 20-character learner limit; the input permits up to 40 characters for teacher names. Teacher access uses the nickname form and secret-key prompt; no Teacher Dashboard button is displayed on Welcome. No backend or credential changes are required.

Manual regression checks: registered teacher name → secret-key dialog; wrong key → no dashboard; cancel → Welcome; valid key → dashboard; ordinary nickname → experience choice; long non-teacher nickname → length message; offline/locked lookup → error, no learner creation. Run flutter analyze and perform these checks against the configured XAMPP server. Flutter is unavailable in the editing environment.
