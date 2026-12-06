"""Unit tests for scoring.py (no model needed):  python -m pytest test_scoring.py   or   python test_scoring.py"""
import itertools
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scoring  # noqa: E402

VOCAB = ["<pad>", "a", "s", "o", "u", "b", "i", "n", "k", "m", "|"]
BLANK = 0
IDX = {c: i for i, c in enumerate(VOCAB)}


def encode(text):
    return [IDX[c] for c in text.replace(" ", "|") if c in IDX]


def frames_for(text, frames_per_letter=4, sure=0.9, rng=None, confuse=None):
    """Fake MMS output: each letter is a few frames peaked on that letter, blanks between.
    confuse = {letter: (other_letter, share)} splits probability for an unclear sound."""
    rows = []
    def row(main, share_with=None, share=0.0):
        p = np.full(len(VOCAB), (1 - sure) / (len(VOCAB) - 1))
        p[IDX[main] if main != "_" else BLANK] = sure
        if share_with:
            p[IDX[share_with]] += share * sure
            p[IDX[main]] -= share * sure
        if rng is not None:
            p = p * rng.uniform(0.9, 1.1, size=p.shape)
        return np.log(p / p.sum())
    rows += [row("_")] * 3
    for ch in text:
        sw, sh = (confuse or {}).get(ch, (None, 0.0))
        rows += [row(ch, sw, sh)] * frames_per_letter
        rows += [row("_")] * 2
    rows += [row("_")] * 3
    return np.stack(rows)


def brute_force_nll(logp, target, blank):
    """Sum over every frame labelling that collapses to target (tiny inputs only)."""
    T, V = logp.shape
    total = -math.inf
    for path in itertools.product(range(V), repeat=T):
        out, last = [], None
        for p in path:
            if p != last and p != blank:
                out.append(p)
            last = p
        if out == target:
            total = np.logaddexp(total, sum(logp[t, p] for t, p in enumerate(path)))
    return -total


def test_ctc_matches_brute_force():
    rng = np.random.default_rng(0)
    logp = scoring.log_softmax(rng.normal(size=(5, 4)))
    for target in ([1], [1, 2], [1, 1], [2, 1, 3], []):
        assert abs(scoring.ctc_nll(logp, target, 0) - brute_force_nll(logp, target, 0)) < 1e-9, target


def test_ctc_too_short_is_inf():
    logp = scoring.log_softmax(np.zeros((2, 4)))
    assert scoring.ctc_nll(logp, [1, 1, 1], 0) == float("inf")   # needs 5 frames (repeats need blanks)


def test_clear_word_scores_high():
    logp = frames_for("aso")
    r = scoring.score_word(logp, BLANK, encode, "aso", "aso", others=["baso", "asin"])
    assert r.score >= 95 and r.heard_word == "", r


def test_o_u_spelling_is_same_word():
    logp = frames_for("asu")                               # MMS writes u, the word is spelled o
    r = scoring.score_word(logp, BLANK, encode, "asu", "aso", others=["baso"])
    assert r.text == 1.0 and r.score >= 75, r


def test_unclear_vowel_still_passes_better_than_text_only():
    logp = frames_for("aso", confuse={"o": ("i", 0.55)})   # the o sounded a bit like i: greedy reads "asi"
    heard = "".join(VOCAB[i] for i in scoring.greedy_ids(logp, BLANK))
    assert heard == "asi"
    r = scoring.score_word(logp, BLANK, encode, heard, "aso")
    text_only = round(100 * scoring.similarity(heard, "aso"))
    assert r.score > text_only and r.score >= 70, (r, text_only)


def test_different_word_is_caught():
    logp = frames_for("baso")                              # child said baso (glass), target aso (dog)
    r = scoring.score_word(logp, BLANK, encode, "baso", "aso", others=["baso", "asin"])
    assert r.heard_word == "baso", r
    assert r.score < 70, r


def test_noise_scores_low():
    rng = np.random.default_rng(1)
    logp = scoring.log_softmax(rng.normal(scale=0.3, size=(40, len(VOCAB))))
    heard = "".join(VOCAB[i] for i in scoring.greedy_ids(logp, BLANK)).replace("|", " ")
    r = scoring.score_word(logp, BLANK, encode, heard, "aso")
    assert r.score < 60, r


def test_plain_and_sound_key():
    assert scoring.plain("Andëkët!") == "andeket"
    assert scoring.plain("baño") == "banyo"
    assert scoring.sound_key("bunga") == scoring.sound_key("bonga")
    assert scoring.sound_key("Cebu") == scoring.sound_key("sebo")


def test_word_separators_around_the_word_are_silence():
    # MMS often writes "|aso|": the separator frames must not count against the word (it scored 52 %).
    logp = frames_for("|aso|")
    heard = "".join(VOCAB[i] for i in scoring.greedy_ids(logp, BLANK)).replace("|", " ").strip()
    assert heard == "aso"
    r = scoring.score_word(logp, BLANK, encode, heard, "aso", others=["baso", "asin"], silence_ids=[IDX["|"]])
    assert r.score >= 95 and r.acoustic >= 0.95, r
    # and saying a different word is still caught
    r2 = scoring.score_word(frames_for("|baso|"), BLANK, encode, "baso", "aso", others=["baso"], silence_ids=[IDX["|"]])
    assert r2.heard_word == "baso" and r2.score < 70, r2


def test_heard_exactly_scores_high_even_when_unclear():
    logp = frames_for("aso", sure=0.5, confuse={"a": ("o", 0.3)})   # quiet, unclear child voice
    heard = "".join(VOCAB[i] for i in scoring.greedy_ids(logp, BLANK))
    assert heard == "aso"
    r = scoring.score_word(logp, BLANK, encode, heard, "aso", others=["baso"])
    assert r.score >= 85, r


def test_missing_sound_is_caught():
    for said, target in (("so", "aso"), ("mano", "manok"), ("aso", "baso")):
        r = scoring.score_word(frames_for("|" + said + "|"), BLANK, encode, said, target, silence_ids=[IDX["|"]])
        assert r.heard_word == said, (said, target, r)
    # the whole word said: nothing missing
    r = scoring.score_word(frames_for("|aso|"), BLANK, encode, "aso", "aso", silence_ids=[IDX["|"]])
    assert r.heard_word == "" and r.score >= 95, r


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("PASS", name)
