# Calibrating the voice recognition and the word speaker

Calibration makes iGiya **hear** the learners fairly (Say It!) and **speak** the words clearly (Listen).
Do it once before the alpha test, on the tablets and in the room the learners will use, and again whenever
the tablets, the room, the microphone or the AI model change.

Almost everything is done in the app: **Teacher Dashboard → Voice check**. It has four steps, in this order.

| What | Where | Saved for |
|---|---|---|
| Microphone and room | Voice check → 1. Microphone check | (a test only) |
| Giya's Pangasinan voice speed (normal and Slow voice) | Voice check → 2. Word speaker | all tablets |
| A word that sounds wrong | Voice check → 2. Word speaker → **Remake this word** | all tablets |
| Tablet voice speed, pitch and language | Voice check → 2. Word speaker | this tablet only |
| Native-speaker recordings | `htdocs/igiya/audio/words/` | all tablets |
| Giya AI pass score (Meta MMS) | Voice check → 3. Listening tests → 4. Pass scores | all tablets |
| Tablet recognizer match % | Voice check → 3. Listening tests → 4. Pass scores | all tablets |

## Before you start

1. On the XAMPP computer: Apache and MySQL are running, and the **AI service runs with the real models**
   (`start_ai_service.bat`, not the test mode). In Voice check the top-right pill must say **Giya AI ready**
   (not "AI test mode", which uses beeps and a pretend recognizer; test-mode beeps are never saved as voices).
2. Use the **real tablets** and the **real classroom** (with its normal noise: fans, the next class, the street).
3. Have a **Pangasinan speaker** (teacher or language reviewer) to judge the voice and the answers.
4. For step 3, ask **3–5 learners** (with parent consent) and 1–2 adults to help for about 20 minutes.
5. Set the tablet's **media volume** to about 70% and, in the app's Settings, **Voice sound** to 100%.
6. Open the dashboard on the tablet you are calibrating: type the teacher name on the Start page, then the
   secret key, then tap **Voice check**. Pick a word at the top; every step uses that word.

## Step 1. Microphone check (each tablet)

1. Hold the tablet like a learner would, about **20–30 cm** from the mouth.
2. Tap **Start**. Stay **quiet for 2 seconds**, then say the word in a normal voice. It stops after 5 seconds.
3. Read the four numbers (dB: 0 is the loudest a recording can be; lower is quieter):

   | Measure | Good | If not |
   |---|---|---|
   | Room noise | under −50 dB | close windows and doors, turn off fans near the tablet, move away from the hallway |
   | Voice | −30 to −10 dB | under −35: hold the tablet closer or speak up |
   | Voice above noise | 20 dB or more | under 15: the room is too noisy for the voice |
   | Too loud (clipped) | 0 % | above 0.5 %: hold the tablet farther away or speak softer |

4. Tap **Play it back**: the voice should sound clear, not muffled or crackling. A tablet case can cover the
   microphone; take it off if the voice sounds muffled.
5. "Nothing was heard" means the microphone is blocked: allow the microphone for the app (Android: Settings →
   Apps → iGiya → Permissions) or the browser. In a browser the microphone only works on `localhost` or `https`.
6. Repeat until the check says **Good**, and use the same place and distance for the rest of the steps.

## Step 2. Word speaker

The app plays the best voice it has for each word, in this order:
1. a **native-speaker recording** (step 2d),
2. **Giya's Pangasinan voice** (Meta MMS text-to-speech, steps 2a–2b),
3. the **tablet's own voice** (no Pangasinan; Filipino is closest; step 2c), only when Giya's voice is off.

### 2a. Giya's voice speed (all tablets)

1. Pick 5–10 words of different lengths (e.g. *aso*, *bato*, *andëkët*, *maabig ya agew*).
2. Tap **Giya voice** and **Giya slow** for each. Ask the Pangasinan speaker: *Is it the right word? Is it easy for
   a young learner to follow?*
