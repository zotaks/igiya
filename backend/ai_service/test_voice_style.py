"""Tests for voice_style.py (needs praat-parselmouth):  python test_voice_style.py"""
import sys
from pathlib import Path

import numpy as np
from scipy.signal import lfilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import voice_style  # noqa: E402

SR = 16000


def vowel(f0, formants, seconds=0.5):
    """A synthetic sung vowel: glottal pulses at f0 through formant resonators."""
    t = np.arange(int(SR * seconds)) / SR
    phase = np.cumsum(2 * np.pi * f0 * (1 + 0.02 * np.sin(2 * np.pi * 5 * t)) / SR)
    x = np.diff(np.floor(phase / (2 * np.pi)), prepend=0).astype(float)
    for f, bw in formants:
        r, th = np.exp(-np.pi * bw / SR), 2 * np.pi * f / SR
        x = lfilter([1 - r], [1, -2 * r * np.cos(th), r * r], x)
    return (x / np.abs(x).max() * 0.5).astype(np.float32)


def centroid(x):
    spec = np.abs(np.fft.rfft(x))
    return float((spec * np.fft.rfftfreq(x.size, 1 / SR)).sum() / spec.sum())


def test_mans_voice_becomes_a_womans():
    man = np.concatenate([vowel(120, [(750, 80), (1150, 90), (2500, 120)]), np.zeros(800, np.float32),
                          vowel(115, [(500, 80), (900, 90), (2400, 120)])])
    woman = voice_style.to_woman(man, SR)
    assert woman is not None and woman.size == man.size          # same timing
    assert abs(voice_style.median_pitch(man, SR) - 118) < 8
    assert abs(voice_style.median_pitch(woman, SR) - voice_style.WOMAN_PITCH) < 15
    assert centroid(woman) > centroid(man)                        # formants moved up


def test_womans_voice_is_left_almost_as_it_is():
    high = vowel(220, [(850, 80), (1300, 90), (2900, 120)])
    out = voice_style.to_woman(high, SR)
    assert abs(voice_style.median_pitch(out, SR) - 220) < 15


def test_silence_is_not_changed():
    assert voice_style.to_woman(np.zeros(SR // 2, np.float32), SR) is None


if __name__ == "__main__":
    if not voice_style.available():
        print("SKIP: praat-parselmouth is not installed")
        sys.exit(0)
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("PASS", name)
