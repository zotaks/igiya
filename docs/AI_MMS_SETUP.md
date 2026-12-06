# Giya AI: Meta MMS for Pangasinan

iGiya uses **Meta MMS (Massively Multilingual Speech)**, which supports Pangasinan (`pag`):

| Feature | Model | Used in |
|---|---|---|
| Pangasinan voice (text-to-speech) | `facebook/mms-tts-pag` (VITS) | every **Listen** button, Smart Review |
| Pangasinan speech recognition | `facebook/mms-1b-all` with the `pag` adapter | **Say It!** pronunciation score |

The models run on the **XAMPP computer** in a small Python service (`backend/ai_service`). The app never talks
to it directly: tablets ask the PHP API (`api/ai.php`), and PHP asks the AI service on `127.0.0.1:8765`.

```
tablet / Chrome ──Wi-Fi──► Apache + PHP (api/ai.php) ──► AI service (127.0.0.1:8765, Meta MMS)
```

If the AI service isn't running, nothing breaks: **Listen** uses the saved voices or the device voice, and
**Say It!** uses the device's speech recognition (or the teacher-check buttons).

License: the MMS models are **CC-BY-NC 4.0** (non-commercial: fine for school and research use). Cite:
Pratap et al., *Scaling Speech Technology to 1,000+ Languages* (Meta AI, 2023).

## 1. One-time setup (XAMPP computer)

1. Install **Python 3.10, 3.11 or 3.12** from https://www.python.org/downloads/ and tick **"Add python.exe to PATH"**.
2. Double-click `backend\ai_service\setup_ai_service.bat`. It creates a Python environment and installs PyTorch
   (CPU) and the libraries (about 1 GB of downloads).
3. Double-click `backend\ai_service\start_ai_service.bat`. **The first start downloads the models** (voice about
   150 MB, speech recognition about 4 GB) into `backend\ai_service\models`. After that it works offline.

Needs about **8 GB RAM**. On a weaker computer, use only the voice: run `set IGIYA_LOAD_ASR=0` in the window
before `start_ai_service.bat`, and Say It! keeps using the device recognition.

## 2. Every class day

1. Start Apache and MySQL in XAMPP.
2. Double-click `start_ai_service.bat` and keep the window open.
3. Check: Teacher Dashboard → **This tablet** → **Giya AI** shows *Ready* for both. Or open
   `http://localhost/igiya/api/ai.php?action=status`.

## 3. Save the voice for every word (recommended)

With Apache and the AI service running:

```powershell
cd backend\ai_service
.venv\Scripts\python pregenerate_audio.py
```

