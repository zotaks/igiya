"""
Syllable voice: a word built from a native speaker's recorded SYLLABLES (the most accurate voice
after a recording of the whole word). See backend/igiya/api/syllables_lib.php for how the
syllables are recorded and chosen.

What a good teacher does when saying a new word to a young child, and what this file copies:
  * every sound is a real Pangasinan sound (the speaker's own recordings: nothing is "guessed"),
  * the syllables come in the word list's order (a-so) with smooth joins (20 ms cross-fades),
  * an even, unhurried pace in syllables per second (the class pace from Voice check; Pellegrino et al.,
    2011; Shi et al., 2020): each syllable keeps its own length relative to the others,
  * the STRESSED syllable is longer (+25 %), a little higher (+10 % pitch, about 1.7 semitones) and
    a little louder (+2 dB): the three cues of word stress (Fry, 1955, JASA 27(4)); in Tagalog, a
    related Philippine language, stress is heard mostly as vowel length (Schachter & Otanes, 1972),
  * one smooth pitch line over the word, gently falling at the end (declination), so the syllables,
    recorded one by one, sound like ONE word and not like a list,
  * the last syllable slightly longer (final lengthening), as in natural speech,
  * the same loudness for every syllable.
"syllables" mode says them one by one with a 0.28 s pause (a … SO) for the syllable buttons.

Pitch and timing are changed with Praat's PSOLA methods (Manipulation, Lengthen (overlap-add)) through
Parselmouth, which keep the voice natural. Without Parselmouth the syllables are joined as recorded.
"""
from __future__ import annotations

import math
from pathlib import Path
from typing import Optional

import numpy as np

SR = 16_000
CROSSFADE = 0.020            # seconds of overlap between syllables of one word
WORD_GAP = 0.12              # pause between the words of a phrase ("isa pulo")
SYLLABLE_PAUSE = 0.28        # "syllables" mode
STRESS_LENGTH = 1.25
STRESS_PITCH = 1.10
STRESS_GAIN_DB = 2.0
FINAL_LENGTH = 1.10
DECLINATION = 0.05           # the pitch falls 5 % from the first to the last syllable
TARGET_RMS_DB = -20.0
MAX_STRETCH = 1.8            # a syllable is never made more than 1.8x longer or shorter


def allowed(path: Path) -> bool:
    """Only recordings in the iGiya server's syllables folder (…/igiya/audio/syllables/*.wav)."""
    try:
        p = path.resolve()
    except OSError:
        return False
    return p.suffix.lower() == ".wav" and p.parent.name == "syllables" and p.parent.parent.name == "audio" and p.is_file()