3. Move **Normal speed** and **Slow voice speed** (1.00× = the model's own speed; lower is slower). For young
   learners, about **0.85–0.95×** normal and **0.65–0.75×** slow usually works.
4. Tap **Save voice speed**. All saved voices are made again at the new speed (each word's first Listen takes a
   moment), and every tablet fetches the new voices.
5. Listen again to the same words to confirm.

### 2a+. Expression and rhythm (all tablets)

Meta MMS can sound wobbly or rushed on single words. Two more sliders change how Giya speaks every word:
- **Expression** (0.30–0.90, start 0.55): lower = steadier and clearer, higher = livelier. Lower it if vowels
  wobble or words sound different each time.
- **Rhythm** (0.30–1.00, start 0.65): lower = even syllable lengths, higher = freer. Lower it if a syllable is
  swallowed or stretched.
Change one slider at a time, **Save voice speed**, listen to the same 5–10 words, and keep the best.

### 2b. A word that sounds wrong

Meta MMS sometimes stresses a word oddly or slurs a sound. Pick the word and:
1. Tap **Remake this word**: a new "take" of the voice is made. Tap **Giya voice** to hear it; repeat a few times.
2. Still wrong? Tap **Fix how it's said**. In **Say it like**, spell the word the way it sounds (e.g. *ba-lay*; the
   hyphens are only for you, Giya reads it as one word) and pick the **stressed syllable**. Saving makes the voice
   again. Learners still see the normal spelling, and Say It! accepts both spellings.
3. If it never sounds right, record the word (2d).

The words are already spelled with the letters the voice model knows (ë → e, c → k or s, f → p, v → b, z → s),
because the model skips letters it never learned. Each voice starts with 0.15 s of silence so tablets don't cut
the first sound.

### 2c. Tablet voice (each tablet, used only when Giya's voice is off)

1. Tap **Tablet voice**. Change **Speed** (1.00× = normal) and **Pitch** until the word is clear and not too fast.
2. **Language**: *Automatic* tries Filipino, then Tagalog, then Indonesian. Try the others: some tablets read
   Pangasinan spelling better with **es-ES** (Spanish). If no languages are listed, install the Filipino voice in
   the tablet (Android: Settings → Accessibility → Text-to-speech → Install voice data).
3. These are saved on this tablet only; repeat on each tablet.

### 2d. Native-speaker recordings (the best voice)

1. Record a native Pangasinan speaker in a quiet room, phone about 20 cm from the mouth, one file per word,
   with about 0.3 seconds of silence before and after.
2. Make all files about equally loud (e.g. in Audacity: Effect → Normalize to −3 dB).
3. Name each file after the word: lower case, ë → e, ñ → n, spaces → _ (`bato.mp3`, `andeket.wav`,
   `maabig_ya_agew.m4a`). Formats: mp3, wav, m4a or ogg.