This saves a normal and a slow recording of every word in `C:\xampp\htdocs\igiya\audio\mms\` (so Listen works
even when the AI service is off) and in the project's `assets\audio\mms\` (so the next app build has the voice
built in, even offline). Run it again after adding words in the dashboard.

## How the pronunciation score works

1. Say It! records the child for up to 4 seconds (16 kHz WAV). The recording is sent once and **never saved**.
2. MMS speech recognition (Pangasinan adapter) listens to the recording as it is **and** shifted about 12% lower
   (`IGIYA_CHILD_WARP=0.88`): MMS learned mostly from adult voices, and children's higher voices are a known cause
   of errors (Bhardwaj et al., 2022). It keeps whichever version it is surer about; it does not look at the target
   word when choosing, so this cannot make a wrong word pass.
3. The score (`backend/ai_service/scoring.py`) combines:
   - **acoustic fit (60%)**: how well the recording fits the sounds of the target word, compared with the best
     free transcription (CTC forced scoring, a word-level "goodness of pronunciation"; o/u spellings count as
     the same sound). MMS's word separator "|" and its start/end marks count as silence for a single word, and a
     small difference (0.4 per letter) still counts as a perfect fit, because every real voice differs a little;
   - **text match (40%)**: how close what MMS wrote down is to the word (edit distance on spelling and on sound);
   - **other words**: the same acoustic fit for up to 30 similar words of the lesson (sent by `ai.php`). If one
     fits clearly better, the child said that word (e.g. *baso* for *aso*): the score stays under the pass score
     and the app says "That sounded like baso".
   - **a missing sound**: if the word with one sound left out fits clearly better (*so* for *aso*, *mano* for
     *manok*), the score also stays under the pass score: "That sounded like so".
   - **heard exactly**: when MMS heard the word itself (aso, or asu), the score is at least 85%.
4. **75% or more counts as right** (Teacher Dashboard → Voice check → Pass scores; a little above the usual 70). **Children never see the percentage**: they see stars and a kind message — ★★★ "Maong!
   Perfect!" (90% or more), ★★ "Maong! You said it!" (passed), ★ "Almost there!" (not yet; trying always earns a star).
   My Progress shows stars too. Teachers still see the scores in the Teacher Dashboard and reports.
5. A tip is added when the recording was too quiet, too loud (clipped) or too short.
6. The score is saved in `pronunciation_scores` and shown on My Progress, in the Teacher Dashboard and in reports.

Test the scoring without the models: `python test_scoring.py` (11 tests, including a brute-force check of the CTC math).

**Calibration check with the real models:** with the AI service running, open http://127.0.0.1:8765/selftest on the
XAMPP computer. Giya says 8 words (aso, baso, asin, ama, ina, manok, mata, pusa; or your own:
`/selftest?words=aso,baso,…`) and Say It! scoring listens to each one as the right word (should pass) and as every
other word (should not). `all_right_passed` and `no_wrong_passed` should both be `true`. Her voice is clearer than a
child's, so set the class pass score from real tests in Voice check.

Calibration of 6 November 2026: a correct *aso* that MMS heard as "aso" scored 52%, because MMS wrote "|aso|" and the
separators counted against the word. With the changes above it scores 100%, *so* and *baso* are still caught.

## Syllables and stress in Giya's voice

MMS-TTS reads letters and does not know Pangasinan stress, so it may stress the wrong syllable. `prosody.py` uses the
word list's syllables and stressed syllable (`a-so`, stress 2) or the teacher's "say it like" spelling (an accent
mark also marks the stress: `a-só`) and:

- holds the stressed vowel **30% longer inside the voice model** (it changes the model's own letter durations, so the
  word stays natural) and makes that syllable 2 dB louder;
- never lets a sound be too short: a short lead-in before the word, every vowel at least 80 ms, a first vowel at least
  110 ms, consonants at least 50 ms, and every syllable at least half as loud as the stressed one. Without this the
  voice sometimes swallowed a short first vowel: *aso* came out as "so";
- **By syllable** (`mode=syllables`): says the word syllable by syllable with a short pause, "a … SO". Children hear
  it by tapping the syllable chips on a word card, or the syllables button after Say It!.

Fix a word that still sounds wrong in Teacher Dashboard → Voice check → Word speaker: set its stressed syllable, or
type a "say it like" spelling. `python test_prosody.py` checks that every word in the list gets a correct plan.

## Pace: how fast or slow Giya says a word

Giya's voice is timed in **syllables per second** (Teacher Dashboard → Voice check → Word speaker → *Pace*), and every
word is stretched or shortened inside the voice model to that pace, so long and short words sound equally careful.
The Slow voice multiplies the pace by the slow speed (default 3.0 × 0.75 ≈ 2.25 syllables a second).

Where the numbers come from:

- Adults reading aloud say about **5–8 syllables a second** (English 6.19, Spanish 7.82, Mandarin 5.18 …):
  Pellegrino, F., Coupé, C., & Marsico, E. (2011). A cross-language perspective on speech information rate.
  *Language, 87*(3), 539–558.
- Caregivers **slow down on new words** for young children, and a bigger slow-down predicted better word learning:
  Shi, J., Gu, Y., Grzyb, B., & Vigliocco, G. (2020). Child-directed speech: The impact of variations in speaking rate
  on word learning. *Proceedings of the 42nd Annual Conference of the Cognitive Science Society*.
- iGiya says single new words to young learners, so it starts at about half the adult rate: **3.0**.
- **Best:** record a native speaker (below) and press **Use her pace for Giya's voice**: iGiya measures her own
  syllables per second from the recordings.

## The most accurate voice: native speaker recordings

No AI voice can guarantee the exact pronunciation of every Pangasinan word. In **Voice check → Native speaker
recordings** a native speaker (for example a woman teacher) records each word on the tablet: Record → Stop → listen →
Save. iGiya cuts the silence, evens out the loudness, saves it on the XAMPP computer (`htdocs/igiya/audio/words/`) and
every tablet plays it **before** Giya's AI voice. **Next word to record** jumps to the next word without a recording.
Check doubtful words with native-speaker recordings on Forvo (https://forvo.com/languages/pag/) or in Benton's
*Pangasinan Dictionary*. Record the 35 study words first.

## Giya's woman's voice (on by default)

Meta MMS has one Pangasinan voice, a man's (learned from Bible recordings). iGiya changes it to a woman's voice with
Praat's **Change gender** (Boersma, P., & Weenink, D. Praat: doing phonetics by computer, https://www.fon.hum.uva.nl/praat/;
through Parselmouth: Jadoul, Y., Thompson, B., & de Boer, B. (2018). Introducing Parselmouth: A Python interface to
Praat. *Journal of Phonetics, 71*, 1–15). It (`backend/ai_service/voice_style.py`):

- raises the pitch to **195 Hz**, toward a typical adult female median of about 200 Hz (men about 120 Hz; Titze,
  I. R. (1994). *Principles of Voice Production*);
- moves the formants up **10%**, because women's vocal tracts are shorter (Peterson & Barney, 1952; Hillenbrand et
  al., 1995);
- keeps the Pangasinan sounds, syllables, stress and timing exactly as they were. Giya AI listens to each word after
  the change; if the change made a word unclear, that word keeps Meta's own voice.

`start_ai_service.bat` installs `praat-parselmouth` by itself the first time. Turn it off in Voice check → Word
speaker → **Woman's voice**. Change the pitch with `set IGIYA_WOMAN_PITCH=210` before starting the service.

## The recorded speaker's voice for the other words (optional)

With **Giya's AI voice sounds like the recorded
speaker** turned on, words without a recording are said by the MMS voice changed to sound like the person who
recorded, using kNN-VC (Baas, M., van Niekerk, B., & Kamper, H. (2023). Voice conversion with just nearest neighbors.
*Interspeech 2023*; MIT license). The pronunciation and timing stay those of the MMS word; only the voice changes.

- Needs about **a minute** of recordings to start (5 minutes or more sounds best) and `torchaudio`
  (`setup_ai_service.bat` installs it).
- The first time, the AI service downloads kNN-VC and WavLM from GitHub (about 1.3 GB) and learns her voice (a
  minute or two). Until it is ready, Giya's own voice is used and not saved, so nothing wrong is kept.
- Recording more words makes it learn again by itself. Turn it off with `set IGIYA_TEACHER_VOICE=0`.
- It is an approximation: listen to a few words with a native speaker before using it in class.

## Make recognition more accurate: fine-tune on your own recordings

The study plans to fine-tune MMS on Google Colab. `backend/ai_service/finetune_mms_adapter.py` does it: it trains only
the small Pangasinan adapter on consented recordings (`metadata.csv`: file, text, split), prints word accuracy on the
test recordings **before and after**, and saves a folder. Copy it next to `app.py` and start the service with
`set IGIYA_ASR_MODEL=igiya-mms-pag`. Record the 35 study words several times by several speakers (teachers,
native-speaker reviewers, consenting learners), and keep test speakers out of training.

## Smart Review (AI-assisted practice)

For each word a student has answered, the server computes a **need** score:

`need = 2 × wrong − right + 3 (if the last answer was wrong) + 2 (if the AI pronunciation score is under 70) + 0.2 × days since last practice`

The words with the highest need are practised first (up to 6). If fewer words need practice, new words are added.
A word missed during Smart Review comes back once at the end.

## Test mode (no models)

`start_ai_service_test_mode.bat` starts the service with beeps instead of a voice and a pretend recognizer
(it "hears" the right word whenever the recording isn't silent). Use it to check that the app, XAMPP and the
AI service are connected before downloading the models.

## Troubleshooting

| Problem | Fix |
|---|---|
| This tablet shows **Off** | `start_ai_service.bat` isn't running, or is still starting. Wait for "Application startup complete". |
| **Error** for the voice | No internet on the first start, or `facebook/mms-tts-pag` couldn't load. Run `pip install -r requirements-fallback.txt` in the environment; it then uses the original MMS-TTS files. |
| **Loading…** for a long time | The 4 GB speech model is downloading or loading. The first load can take several minutes. |
| Say It! says "allow the microphone" in Chrome | Browsers only allow the microphone on `http://localhost` or `https`. On tablets, use the Android app. |
| The voice sounds odd for some words | MMS learned Pangasinan from Bible recordings. Record a native speaker for those words (`words.audio_file`); human recordings always play first. |
