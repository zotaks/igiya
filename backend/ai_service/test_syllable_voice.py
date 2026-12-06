"""Tests for syllable_voice.py:  python test_syllable_voice.py  (pitch/length need praat-parselmouth)"""
import sys
from pathlib import Path

import numpy as np
from scipy.signal import lfilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import syllable_voice as sv  # noqa: E402

SR = sv.SR


def syllable(f0, seconds, vowel=(750, 1150, 2500)):
    """A synthetic sung syllable with a little silence around it."""
    t = np.arange(int(SR * seconds)) / SR
    phase = np.cumsum(2 * np.pi * f0 * np.ones_like(t) / SR)
    x = np.diff(np.floor(phase / (2 * np.pi)), prepend=0).astype(float)
    for f in vowel:
        r, th = np.exp(-np.pi * 90 / SR), 2 * np.pi * f / SR
        x = lfilter([1 - r], [1, -2 * r * np.cos(th), r * r], x)
    x = x / np.abs(x).max() * 0.4
    pad = np.zeros(int(SR * 0.15))
    return np.concatenate([pad, x, pad]).astype(np.float32)


def test_trim_and_level():
    y = sv.trim(syllable(200, 0.3))
    assert 0.28 < y.size / SR < 0.36                       # silence cut
    rms_db = 20 * np.log10(np.sqrt(np.mean(y.astype(np.float64) ** 2)))
    assert abs(rms_db - sv.TARGET_RMS_DB) < 0.5            # same loudness for every syllable


def test_word_from_syllables_has_the_pace_and_stress():
    a, so = sv.trim(syllable(210, 0.25)), sv.trim(syllable(190, 0.30, (500, 900, 2400)))
    word = sv.build([[a, so]], stress=2, syl_rate=3.0)
    seconds = word.size / SR
    assert 0.55 < seconds < 0.78, seconds                  # 2 syllables at 3 a second ≈ 0.67 s (minus the join)
    slow = sv.build([[a, so]], stress=2, syl_rate=3.0, speed=0.75)
    assert slow.size > word.size * 1.2                     # the Slow voice is slower
    parts = sv.build([[a, so]], stress=2, syl_rate=3.0, mode="syllables")
    assert parts.size > word.size + SR * 0.25              # a … SO: a pause between syllables
    if sv._praat() is not None:
        half = word.size // 2
        p1, p2 = sv.median_pitch(word[: half - 800]), sv.median_pitch(word[half + 800:])
        assert p2 > p1, (p1, p2)                            # the stressed "so" is higher, though recorded lower


def test_phrase_has_a_pause_between_words():
    i, sa = sv.trim(syllable(200, 0.2)), sv.trim(syllable(200, 0.2))
    phrase = sv.build([[i, sa], [i, sa]], stress=None, syl_rate=3.0)
    assert phrase.size / SR > 4 / 3.0                       # 4 syllables + the pause


def test_only_the_syllables_folder():
    assert not sv.allowed(Path("/etc/passwd"))
    assert not sv.allowed(Path("/tmp/x.wav"))


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("PASS", name)
