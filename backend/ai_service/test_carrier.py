"""The carrier take for words that start with a vowel ("ya aso" → "aso"), without the model:  python -m pytest test_carrier.py"""
import os
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np

os.environ.setdefault("IGIYA_AI_FAKE", "1")
sys.path.insert(0, str(Path(__file__).resolve().parent))
import app  # noqa: E402
import prosody  # noqa: E402


def _fake_voice(calls):
    hop, sr = 256, 16000

    def vits(text, rate, seed, noise, rhythm, stressed, n_syl, syl_rate, boost, first_index=None):
        calls.append((text, stressed, n_syl, first_index))
        n_tok = 2 * len(text) + 1
        frames = np.full(n_tok, 4.0)                       # every token 4 frames
        # each token's samples hold its index, so the cut can be checked exactly
        wav = np.concatenate([np.full(int(f) * hop, k + 1, dtype=np.float32) for k, f in enumerate(frames)])
        return wav, frames, prosody.token_positions(len(text), n_tok)

    return SimpleNamespace(fit_to_model=lambda t: t, hop=hop, sr=sr, _vits=vits)


def test_word_cut_out_after_carrier():
    calls = []
    voice = _fake_voice(calls)
    plan = prosody.make_plan("aso", "a-so", 2, None, lambda t: t)
    word = app.Tts._carrier_word(voice, plan, 1.0, 0, None, None, 2, None, 1.0, False)
    text, stressed, n_syl, first = calls[0]
    assert text == "ya aso"
    assert first == 3                                       # the word starts at letter 3
    assert stressed == [i + 3 for i in plan.stressed_vowels()]
    assert n_syl == 3                                       # "ya" counts in the pace
    # starts at the blank before "a" (token 2*3 = 6 → value 7), after a short fade-in
    assert word[400] == 7.0
    assert word.size == (2 * 6 + 1 - 6) * 4 * 256           # the blank before a, a, blank, s, blank, o, blank


def test_no_cut_when_tokens_do_not_line_up():
    voice = _fake_voice([])
    voice._vits = lambda *a, **k: (np.zeros(1000, dtype=np.float32), None, None)
    plan = prosody.make_plan("aso", "a-so", 2, None, lambda t: t)
    assert app.Tts._carrier_word(voice, plan, 1.0, 0, None, None, 2, None, 1.0, False) is None


def test_carrier_first_for_vowel_words():
    assert app.CARRIER == "ya"
    assert "a" in app.VOWEL_START and "s" not in app.VOWEL_START
    assert all(name.startswith("carrier") for name, *_ in app.CARRIER_TAKES)
