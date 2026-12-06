"""
A woman's voice for Giya (no recordings needed).

The Meta MMS Pangasinan voice (facebook/mms-tts-pag) was trained on one adult male speaker.
iGiya changes it to a woman's voice with Praat's "Change gender" (Boersma & Weenink, Praat:
doing phonetics by computer, https://www.fon.hum.uva.nl/praat/; used here through Parselmouth,
Jadoul, Thompson & de Boer, 2018, Journal of Phonetics 71, 1-15). It does two things that make a
voice sound female, and nothing else:

  * raises the pitch (PSOLA) toward a typical adult female median (about 200 Hz, against about
    120 Hz for men; Titze, 1994, Principles of Voice Production): 195 Hz by default,
  * moves the formants (the resonances of the vocal tract) up by 10 %, because women's
    vocal tracts are shorter (Peterson & Barney, 1952; Hillenbrand et al., 1995).
  Giya AI also listens to every word after the change (app.py): if the change made a word less
  clear, that word keeps the original voice.

The Pangasinan sounds, syllables, stress and timing stay exactly those of the MMS voice, so the
pronunciation is not changed. Needs:  pip install praat-parselmouth
Settings (environment variables): IGIYA_WOMAN_PITCH (Hz, default 195), IGIYA_WOMAN_FORMANT
(default 1.10), IGIYA_WOMAN_RANGE (pitch range factor, default 1.0).
"""
from __future__ import annotations

import os
from typing import Optional

import numpy as np

# Milder than before (7 Nov 2026: was 210 Hz, formants +15 %): a bigger change brings more
# processing artefacts. These values still sound like a woman and keep the sounds clearer.
WOMAN_PITCH = float(os.getenv("IGIYA_WOMAN_PITCH", "195") or 195)
WOMAN_FORMANT = float(os.getenv("IGIYA_WOMAN_FORMANT", "1.10") or 1.10)
WOMAN_RANGE = float(os.getenv("IGIYA_WOMAN_RANGE", "1.0") or 1.0)
ALREADY_HIGH = 165.0          # a voice with this median pitch or higher already sounds female: pitch only

_problem = ""


def available() -> bool:
    global _problem
    try:
        import parselmouth  # noqa: F401
        return True
    except Exception as e:   # not installed
        _problem = f"praat-parselmouth is not installed ({e}). Run setup_ai_service.bat again."
        return False


def problem() -> str:
    return _problem


def median_pitch(x: np.ndarray, sr: int) -> Optional[float]:
    """Median pitch (Hz) of the voiced parts, or None (no voice found)."""
    import parselmouth
    snd = parselmouth.Sound(np.asarray(x, dtype=np.float64), sampling_frequency=float(sr))
    f0 = snd.to_pitch(time_step=0.01, pitch_floor=60.0, pitch_ceiling=500.0).selected_array["frequency"]
    f0 = f0[f0 > 0]
    return float(np.median(f0)) if f0.size else None


def to_woman(x: np.ndarray, sr: int) -> Optional[np.ndarray]:
    """The same word in a woman's voice (same length and sample rate), or None if it can't be done."""
    global _problem
    x = np.asarray(x, dtype=np.float32).flatten()
    if x.size < sr // 20 or not available():
        return None
    try:
        import parselmouth
        from parselmouth.praat import call
        f0 = median_pitch(x, sr)
        if f0 is None:
            return None
        formant = 1.0 if f0 >= ALREADY_HIGH else WOMAN_FORMANT
        target = max(WOMAN_PITCH, f0)
        snd = parselmouth.Sound(x.astype(np.float64), sampling_frequency=float(sr))
        # Change gender: pitch floor / ceiling for analysing THIS voice, formant shift ratio,
        # new pitch median, pitch range factor, duration factor (1 = same timing).
        out = call(snd, "Change gender", 60.0, 400.0, formant, target, WOMAN_RANGE, 1.0)
        y = np.asarray(out.values, dtype=np.float32).mean(axis=0)
        out_sr = int(round(out.sampling_frequency))
        if out_sr != sr and y.size:
            from math import gcd
            from scipy.signal import resample_poly
            g = gcd(out_sr, sr)
            y = resample_poly(y, sr // g, out_sr // g).astype(np.float32)
        if not y.size or not np.all(np.isfinite(y)):
            return None
        _problem = ""
        return y
    except Exception as e:
        _problem = f"Woman's voice failed: {e}"
        return None
