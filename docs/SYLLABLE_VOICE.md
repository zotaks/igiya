# Syllable voice: every word said right

The AI voice (Meta MMS) learned Pangasinan from one man reading the Bible. It reads letters, and for some
words it still says sounds that are not quite right. Children copy what they hear, so iGiya has a voice that
is built from **real Pangasinan sounds**: a native speaker records each **syllable** once, and Giya puts
every word together from those recordings.

## Why syllables

- Pangasinan is written as it is said, and its words are made of a small set of syllables.
- iGiya's 1,095 words use only about **460 different syllables**. The 100 most used are 72 % of all the
  syllables in the word list; 300 are 94 %. Recording them takes about **30–45 minutes**, instead of recording
  all 1,095 words.
- A new word added to the list is ready by itself when its syllables are already recorded.

## How Giya says a word from syllables

`backend/ai_service/syllable_voice.py`, the way a teacher says a new word to a child:

| What | How |
|---|---|
| Right sounds | Only the speaker's own recordings, in the order of the word list's syllables (`a-so`). |
| Syllables | From the word list (Teacher Dashboard → Words: fix a wrong split there, e.g. `a-so`, `ma-nok`). |
| Stress | The stressed syllable (word list's stress, e.g. 2 for a-SO) is 25 % longer, 10 % higher and 2 dB louder: length, pitch and loudness are the cues of stress (Fry, 1955); in Tagalog, a related language, stress is heard mostly as length (Schachter & Otanes, 1972). |
| Tempo | The class pace in syllables per second (Voice check → Word speaker → Pace, default 3.0; Slow voice × 0.75), each syllable keeping its own length. |
| One word, not a list | One smooth pitch line, gently falling at the end, and 20 ms cross-fades between syllables; the last syllable a little longer, as in natural speech. |
| Same loudness | Every syllable is evened out to the same level. |
| By syllable | The syllable buttons say "a … SO" with a short pause between. |

Pitch and length are changed with Praat (PSOLA), which keeps the voice natural.

## Which voice a learner hears

1. The speaker's recording of the **whole word** (Voice check → Native speaker recordings), if there is one.
2. The **syllable voice**, if every syllable of the word is recorded (and it is turned on).
3. Giya AI's voice (Meta MMS), checked by the speech recognizer.
4. The tablet's own voice (only when the iGiya server can't be reached).

## How to record (Teacher Dashboard → Syllable voice)

1. A quiet room. Hold the tablet the same way, about 20 cm from the mouth, for every syllable.
2. The screen shows the next syllable and words that use it ("ma" — manok, mata, lima). Tap **Record**, say the
   syllable **the way it sounds inside a word**: clearly, at a normal speed, not stretched, not like a question,
   in the same calm voice every time. Tap **Stop**. It plays back at once.
3. Good? **Save**: the next missing syllable comes up by itself. Not good? **Record** again.
4. Tap a word under "Hear words with it" to hear a whole word built from the syllables.
5. Record in the order shown (most used first). The bar shows how many words are ready.
6. Pangasinan **ë** (the schwa in *andëkët*) is its own syllable sound ("dë", "kët"): say it as in the word.

Tips: one speaker for all syllables (the voice must not change from one syllable to the next); record in one
or two sittings; re-record any syllable that sounds louder, higher or slower than the others.

## After recording

Words whose syllables are all recorded use the syllable voice at once (tablets fetch the new voice). If you
built voices into the app with `pregenerate_audio.py`, run it again and rebuild the app so the built-in copies
are the syllable voice too.
