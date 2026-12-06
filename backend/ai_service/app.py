"""
iGiya AI service: Meta MMS (Massively Multilingual Speech) for Pangasinan.

  * Text-to-speech  : facebook/mms-tts-pag (VITS)          -> real Pangasinan voice for "Listen"
                      with the word's syllables and stress (prosody.py)
  * Speech-to-text  : facebook/mms-1b-all + "pag" adapter  -> hears Pangasinan in "Say It!"
  * Pronunciation   : acoustic fit of the target word + text match + "did they say another
                      word of the lesson?" -> score 0-100 (scoring.py)

Runs on the XAMPP computer, next to Apache. Only the PHP API talks to it
(it listens on 127.0.0.1, so tablets can't reach it directly):

    tablet  ->  Apache/PHP (api/ai.php)  ->  this service (127.0.0.1:8765)

Start it with start_ai_service.bat (Windows) or:
    python -m uvicorn app:app --host 127.0.0.1 --port 8765

Models download once from Hugging Face the first time (TTS about 150 MB,
speech recognition about 4 GB) and then work offline.
MMS models are licensed CC-BY-NC 4.0 (non-commercial use, e.g. research and school).

Settings (environment variables, all optional):
    IGIYA_AI_FAKE=1          run without the models (beeps and a pretend recognizer) for testing
    IGIYA_LOAD_ASR=0         voice only (weak computer)
    IGIYA_ASR_MODEL=...      a fine-tuned model folder (see finetune_mms_adapter.py)
    IGIYA_CHILD_WARP=0.88    also listen with the voice shifted lower (children's voices); 0 = off
    IGIYA_TEACHER_VOICE=0    never change Giya's voice to the recorded native speaker (style=teacher)
    IGIYA_WOMAN_PITCH=210    woman's voice (woman=1): pitch in Hz; see voice_style.py
    IGIYA_VOICE_CHECK=0      don't listen to Giya's own words before saving them (see Tts.speak)
"""
from __future__ import annotations

import io
import math
import os
import shutil
import subprocess
import threading
import time
import wave
from fractions import Fraction
from pathlib import Path
from typing import Optional

import numpy as np
from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.responses import JSONResponse, Response

import prosody
import voice_style
from scoring import fit_to_letters, log_softmax, plain, score_word, similarity  # noqa: F401  (similarity: used by tests/tools)

LANG = os.getenv("IGIYA_LANG", "pag")                    # ISO 639-3 code: Pangasinan
TTS_MODEL = os.getenv("IGIYA_TTS_MODEL", f"facebook/mms-tts-{LANG}")
ASR_MODEL = os.getenv("IGIYA_ASR_MODEL", "facebook/mms-1b-all")
FAKE = os.getenv("IGIYA_AI_FAKE") == "1"
LOAD_ASR = os.getenv("IGIYA_LOAD_ASR", "1") == "1"       # set 0 on a weak PC to use only the voice
CHILD_WARP = float(os.getenv("IGIYA_CHILD_WARP", "0.88") or 0)
VOICE_CHECK = os.getenv("IGIYA_VOICE_CHECK", "1") != "0"
# Faster Say It!: the second listening pass (the voice shifted lower, for children) runs only when the
# first one is unsure. Mean best log-probability per frame: closer to 0 = surer. 0 = always both passes.
SURE_ENOUGH = float(os.getenv("IGIYA_SURE_ENOUGH", "-0.12") or 0)
# IGIYA_QUANTIZE=1: 8-bit speech recognition (about 2x faster on a CPU, slightly less accurate).
QUANTIZE = os.getenv("IGIYA_QUANTIZE") == "1"
# Takes of a word Giya AI tries, in this order, until the speech recognizer hears the word well
# (score 92 or more, no sound missing); otherwise the best one is kept. Each take:
#   (name, seed offset, how many times longer the lead-in and first sound are, natural)
# "giya"   : iGiya's prosody (stressed syllable longer, child-friendly pace, Voice check expression/rhythm)
# "natural": the MMS voice's own timing, stress and noise settings, as Meta trained it. Sometimes the
#            model's own way is clearer, especially when a word's stress in the word list is unsure.
VOICE_TAKES = [("natural", 0, 1.0, True), ("giya", 0, 1.0, False), ("giya", 7919, 1.6, False),
               ("natural", 104729, 1.6, True), ("giya", 15838, 2.3, False)]
# Words that start with a vowel ("aso", "ama", "ina"): the voice model often swallows a first vowel when nothing
# comes before it ("aso" heard as "so"). These takes say a short carrier word first ("ya aso", as in
# "masantos ya kabwasan"), where the vowel after the word break is said in full, and then cut the word out at its
# first letter, using the model's own sound lengths (exact, no guessing). Tried first for such words.
CARRIER = os.getenv("IGIYA_CARRIER", "ya").strip()
CARRIER_TAKES = [("carrier natural", 0, 1.0, True), ("carrier", 0, 1.0, False), ("carrier", 7919, 1.6, False)]
VOWEL_START = set("aeiouë")
VOICE_GOOD = 92
MAX_AUDIO_BYTES = 3 * 1024 * 1024
TARGET_SR = 16_000
HERE = Path(__file__).resolve().parent
MODEL_DIR = HERE / "models"

app = FastAPI(title="iGiya AI service (Meta MMS)", docs_url=None, redoc_url=None)


# ---------------------------------------------------------------------------
# Audio helpers
# ---------------------------------------------------------------------------
def to_wav_bytes(samples: np.ndarray, sr: int) -> bytes:
    samples = np.asarray(samples, dtype=np.float32).flatten()
    peak = float(np.max(np.abs(samples))) if samples.size else 0.0
    if peak > 0:
        samples = samples / peak * 0.9                    # even loudness
    lead = np.zeros(int(sr * 0.15), dtype=np.float32)     # 150 ms: tablets and browsers often cut the first sound
    tail = np.zeros(int(sr * 0.10), dtype=np.float32)
    samples = np.concatenate([lead, samples, tail])
    pcm = (np.clip(samples, -1, 1) * 32767).astype("<i2")
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    return buf.getvalue()