def load(path: Path) -> np.ndarray:
    import soundfile as sf
    x, sr = sf.read(str(path), dtype="float32", always_2d=True)
    x = x.mean(axis=1)
    if sr != SR and x.size:
        from math import gcd
        from scipy.signal import resample_poly
        g = gcd(int(sr), SR)
        x = resample_poly(x, SR // g, int(sr) // g).astype(np.float32)
    return trim(x)


def trim(x: np.ndarray) -> np.ndarray:
    """Cuts the silence around a syllable (keeps 10 ms), removes DC offset, evens the loudness."""
    x = np.asarray(x, dtype=np.float32)
    if not x.size:
        return x
    x = x - float(np.mean(x))
    frame = int(SR * 0.01)
    n = x.size // frame
    if n > 2:
        rms = np.sqrt(np.mean(x[: n * frame].reshape(n, frame) ** 2, axis=1))
        loud = np.where(rms > max(1e-4, float(rms.max()) * 0.06))[0]
        if loud.size:
            x = x[max(0, (loud[0] - 1) * frame): min(x.size, (loud[-1] + 2) * frame)]
    rms = float(np.sqrt(np.mean(x.astype(np.float64) ** 2))) if x.size else 0.0
    if rms > 1e-5:
        x = x * (10 ** (TARGET_RMS_DB / 20) / rms)
    return x.astype(np.float32)


def _praat():
    try:
        import parselmouth  # noqa: F401
        from parselmouth.praat import call
        return call
    except Exception:
        return None


def median_pitch(x: np.ndarray) -> Optional[float]:
    if _praat() is None or x.size < SR // 20:
        return None
    import parselmouth
    f0 = parselmouth.Sound(x.astype(np.float64), SR).to_pitch(0.01, 60.0, 500.0).selected_array["frequency"]
    f0 = f0[f0 > 0]
    return float(np.median(f0)) if f0.size else None


def reshape(x: np.ndarray, pitch_factor: float, length_factor: float) -> np.ndarray:
    """Changes pitch and length with Praat (PSOLA), keeping the voice natural."""
    call = _praat()
    if call is None or x.size < SR // 20:
        return x
    import parselmouth
    snd = parselmouth.Sound(x.astype(np.float64), SR)
    try:
        if abs(pitch_factor - 1.0) > 0.01:
            manip = call(snd, "To Manipulation", 0.01, 60, 500)
            tier = call(manip, "Extract pitch tier")
            call(tier, "Multiply frequencies", snd.xmin, snd.xmax, float(pitch_factor))
            call([tier, manip], "Replace pitch tier")
            snd = call(manip, "Get resynthesis (overlap-add)")
        if abs(length_factor - 1.0) > 0.02:
            snd = call(snd, "Lengthen (overlap-add)", 60, 500, float(length_factor))
        y = np.asarray(snd.values, dtype=np.float32).mean(axis=0)
        return y if y.size and np.all(np.isfinite(y)) else x
    except Exception:
        return x


def join(pieces: list[np.ndarray], overlap: float) -> np.ndarray:
    """Joins with equal-power cross-fades of `overlap` seconds (or plain when a piece is too short)."""
    out = np.zeros(0, dtype=np.float32)
    n = int(SR * overlap)
    for p in pieces:
        p = np.asarray(p, dtype=np.float32)
        k = min(n, out.size // 3, p.size // 3)
        if k > 8:
            t = np.linspace(0, math.pi / 2, k, dtype=np.float32)
            mixed = out[-k:] * np.cos(t) + p[:k] * np.sin(t)
            out = np.concatenate([out[:-k], mixed, p[k:]])
        else:
            out = np.concatenate([out, p])
    return out


def build(words: list[list[np.ndarray]], stress: Optional[int], syl_rate: float, speed: float = 1.0,
          mode: str = "word") -> np.ndarray:
    """The word (or phrase) from its syllables.
    words  : syllable recordings, word by word ([[a, so]] or [[i, sa], [pu, lo]])
    stress : stressed syllable of a one-word entry, 1 = first (None: no stress mark)
    syl_rate: pace in syllables per second at speed 1.0; speed < 1 is slower (the Slow voice)."""
    flat = [s for w in words for s in w if s.size]
    if not flat:
        return np.zeros(int(SR * 0.2), dtype=np.float32)
    n = len(flat)
    st = (stress - 1) if (stress and len(words) == 1 and 1 <= stress <= n) else None
    # One pitch line for the whole word: the speaker's own middle pitch.
    pitches = [median_pitch(s) for s in flat]
    known = [p for p in pitches if p]
    base = float(np.median(known)) if known else None
    # Pace: the syllables' own lengths, scaled so the word lasts n / (syl_rate * speed) seconds.
    natural = np.array([s.size / SR for s in flat])
    want = np.full(n, 1.0)
    if st is not None:
        want[st] *= STRESS_LENGTH
    want[-1] *= FINAL_LENGTH
    rate = max(0.5, float(syl_rate or 3.0)) * max(0.3, float(speed or 1.0))
    total = n / rate
    target = natural * want
    target *= total / max(1e-6, float(target.sum()))
    out_syllables = []
    for i, s in enumerate(flat):
        pf = 1.0
        if base and pitches[i]:
            line = base * (1 - DECLINATION * (i / max(1, n - 1)))
            pf = line / pitches[i] * (STRESS_PITCH if i == st else 1.0)
            pf = min(1.35, max(0.75, pf))
        lf = min(MAX_STRETCH, max(1 / MAX_STRETCH, target[i] / max(1e-6, natural[i])))
        y = reshape(s, pf, lf)
        if i == st:
            y = y * (10 ** (STRESS_GAIN_DB / 20))
        out_syllables.append(y.astype(np.float32))
    if mode == "syllables":
        gap = np.zeros(int(SR * SYLLABLE_PAUSE), dtype=np.float32)
        pieces = []
        for i, y in enumerate(out_syllables):
            pieces += ([gap] if i else []) + [_fade(y)]
        return np.concatenate(pieces)
    # word mode: syllables of a word joined smoothly, words of a phrase with a short pause
    result, k = [], 0
    for w in words:
        m = len([s for s in w if s.size])
        result.append(join(out_syllables[k:k + m], CROSSFADE))
        k += m
    gap = np.zeros(int(SR * WORD_GAP), dtype=np.float32)
    pieces = []
    for i, y in enumerate(result):
        pieces += ([gap] if i else []) + [_fade(y)]
    return np.concatenate(pieces)


def _fade(x: np.ndarray, seconds: float = 0.008) -> np.ndarray:
    x = np.asarray(x, dtype=np.float32).copy()
    k = min(x.size // 4, int(SR * seconds))
    if k > 1:
        r = np.linspace(0, 1, k, dtype=np.float32)
        x[:k] *= r
        x[-k:] *= r[::-1]
    return x