4. Copy them to `C:\xampp\htdocs\igiya\audio\words\`. The app uses them right away (after the word list
   reloads: Dashboard → This tablet → Reload words, or restart the app).

### 2e. Voices built into the app (optional)

`backend/ai_service/pregenerate_audio.py` saves Giya's voice for every word into `assets/audio/mms/`, so Listen
works with no server. Built-in voices are played **before** the server's, so run the script again **after** you
change the speed or remake a word, then rebuild the app.

## Step 3. Listening tests (calibration data)

The pass score decides how close a learner must be to count as "said it right". iGiya finds the best one by
comparing its answers with yours. You need examples of words said **right** and words said **wrong**.

1. Choose **Giya AI** (Meta MMS) or **Tablet recognizer** (the tablet's own recognizer, used when the AI
   service is off). Do both if the tablets may run without the AI service.
2. Choose the **speaker**: Child or Adult.
3. Tap **Say the word**, have the speaker say the chosen word, then tap **Stop and check** (Giya AI) or wait
   (tablet recognizer). iGiya shows what it heard and its score.
4. Answer honestly: **Said right** if a Pangasinan speaker would accept the word, **Said wrong** if not.
5. Also say words **wrong on purpose**: a similar word (*bata* for *bato*), a wrong vowel or ending, or another
   word. Without wrong examples iGiya can't tell how strict to be.
6. Aim for at least **20 tests**, best **60 or more**: for example 10 words × 3 learners, each said once right
   and once wrong. A pass score is suggested after 10 tests with at least 3 right and 3 wrong.
7. Keep the room, distance and tablet the same as in step 1.

How Giya AI scores: it compares what it heard with the word **by spelling and by sound**, so spellings that sound
the same in Pangasinan (o/u, c/k, ë/e, double letters) don't lower the score, and a word's "say it like" spelling
also counts as right. That is why scores went up a little: redo step 3 after updating to this version.

## Step 4. Pass scores

For each engine Voice check shows:
- **agrees with you**: % of tests where iGiya gave the same answer as you, at the pass score in use.
- **Wrong words counted as right** (too lenient) and **right words counted as wrong** (too strict).
- **Best**: the pass score that agrees with you most (ties go to the score closest to the one in use).

1. Tap **Use NN%** to move the slider to the suggested score, or set it yourself:
   - many *right words counted as wrong* → lower the score (learners get frustrated);
   - many *wrong words counted as right* → raise it.
   For young learners, when two scores agree equally, prefer the **lower** one.
2. Tap **Save pass scores**. Tablets use the new scores the next time they connect (opening Home is enough).
3. Do 5–10 more tests to confirm. Typical results: Giya AI **60–75**, tablet recognizer **65–80**.
4. **Clear** the tests and start over if you change the microphone, the room, the tablets or the AI model.

## Step 5. Check it as a learner

Log in with a test name, open **Activities → Say It!** and:
- say three words right → "Maong!" and 2–3 stars;
- say three words wrong → "Try again";
- tap **Listen** on Learn Words cards → the calibrated voice.

## Step 6. Accuracy for the study (Chapter 4)

The tests are saved in the `voice_tests` table. In phpMyAdmin (SQL tab), with your pass score (here 70):

```sql
-- Confusion matrix for Giya AI at pass score 70
SELECT said_right AS teacher_says_right, (score >= 70) AS giya_says_right, COUNT(*) AS tests
  FROM voice_tests WHERE engine = 'ai'
 GROUP BY said_right, (score >= 70);

-- Accuracy per speaker type
SELECT speaker, COUNT(*) AS tests,
       ROUND(100 * AVG((score >= 70) = said_right), 1) AS accuracy_percent
  FROM voice_tests WHERE engine = 'ai' GROUP BY speaker;
```

With TP = right & passed, TN = wrong & failed, FP = wrong & passed, FN = right & failed:
accuracy = (TP + TN) / all; false acceptance rate = FP / (FP + TN); false rejection rate = FN / (FN + TP).

## Advanced (XAMPP computer)

- **AI service settings** (environment variables before `start_ai_service.bat`): `IGIYA_LOAD_ASR=0` loads only
  the voice on a weak computer; `IGIYA_ASR_MODEL` / `IGIYA_TTS_MODEL` choose other models (e.g. a fine-tuned one).
- **Slow first answer**: the first score after starting can take 30–60 seconds while the model warms up.
  Do one test before the class starts.
- **Silence**: the service cuts silence before and after the word (under 2% of the loudest sound). A very noisy
  room keeps the noise in, which lowers scores; fix the room (step 1) rather than the code.
- **Fine-tuning (planned)**: with consented recordings of the 35 words (10+ per word, children's voices), train a
  new Pangasinan adapter for `mms-1b-all` on Google Colab (Hugging Face "MMS adapter fine-tuning" recipe), copy
  the result to the XAMPP computer, set `IGIYA_ASR_MODEL` to its folder, restart the AI service, then **clear the
  Giya AI tests and redo steps 3–4**.

## When to calibrate again

- new or different tablets, a new room, or a tablet case added;
- a new AI model or fine-tuning;
- learners or teachers say "it never accepts my word" or "it accepts anything";
- after changing Giya's voice speed (redo step 2e if you build voices into the app).