def polish_voice(samples: np.ndarray, sr: int) -> np.ndarray:
    """Makes Giya's voice sound smooth: cuts the silence and breath noise around the word,
    removes any DC offset, and fades in/out (10 ms) so there is no click at the start or end."""
    x = np.asarray(samples, dtype=np.float32).flatten()
    if not x.size:
        return x
    x = x - float(np.mean(x))
    frame = max(1, int(sr * 0.01))
    n = x.size // frame
    if n > 3:
        rms = np.sqrt(np.mean(x[: n * frame].reshape(n, frame) ** 2, axis=1))
        loud = np.where(rms > max(1e-4, float(rms.max()) * 0.02))[0]   # 2%: keeps soft starts and endings (a-, -s)
        if loud.size:
            start = max(0, (loud[0] - 4) * frame)              # keep 40 ms before the word …
            end = min(x.size, (loud[-1] + 6) * frame)          # … and 60 ms after it
            x = x[start:end]
    fade = min(x.size // 4, int(sr * 0.01))
    if fade > 1:
        ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
        x[:fade] *= ramp
        x[-fade:] *= ramp[::-1]
    return x


def level_db(audio: np.ndarray) -> float:
    """Loudness of the (trimmed) recording in dBFS: about -20 is good, under -35 is too quiet."""
    if not audio.size:
        return -99.0
    rms = float(np.sqrt(np.mean(audio.astype(np.float64) ** 2)))
    return round(20 * np.log10(max(rms, 1e-5)), 1)


def clipped_share(audio: np.ndarray) -> float:
    """Share of samples at full scale (the child was too close to the microphone)."""
    return float(np.mean(np.abs(audio) > 0.98)) if audio.size else 0.0


def decode_audio(data: bytes) -> np.ndarray:
    """Any recording (WAV from the app; also OGG/FLAC, or WebM/MP4 if ffmpeg is installed)
    -> mono float32 at 16 kHz."""
    audio, sr = None, None
    try:
        import soundfile as sf
        audio, sr = sf.read(io.BytesIO(data), dtype="float32", always_2d=True)
        audio = audio.mean(axis=1)
    except Exception:
        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            raise HTTPException(415, "Unsupported audio. Send WAV, or install ffmpeg for other formats.")
        p = subprocess.run([ffmpeg, "-v", "error", "-i", "pipe:0", "-ac", "1", "-ar", str(TARGET_SR), "-f", "f32le", "pipe:1"],
                           input=data, capture_output=True, timeout=30)
        if p.returncode != 0:
            raise HTTPException(415, "Could not read the recording.")
        audio, sr = np.frombuffer(p.stdout, dtype=np.float32), TARGET_SR
    if sr != TARGET_SR:
        from math import gcd
        from scipy.signal import resample_poly
        g = gcd(int(sr), TARGET_SR)
        audio = resample_poly(audio, TARGET_SR // g, int(sr) // g).astype(np.float32)
    audio = audio - float(np.mean(audio)) if audio.size else audio   # cheap tablet mics often add DC offset
    # trim silence at both ends (keep 100 ms so the first consonant is not cut)
    if audio.size:
        level = np.abs(audio)
        thr = max(0.02 * float(level.max()), 1e-4)
        idx = np.where(level > thr)[0]
        if idx.size:
            audio = audio[max(0, idx[0] - 1600): idx[-1] + 1600]
    return audio.astype(np.float32)


def child_warp(audio: np.ndarray, alpha: float) -> np.ndarray:
    """Shifts a voice's pitch AND formants down by `alpha` (0.88 = 12 % lower), like an older
    speaker. MMS learned mostly from adult voices; children's higher formants are a known cause of
    recognition errors (Bhardwaj et al., 2022). Simple frequency warping, as in VTLN."""
    from scipy.signal import resample_poly
    f = Fraction(1 / alpha).limit_denominator(50)
    return resample_poly(audio, f.numerator, f.denominator).astype(np.float32)


# ---------------------------------------------------------------------------
# Models (loaded in the background so the service answers right away)
# ---------------------------------------------------------------------------
class Status:
    def __init__(self, name: str):
        self.name, self.state, self.detail = name, "waiting", ""

    def as_dict(self):
        return {"state": self.state, "detail": self.detail}


tts_status, asr_status = Status("tts"), Status("asr")


class Tts:
    def __init__(self):
        self.lock = threading.Lock()
        self.mode = None
        self.sr = 16_000
        self.letters = None

    def load(self):
        tts_status.state = "loading"
        if FAKE:
            self.mode = "fake"
            tts_status.state, tts_status.detail = "ready", "test mode (beeps)"
            return
        try:
            import torch  # noqa: F401
            from transformers import AutoTokenizer, VitsModel
            self.tok = AutoTokenizer.from_pretrained(TTS_MODEL, cache_dir=MODEL_DIR)
            self.model = VitsModel.from_pretrained(TTS_MODEL, cache_dir=MODEL_DIR).eval()
            self.sr = int(self.model.config.sampling_rate)
            self.hop = int(np.prod(getattr(self.model.config, "upsample_rates", [8, 8, 2, 2])))
            try:   # the letters the Pangasinan voice knows (single characters in its vocabulary)
                self.letters = {k for k in self.tok.get_vocab() if len(k) == 1 and k.isalpha()}
            except Exception:
                self.letters = None
            self.mode = "transformers"
            tts_status.state, tts_status.detail = "ready", TTS_MODEL
            return
        except Exception as e1:  # model not on the Hub or transformers missing: try the original MMS files
            first_error = e1
        try:
            from ttsmms import TTS, download
            MODEL_DIR.mkdir(parents=True, exist_ok=True)
            self.ttsmms = TTS(download(LANG, str(MODEL_DIR)))
            self.sr = int(getattr(self.ttsmms, "sampling_rate", 16_000))
            self.mode = "ttsmms"
            tts_status.state, tts_status.detail = "ready", f"MMS-TTS {LANG} (ttsmms)"
        except Exception as e2:
            tts_status.state = "error"
            tts_status.detail = f"Could not load the Pangasinan voice: {first_error} / {e2}"

    def fit_to_model(self, text: str) -> str:
        """Spells the word with letters the Pangasinan voice model knows (see scoring.fit_to_letters)."""
        return fit_to_letters(text, self.letters)

    # -- one synthesis -------------------------------------------------------
    def _vits(self, text: str, rate: float, seed: int, noise, rhythm, stressed_letters: list[int],
              n_syllables: int = 1, syl_rate: Optional[float] = None, first_boost: float = 1.0,
              first_index: Optional[int] = None):
        """Runs the VITS voice. Returns (waveform, frames per token, token position of each letter or None).
        The stressed vowel is held longer INSIDE the model (its duration predictor), so the word
        keeps a natural sound instead of being stretched afterwards. With syl_rate, every duration is
        then scaled so the word lasts n_syllables / syl_rate seconds before the speed setting (rate)."""
        import torch
        inputs = self.tok(text, return_tensors="pt")
        n_tok = int(inputs["input_ids"].shape[1])
        positions = prosody.token_positions(len(text), n_tok)
        stressed_tokens = [positions[i] for i in stressed_letters] if positions else []
        floor = prosody.duration_floor(text, positions, n_tok, first_boost, first_index)
        weights = prosody.pace_weights(text, positions, n_tok)
        captured = {}
        mask_t = inputs.get("attention_mask")

        def hook(_module, _args, output):
            out = output.clone()
            if stressed_tokens:
                out[..., stressed_tokens] += math.log(prosody.STRESS_LENGTH)
            if syl_rate:
                m = mask_t.to(out.dtype).reshape(out.shape) if mask_t is not None else torch.ones_like(out)
                frames_now = float((torch.exp(out) * m).sum())
                if weights is not None and weights.size == out.shape[-1]:
                    # slow down mostly on the vowels, as people do when speaking to children
                    target = max(prosody.MIN_WORD_SECONDS, n_syllables / float(syl_rate)) * self.sr / self.hop
                    flat = out.detach().reshape(-1).cpu().numpy()
                    new = prosody.paced_durations(flat, weights, target)
                    out = torch.as_tensor(new, dtype=out.dtype).reshape(out.shape)
                else:
                    out = out + prosody.pace_shift(frames_now, n_syllables, syl_rate, self.sr, self.hop)
            # Never too short: a lead-in before the word and a minimum length for each sound,
            # so a short first vowel is not swallowed ("aso" said as "so").
            if floor.size == out.shape[-1]:
                out = torch.maximum(out, torch.as_tensor(floor, dtype=out.dtype).reshape([1] * (out.dim() - 1) + [-1]))
            captured["log_duration"] = out.detach()
            return out

        saved = {k: getattr(self.model, k, None) for k in ("speaking_rate", "noise_scale", "noise_scale_duration")}
        self.model.speaking_rate = rate
        if noise is not None and saved["noise_scale"] is not None:
            self.model.noise_scale = float(noise)
        if rhythm is not None and saved["noise_scale_duration"] is not None:
            self.model.noise_scale_duration = float(rhythm)
        handle = self.model.duration_predictor.register_forward_hook(hook)
        torch.manual_seed(int(seed))               # same word + seed -> same sound every time
        try:
            with torch.no_grad():
                wav = self.model(**inputs).waveform[0].cpu().numpy()
        finally:
            handle.remove()
            for k, v in saved.items():
                if v is not None:
                    setattr(self.model, k, v)
        frames = None
        if "log_duration" in captured:
            mask = inputs.get("attention_mask")
            m = mask[0].cpu().numpy() if mask is not None else np.ones(n_tok)
            frames = np.ceil(np.exp(captured["log_duration"][0, 0].cpu().numpy()) * m / rate)
            if abs(frames.sum() * self.hop - wav.size) > 0.05 * max(1, wav.size):
                frames = None                      # the model works differently than expected: no spans
        return wav, frames, positions

    def speak(self, text: str, slow: bool, speed: Optional[float] = None, seed: int = 0,
              noise: Optional[float] = None, rhythm: Optional[float] = None,
              word: str = "", syllables: str = "", stress: Optional[int] = None, mode: str = "word",
              syl_rate: Optional[float] = None, style: str = "mms", ref_dir: str = "",
              woman: bool = False) -> tuple[bytes, str, dict]:
        """text: what to read (the word, or the teacher's "say it like" spelling).
        word/syllables/stress: from the word list (aso, a-so, 2), used to say the stressed syllable right.
        mode: "word" (normal) or "syllables" (a … SO, a pause between syllables).
        speed: 1.0 normal, lower is slower (Voice check); without it, slow=True uses 0.75.
        seed: the same seed always gives the same sound ("Remake this word" picks a new one).
        noise ("expression") and rhythm are the VITS noise scales (Voice check).
        syl_rate: pace in syllables per second at speed 1.0 (prosody.py; Voice check).
        style "teacher": the voice is changed to sound like the native speaker recorded in Voice check
        (recordings in ref_dir). woman: otherwise a woman's voice (voice_style.py).
        Before the word is used, Giya AI LISTENS to it, in the final voice (woman's / teacher's), with
        the speech recognizer and the same scoring as Say It!. If it isn't heard well (for example "so"
        for "aso": the first vowel swallowed), other takes are tried (VOICE_TAKES: iGiya's prosody and
        the model's natural reading, longer first sounds, other seeds), and the clearest one is kept.
        Returns (WAV, the voice really used: "teacher", "woman" or "mms", the check's result)."""
        rate = float(speed) if speed else (0.75 if slow else 1.0)
        rate = min(1.6, max(0.4, rate))
        if self.mode is None:
            raise HTTPException(503, f"Voice not ready: {tts_status.state} {tts_status.detail}")
        say_as = text if word and plain(text) != plain(word) else None
        keep = "".join(c for c in "ë" if c in (self.letters or ()))       # Pangasinan schwa, if the voice knows it
        plan = prosody.make_plan(word or text, syllables or None, stress, say_as or (text if not word else None),
                                 self.fit_to_model, keep)
        if mode == "syllables" and len(plan.syllables) <= 1:
            mode = "word"
        n_syl = prosody.count_syllables(plan)
        check = {"checked": False}
        listen = VOICE_CHECK and mode == "word" and asr.ready and not FAKE and " " not in plan.text
        best = None
        takes = list(VOICE_TAKES)
        if CARRIER and mode == "word" and plan.text[:1].lower() in VOWEL_START and " " not in plan.text:
            takes = CARRIER_TAKES + takes              # "aso": first try it after "ya", then the usual takes
        for i, (name, offset, boost, natural) in enumerate(takes if listen else takes[:1]):
            raw, raw_sr, _ = self._speak_plan(plan, mode, rate, (seed + offset) % 2_000_000_000, noise, rhythm, n_syl,
                                              syl_rate, first_boost=boost, natural=natural and mode == "word",
                                              carrier=name.startswith("carrier"))
            if raw is None:                                # test mode: already a finished WAV
                return raw_sr, "mms", check
            take, sr, used = self._restyle(raw, raw_sr, style, ref_dir, woman)
            if not listen:
                best = (take, sr, used)
                break
            result = self._listen(take, sr, plan.text)
            result.update(take=i + 1, kind=name, checked=True)
            if best is None or (not result["missing"], result["score"]) > (not check["missing"], check["score"]):
                best, check, best_raw = (take, sr, used), result, (raw, raw_sr)
            if result["score"] >= VOICE_GOOD and not result["missing"]:
                break
        if listen and best[2] != "mms" and (check["missing"] or check["score"] < 80):
            # Accuracy first: if the woman's (or teacher's) voice made the word unclear and Meta's own
            # voice is clearly better, this word keeps Meta's own voice.
            plain_check = self._listen(best_raw[0], best_raw[1], plan.text)
            if (not plain_check["missing"], plain_check["score"]) > (not check["missing"], check["score"] + 10):
                plain_check.update(take=check["take"], kind=check["kind"] + " (original voice: clearer)", checked=True)
                best, check = (best_raw[0], best_raw[1], "mms"), plain_check
        wav, sr, used = best
        return to_wav_bytes(polish_voice(wav, sr), sr), used, check   # polish trims only the ends

    @staticmethod
    def _restyle(wav: np.ndarray, sr: int, style: str, ref_dir: str, woman: bool):
        """The word in the voice asked for: the recorded teacher's, a woman's, or MMS's own."""
        if style == "teacher" and ref_dir:
            changed = teacher_voice.convert(wav, sr, ref_dir)
            if changed is not None:
                return changed, teacher_voice.SR, "teacher"
        if woman:
            changed = voice_style.to_woman(wav, sr)
            if changed is not None:
                return changed, sr, "woman"
        return wav, sr, "mms"

    @staticmethod
    def _listen(wav: np.ndarray, sr: int, target: str) -> dict:
        """What the speech recognizer hears in Giya's own word: score 0-100 and a missing sound or
        other word it heard instead ("so" for "aso"), like Say It! for a child."""
        audio = polish_voice(wav, sr)
        if sr != TARGET_SR:
            from math import gcd
            from scipy.signal import resample_poly
            g = gcd(int(sr), TARGET_SR)
            audio = resample_poly(audio, TARGET_SR // g, int(sr) // g).astype(np.float32)
        try:
            text, _conf, logp = asr.transcribe(audio, target, child=False)   # an adult voice: no child warp (faster)
        except HTTPException:
            return {"score": 100, "missing": "", "heard": ""}
        if logp is None:
            return {"score": 100, "missing": "", "heard": text}
        ws = score_word(logp, asr.blank, asr.encode, text, target, "", [], asr.silence_ids)
        return {"score": ws.score, "missing": ws.heard_word, "heard": text}

    def _carrier_word(self, plan, rate, seed, noise, rhythm, n_syl, syl_rate, first_boost, natural):
        """Says CARRIER + the word ("ya aso") and cuts the word out at the blank just before its first letter, from
        the model's own sound lengths. The stressed syllable is still held longer inside the model. None when the
        model's tokens don't line up with the letters (then the plain word is used)."""
        pre = self.fit_to_model(CARRIER) + " "
        text = pre + plan.text
        stressed = [] if natural else [i + len(pre) for i in plan.stressed_vowels()]
        wav, frames, positions = self._vits(text, rate, seed, noise, rhythm, stressed, n_syl + 1, syl_rate, first_boost,
                                            first_index=len(pre))
        if frames is None or positions is None or len(positions) <= len(pre):
            return None
        start_token = max(0, positions[len(pre)] - 1)            # the blank right before the word's first letter
        start = int(frames[:start_token].sum()) * self.hop
        if start <= 0 or start >= wav.size - self.sr // 10:
            return None
        word = wav[start:].astype(np.float32).copy()
        fade = min(word.size, int(self.sr * 0.006))               # 6 ms: no click where it was cut
        word[:fade] *= np.linspace(0.0, 1.0, fade, dtype=np.float32)
        return word

    def _speak_plan(self, plan, mode, rate, seed, noise, rhythm, n_syl, syl_rate, first_boost: float = 1.0,
                    natural: bool = False, carrier: bool = False):
        """Returns (samples, sample rate, False), or (None, finished test-mode WAV, False).
        natural: the model's own timing, stress and noise (only the minimum sound lengths are kept).
        carrier: say "ya <word>" and keep only the word (see CARRIER); falls back to the plain word."""
        if natural:
            noise = rhythm = syl_rate = None
        with self.lock:
            if self.mode == "fake":
                beeps = [plan.text] if mode == "word" else plan.syllables
                gap = np.zeros(int(self.sr * prosody.SYLLABLE_PAUSE), dtype=np.float32)
                out = []
                for i, s in enumerate(beeps):
                    n = int(self.sr * (0.15 + 0.08 * len(s)) / rate)
                    t = np.arange(n) / self.sr
                    amp = 0.45 if (mode == "syllables" and i == plan.stress) else 0.3
                    out += ([gap] if i else []) + [amp * np.sin(2 * np.pi * 440 * t).astype(np.float32)]
                return None, to_wav_bytes(np.concatenate(out), self.sr), False

            if self.mode == "transformers" and carrier and CARRIER:
                cut = self._carrier_word(plan, rate, seed, noise, rhythm, n_syl, syl_rate, first_boost, natural)
                if cut is not None:
                    return cut, self.sr, False
            if self.mode == "transformers":
                wav, frames, positions = self._vits(plan.text, rate, seed, noise, rhythm,
                                                    [] if natural else plan.stressed_vowels(), n_syl, syl_rate, first_boost)
                if frames is not None and positions is not None and len(plan.syllables) > 1:
                    spans = prosody.syllable_sample_spans(frames, positions, plan.char_ranges(), self.hop)
                    if plan.stress is not None and not natural:
                        wav = prosody.emphasize(wav, spans[plan.stress], self.sr)
                    wav = prosody.balance(wav, spans, self.sr)       # the unstressed "a" of a-SO stays clear
                    if mode == "syllables":
                        wav = prosody.split_with_pauses(wav, spans, self.sr)
                return wav, self.sr, False

            # ttsmms (original MMS files): no access to the letter durations, so stress is only made
            # louder, and "syllables" mode reads each syllable on its own.
            def synth(t: str) -> np.ndarray:
                out = self.ttsmms.synthesis(t)
                w, sr = np.asarray(out["x"], dtype=np.float32).flatten(), int(out["sampling_rate"])
                self.sr = sr
                # ttsmms has no speed option: stretch to the pace (syllables per second) and speed
                want = rate
                if syl_rate and w.size:
                    want = rate * (w.size / sr) / max(prosody.MIN_WORD_SECONDS, n_syl / float(syl_rate))
                    want = min(2.0, max(0.4, want))
                if abs(want - 1.0) > 0.01 and w.size:
                    from scipy.signal import resample
                    w = resample(w, int(w.size / want)).astype(np.float32)
                return w
            if mode == "syllables":
                pieces = [polish_voice(synth(s), self.sr) for s in plan.syllables]
                if plan.stress is not None:
                    p = pieces[plan.stress]
                    pieces[plan.stress] = prosody.emphasize(p, (0, p.size), self.sr)
                spans, pos = [], 0
                for p in pieces:
                    spans.append((pos, pos + p.size))
                    pos += p.size
                wav = prosody.split_with_pauses(np.concatenate(pieces), spans, self.sr)
                return wav, self.sr, False
            return synth(plan.text), self.sr, False


class Asr:
    def __init__(self):
        self.lock = threading.Lock()
        self.ready = False
        self.letters = None
        self.blank = 0
        self.silence_ids: list[int] = []

    def load(self):
        if not LOAD_ASR:
            asr_status.state, asr_status.detail = "off", "IGIYA_LOAD_ASR=0"
            return
        asr_status.state = "loading"
        if FAKE:
            self.ready = True
            asr_status.state, asr_status.detail = "ready", "test mode (pretend recognizer)"
            return
        try:
            import torch  # noqa: F401
            from transformers import AutoProcessor, Wav2Vec2ForCTC
            local = Path(ASR_MODEL).is_dir()     # a fine-tuned model folder already has the Pangasinan adapter
            kw = {} if local else {"target_lang": LANG, "ignore_mismatched_sizes": True}
            self.processor = AutoProcessor.from_pretrained(ASR_MODEL, cache_dir=MODEL_DIR, **({} if local else {"target_lang": LANG}))
            self.model = Wav2Vec2ForCTC.from_pretrained(ASR_MODEL, cache_dir=MODEL_DIR, **kw).eval()
            if not local:
                self.processor.tokenizer.set_target_lang(LANG)
                self.model.load_adapter(LANG)
            else:
                try:   # a saved MMS tokenizer keeps every language's letters: pick Pangasinan
                    self.processor.tokenizer.set_target_lang(LANG)
                except Exception:
                    pass
            tok = self.processor.tokenizer
            self.vocab = tok.get_vocab()
            self.blank = int(tok.pad_token_id)
            self.delim = getattr(tok, "word_delimiter_token", "|") or "|"
            self.letters = {k for k in self.vocab if len(k) == 1 and k.isalpha()}
            # "|", <s>, </s>, <unk>, ' … only mark where speech starts and ends: silence when scoring one word
            self.silence_ids = [i for k, i in self.vocab.items()
                                if i != self.blank and (k == self.delim or not (len(k) == 1 and k.isalpha()))]
            import torch
            if QUANTIZE:
                self.model = torch.quantization.quantize_dynamic(self.model, {torch.nn.Linear}, dtype=torch.qint8)
            # Warm-up: the very first recognition is slow (memory, kernels); do it now, not on a child.
            with torch.inference_mode():
                self._logits(np.zeros(TARGET_SR, dtype=np.float32))
            self.ready = True
            asr_status.state, asr_status.detail = "ready", f"{ASR_MODEL}" + ("" if local else f" + {LANG} adapter") \
                + (" (8-bit)" if QUANTIZE else "")
        except Exception as e:
            asr_status.state, asr_status.detail = "error", f"Could not load speech recognition: {e}"

    def encode(self, text: str) -> list[int]:
        """A word as the model's letter ids ('|' between words), for scoring."""
        t = fit_to_letters(plain(text), self.letters)
        return [self.vocab[self.delim if c == " " else c] for c in t if (self.delim if c == " " else c) in self.vocab]

    def _logits(self, audio: np.ndarray) -> np.ndarray:
        import torch
        inputs = self.processor(audio, sampling_rate=TARGET_SR, return_tensors="pt")
        with torch.inference_mode():
            return self.model(**inputs).logits[0].cpu().numpy()

    def transcribe(self, audio: np.ndarray, expected: str = "", child: bool = True) -> tuple[str, float, Optional[np.ndarray]]:
        """What MMS heard, its confidence (0-1), and the letter log-probabilities (for scoring).
        Listens to the recording as it is and, for children's voices, shifted a little lower
        (IGIYA_CHILD_WARP); keeps the version the model is surest about (it does not look at
        the target word when choosing, so it can't make a wrong word pass)."""
        if not self.ready:
            raise HTTPException(503, f"Speech recognition not ready: {asr_status.state} {asr_status.detail}")
        if FAKE:
            # Pretend: loud enough -> heard the word; quiet -> heard nothing.
            loud = float(np.sqrt(np.mean(audio ** 2))) if audio.size else 0.0
            return (plain(expected) if loud > 0.01 else ""), (0.9 if loud > 0.01 else 0.0), None
        warp = child and 0.5 < CHILD_WARP < 1.0
        best = None
        with self.lock:
            for i, v in enumerate([audio, None] if warp else [audio]):
                if i == 1:
                    if SURE_ENOUGH and best[0] >= SURE_ENOUGH:
                        break                                       # sure enough already: answer sooner
                    v = child_warp(audio, CHILD_WARP)
                logp = log_softmax(self._logits(v))
                sureness = float(logp.max(axis=-1).mean())          # mean best log-probability per frame
                if best is None or sureness > best[0]:
                    best = (sureness, logp)
        logp = best[1]
        ids = logp.argmax(axis=-1)
        text = self.processor.decode(ids)                           # merges repeats, drops blanks
        keep = ids != self.blank
        conf = float(np.exp(logp.max(axis=-1)[keep]).mean()) if bool(keep.any()) else 0.0
        return text.strip(), conf, logp


class TeacherVoice:
    """Makes Giya's AI voice sound like the native speaker recorded in Voice check (for example a
    female teacher), for the words she has not recorded yet. kNN-VC (Baas, van Niekerk & Kamper,
    2023, "Voice conversion with just nearest neighbors", Interspeech; MIT license) replaces each
    20 ms of the MMS voice with the most similar sounds from her recordings, so the Pangasinan
    pronunciation and timing stay those of the MMS word while the voice becomes hers.
    About a minute of recordings is enough to start; 5 minutes or more sounds best.
    The first use downloads kNN-VC and WavLM (about 1.3 GB) from GitHub; needs torchaudio.
    Anything that fails leaves Giya's normal voice (and ai.php then doesn't save that voice)."""

    SR = 16_000
    MIN_SECONDS = 45.0

    def __init__(self):
        self.lock = threading.Lock()
        self.model = None
        self.matching = None
        self.signature = None
        self.building = False
        self.state, self.detail = ("off", "IGIYA_TEACHER_VOICE=0") if os.getenv("IGIYA_TEACHER_VOICE") == "0" else ("idle", "")

    @staticmethod
    def _folder(ref_dir: str) -> Optional[Path]:
        p = Path(ref_dir).resolve()
        # Only the recordings folder of the iGiya server (…/igiya/audio/words), nothing else on the computer.
        if p.name != "words" or p.parent.name != "audio" or not p.is_dir():
            return None
        return p

    @staticmethod
    def _files(folder: Path) -> list[Path]:
        return sorted(f for f in folder.iterdir() if f.suffix.lower() in (".wav", ".flac", ".ogg") and f.is_file())

    def _build(self, folder: Path, signature):
        try:
            import torch
            import soundfile as sf
            from scipy.signal import resample_poly
            from math import gcd
            if self.model is None:
                self.detail = "downloading kNN-VC (first time only)"
                self.model = torch.hub.load("bshall/knn-vc", "knn_vc", prematched=True, trust_repo=True, pretrained=True,
                                            device="cpu")
            refs, seconds = [], 0.0
            for f in self._files(folder):
                x, sr = sf.read(str(f), dtype="float32", always_2d=True)
                x = x.mean(axis=1)
                if sr != self.SR:
                    g = gcd(int(sr), self.SR)
                    x = resample_poly(x, self.SR // g, int(sr) // g).astype(np.float32)
                seconds += x.size / self.SR
                refs.append(torch.from_numpy(np.ascontiguousarray(x)))
            if seconds < self.MIN_SECONDS:
                self.state, self.detail = "waiting", f"{seconds:.0f} s of recordings; needs {self.MIN_SECONDS:.0f} s"
                return
            self.detail = f"learning the voice from {len(refs)} recordings ({seconds:.0f} s)"
            matching = self.model.get_matching_set(refs)
            with self.lock:
                self.matching, self.signature = matching, signature
            self.state, self.detail = "ready", f"{len(refs)} recordings, {seconds:.0f} s"
        except Exception as e:
            self.state, self.detail = "error", f"Could not prepare the teacher's voice: {e}"
        finally:
            self.building = False

    def convert(self, wav: np.ndarray, sr: int, ref_dir: str) -> Optional[np.ndarray]:
        """The word in the teacher's voice (16 kHz), or None when not ready (Giya's normal voice is used)."""
        if self.state == "off":
            return None
        folder = self._folder(ref_dir)
        if folder is None:
            self.state, self.detail = "error", f"Not the iGiya recordings folder: {ref_dir}"
            return None
        files = self._files(folder)
        signature = tuple((f.name, f.stat().st_size) for f in files)
        if signature != self.signature and not self.building:
            # New or changed recordings: learn the voice again in the background, keep answering meanwhile.
            self.building, self.state = True, "preparing"
            threading.Thread(target=self._build, args=(folder, signature), daemon=True).start()
        if self.matching is None:
            return None
        try:
            import torch
            x = np.asarray(wav, dtype=np.float32).flatten()
            if sr != self.SR:
                from math import gcd
                from scipy.signal import resample_poly
                g = gcd(int(sr), self.SR)
                x = resample_poly(x, self.SR // g, int(sr) // g).astype(np.float32)
            with self.lock:
                query = self.model.get_features(torch.from_numpy(np.ascontiguousarray(x)))
                out = self.model.match(query, self.matching, topk=4)
            return out.cpu().numpy().astype(np.float32).flatten()
        except Exception as e:
            self.state, self.detail = "error", f"Voice change failed: {e}"
            return None

    def as_dict(self):
        return {"state": self.state, "detail": self.detail}


teacher_voice = TeacherVoice()
tts, asr = Tts(), Asr()


@app.on_event("startup")
def _load_models():
    def run():
        tts.load()      # small: ready in seconds (after the first download)
        asr.load()      # big: can take a few minutes the first time
    threading.Thread(target=run, daemon=True).start()


# ---------------------------------------------------------------------------
# Endpoints (called by backend/igiya/api/ai.php)
# ---------------------------------------------------------------------------
@app.get("/health")
def health():
    woman = ({"state": "ready", "detail": f"Praat Change gender, {voice_style.WOMAN_PITCH:.0f} Hz"} if voice_style.available()
             else {"state": "missing", "detail": voice_style.problem()})
    return {"ok": True, "lang": LANG, "fake": FAKE, "child_warp": CHILD_WARP,
            "tts": tts_status.as_dict(), "asr": asr_status.as_dict(), "teacher_voice": teacher_voice.as_dict(),
            "woman_voice": woman}


@app.get("/tts")
def speak(text: str = Query(..., min_length=1, max_length=120), slow: int = 0,
          speed: Optional[float] = Query(None, ge=0.4, le=1.6), seed: int = Query(0, ge=0, le=2_000_000_000),
          noise: Optional[float] = Query(None, ge=0.1, le=1.2), rhythm: Optional[float] = Query(None, ge=0.1, le=1.5),
          word: str = Query("", max_length=120), syllables: str = Query("", max_length=160),
          stress: Optional[int] = Query(None, ge=1, le=12), mode: str = Query("word", pattern="^(word|syllables)$"),
          syl_rate: Optional[float] = Query(None, ge=1.0, le=8.0), style: str = Query("mms", pattern="^(mms|teacher)$"),
          ref_dir: str = Query("", max_length=400), woman: int = Query(0, ge=0, le=1)):
    t0 = time.time()
    wav, used, check = tts.speak(text, bool(slow), speed, seed, noise, rhythm, word=word, syllables=syllables, stress=stress,
                                 mode=mode, syl_rate=syl_rate, style=style, ref_dir=ref_dir, woman=bool(woman))
    # X-Igiya-Fake: test-mode beeps must never be saved as the word's voice (ai.php checks it).
    # X-Igiya-Style: the voice really used (teacher / woman / mms); ai.php doesn't save a voice that
    # isn't the one asked for (the teacher's voice still being learned, Parselmouth missing).
    return Response(wav, media_type="audio/wav",
                    headers={"X-Seconds": f"{time.time() - t0:.2f}", "X-Igiya-Fake": "1" if tts.mode == "fake" else "0",
                             "X-Igiya-Style": used,
                             # what the recognizer heard in this word: "92 aso take 1" (Voice check / troubleshooting)
                             "X-Igiya-Check": (f"{check['score']} {check['heard'] or '-'} take {check['take']}"
                                               if check.get("checked") else "not checked"),
                             # the woman's/teacher's voice was asked for, but Meta's own was clearly clearer
                             "X-Igiya-Clearer-Original": "1" if "original voice" in str(check.get("kind", "")) else "0"})


@app.get("/syllable_voice")
def syllable_voice_endpoint(plan: str = Query(..., max_length=6000), syl_rate: float = Query(3.0, ge=1.0, le=8.0),
                            speed: float = Query(1.0, ge=0.3, le=1.6), mode: str = Query("word", pattern="^(word|syllables)$")):
    """A word built from a native speaker's recorded syllables (syllable_voice.py).
    plan: JSON {"words": [[path, path], [path]], "stress": 2} from ai.php (paths in igiya/audio/syllables)."""
    import json
    import syllable_voice as sv
    try:
        data = json.loads(plan)
        groups = [[Path(p) for p in w] for w in data.get("words", [])]
        stress = data.get("stress")
    except Exception:
        raise HTTPException(400, "Bad plan.")
    if not groups or any(not sv.allowed(p) for w in groups for p in w):
        raise HTTPException(404, "A syllable recording is missing.")
    words = [[sv.load(p) for p in w] for w in groups]
    wav = sv.build(words, int(stress) if stress else None, syl_rate, speed, mode)
    return Response(to_wav_bytes(wav, sv.SR), media_type="audio/wav", headers={"X-Igiya-Style": "syllables"})


async def _read_audio(request: Request) -> np.ndarray:
    data = await request.body()
    if not data:
        raise HTTPException(400, "No recording received.")
    if len(data) > MAX_AUDIO_BYTES:
        raise HTTPException(413, "Recording too long.")
    audio = decode_audio(data)
    if audio.size < TARGET_SR * 0.15:
        raise HTTPException(422, "The recording is too short. Hold the mic button and say the word.")
    return audio[: TARGET_SR * 10]                        # never more than 10 seconds


@app.post("/asr")
async def recognize(request: Request):
    audio = await _read_audio(request)
    text, conf, _ = asr.transcribe(audio)
    return {"ok": True, "text": text, "confidence": round(conf, 3)}


@app.post("/score")
async def score(request: Request, expected: str = Query(..., min_length=1, max_length=80), pass_score: int = 75,
                also: str = Query("", max_length=120), others: str = Query("", max_length=2000)):
    """Pronunciation score 0-100 for the target word (or its "say it like" form).
    others = similar words of the lesson, comma-separated: if one of them fits the recording
    clearly better, the child said that word, and the score stays under the pass score."""
    audio = await _read_audio(request)
    loud = level_db(audio)
    text, conf, logp = asr.transcribe(audio, expected)
    other_words = [w.strip() for w in others.split(",") if w.strip()][:40]
    if logp is None:                                       # test mode: text only
        value = int(round(100 * similarity(text, expected, also)))
        result = {"score": value, "acoustic": None, "text_match": round(value / 100, 3), "heard_word": "", "details": {}}
    else:
        ws = score_word(logp, asr.blank, asr.encode, text, expected, also, other_words, asr.silence_ids)
        value = ws.score
        if ws.heard_word:
            value = min(value, max(0, pass_score - 1))
        result = {"score": value, "acoustic": ws.acoustic, "text_match": ws.text, "heard_word": ws.heard_word,
                  "details": ws.details}
    hint = ""
    if loud < -42:
        hint = "too_quiet"
    elif clipped_share(audio) > 0.01:
        hint = "too_loud"
    elif audio.size < TARGET_SR * 0.3:
        hint = "too_short"
    return {"ok": True, "heard": text, **result, "passed": result["score"] >= pass_score,
            "confidence": round(conf, 3), "level_db": loud, "seconds": round(audio.size / TARGET_SR, 2), "hint": hint}


def _score_audio(audio: np.ndarray, expected: str, others: list[str], pass_score: int) -> dict:
    text, _conf, logp = asr.transcribe(audio, expected)
    if logp is None:
        return {"heard": text, "score": int(round(100 * similarity(text, expected))), "heard_word": ""}
    ws = score_word(logp, asr.blank, asr.encode, text, expected, "", others, asr.silence_ids)
    value = min(ws.score, max(0, pass_score - 1)) if ws.heard_word else ws.score
    return {"heard": text, "score": value, "acoustic": ws.acoustic, "heard_word": ws.heard_word}


@app.get("/selftest")
def selftest(words: str = Query("aso,baso,asin,ama,ina,manok,mata,pusa", max_length=400), woman: int = 1,
             pass_score: int = Query(75, ge=40, le=95)):
    """Calibration check, open it in a browser on the XAMPP computer: http://127.0.0.1:8765/selftest
    Giya says each word (her own voice), then Say It! scoring listens to it:
      * as the right word      -> should score high (passed),
      * as each OTHER word     -> should score low (another word was said).
    The voice is clearer than a child's, so this checks the pipeline, not the children: the pass
    score itself is set from real tests in Teacher Dashboard -> Voice check."""
    if not asr.ready or tts.mode is None:
        raise HTTPException(503, f"Not ready yet: voice {tts_status.state}, recognition {asr_status.state}")
    ws = [w.strip() for w in words.split(",") if plain(w)][:12]
    rows, right, wrong = [], [], []
    for w in ws:
        wav, used, check = tts.speak(w, False, word=w, woman=bool(woman))
        audio = decode_audio(wav)
        others = [o for o in ws if o != w]
        own = _score_audio(audio, w, others, pass_score)
        right.append(own["score"])
        as_other = []
        for o in others:
            r = _score_audio(audio, o, [x for x in ws if x != o], pass_score)
            wrong.append(r["score"])
            as_other.append({"target": o, "score": r["score"], "heard_word": r["heard_word"]})
        worst = max(as_other, key=lambda r: r["score"]) if as_other else None
        rows.append({"word": w, "voice": used, "voice_takes": check.get("take"), "heard": own["heard"], "score": own["score"], "acoustic": own.get("acoustic"),
                     "passed": own["score"] >= pass_score, "highest_wrong": worst})
    low_right = min(right) if right else None
    high_wrong = max(wrong) if wrong else None
    return {"ok": True, "test_mode": FAKE, "pass_score": pass_score, "words": rows,
            "lowest_right_score": low_right, "highest_wrong_score": high_wrong,
            "all_right_passed": all(r["passed"] for r in rows),
            "no_wrong_passed": high_wrong is None or high_wrong < pass_score,
            "note": "Giya's own voice. Real children score lower: set the pass score from real tests in Voice check."}


@app.exception_handler(HTTPException)
async def _http_error(_, exc: HTTPException):
    return JSONResponse({"ok": False, "error": exc.detail}, status_code=exc.status_code)
