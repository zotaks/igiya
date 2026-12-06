"""
Pronunciation scoring for iGiya (pure numpy, no model needed, so it can be unit-tested).

Why not only compare the text MMS "heard" with the word?
    MMS writes down its single best guess, letter by letter (free CTC decoding). For a short
    word said by a 6-year-old, one wrong letter in that guess (aso -> asu) already lowers a
    text-only score a lot, even when the audio fits the word well. And a guess can look close
    to the word in spelling while the child said a different word.

What iGiya does instead (word-level "goodness of pronunciation", like Bai et al., 2021):
    1. acoustic fit  - how well the audio fits the letters of the TARGET word, compared with
       the best free transcription (CTC forced scoring; 1.0 = fits as well as anything).
    2. text match    - spelling/sound similarity of what MMS heard (as before).
    3. other words   - the same acoustic fit for similar words of the lesson (aso, baso, asin …).
       If another word fits the audio clearly better, the child said that word: not passed.
    score = 100 * (ACOUSTIC_WEIGHT * acoustic + (1 - ACOUSTIC_WEIGHT) * text)

The teacher's Voice check (calibration) then picks the pass score from real tests.
"""
from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass, field

import numpy as np

ACOUSTIC_WEIGHT = 0.6
# How fast the acoustic fit drops per extra nat of "cost" per letter (larger = stricter).
# Calibrated 6 Nov 2026: a correct "aso" that MMS heard as "aso" scored only 52 %, because the old
# curve (0.5, no tolerance) punished the small differences every real voice has.
ACOUSTIC_STRICTNESS = 0.35
# Extra cost per letter that still counts as a perfect fit (normal variation between speakers).
ACOUSTIC_TOLERANCE = 0.4
# When MMS heard exactly the word (same sound, e.g. aso / asu), the score is at least this
# (plus up to 15 more for a clear acoustic fit), unless another lesson word fits better.
HEARD_EXACTLY_FLOOR = 85
# Another word must fit better by this many nats (log-likelihood) to count as "heard that word".
COMPETITOR_MARGIN = 2.0
# The word with one sound left out ("so" for "aso") must fit better by this much to count as
# "a sound was missing". Per-letter averaging alone let "so" score 81 % for "aso".
MISSING_SOUND_MARGIN = 1.5


# ---------------------------------------------------------------------------
# Text
# ---------------------------------------------------------------------------
def plain(text: str) -> str:
    """Lower-case letters and spaces only, accents removed (ë -> e), for comparing words.
    ñ becomes ny (Spanish loanwords: baño -> banyo)."""
    text = text.lower().replace("ñ", "ny")
    text = unicodedata.normalize("NFD", text)
    text = "".join(c for c in text if unicodedata.category(c) != "Mn")
    text = re.sub(r"[^a-z ]+", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def levenshtein(a: str, b: str) -> int:
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def sound_key(text: str) -> str:
    """How a Pangasinan word SOUNDS: spellings that sound the same give the same key.
    o/u are written either way (bonga/bunga), c/q are k (or s before e/i), f/v/z/j come from
    loanwords (p/b/s/dy), double letters are one sound, and h at the start is soft."""
    s = plain(text)
    s = re.sub(r"c(?=[eiy])", "s", s)
    for a, b in (("ch", "ts"), ("c", "k"), ("q", "k"), ("f", "p"), ("v", "b"), ("z", "s"), ("j", "dy"), ("x", "ks"), ("u", "o")):
        s = s.replace(a, b)
    s = re.sub(r"(.)\1+", r"\1", s)
    s = re.sub(r"\bh(?=[aeio])", "", s)
    return s


def _best_match(heard: str, expected: str) -> float:
    h, e = heard, expected
    if not h or not e:
        return 0.0
    words = h.split(" ")
    candidates = {h, h.replace(" ", "")} | set(words)
    candidates |= {words[i] + words[i + 1] for i in range(len(words) - 1)}
    ee = e.replace(" ", "")
    best = 0.0
    for c in candidates:
        c2 = c.replace(" ", "")
        if c2:
            best = max(best, 1 - levenshtein(c2, ee) / max(len(c2), len(ee)))
    return best


def similarity(heard: str, expected: str, also: str = "") -> float:
    """0..1 text match. Tries each heard word and neighbouring pairs (a child may say the word twice,
    or 'ah' before it), on the spelling AND the sound key."""
    best = 0.0
    for target in [expected] + ([also] if also else []):
        best = max(best, _best_match(plain(heard), plain(target)), _best_match(sound_key(heard), sound_key(target)))
    return best


def spelling_variants(word: str, limit: int = 16) -> list[str]:
    """The same Pangasinan word written the ways it can sound: o and u are one sound
    (bonga/bunga), so each o/u may be either. The written form comes first."""
    out = [word]
    for i, ch in enumerate(word):
        if ch in "ou":
            swap = "u" if ch == "o" else "o"
            out += [v[:i] + swap + v[i + 1:] for v in out]
            if len(out) >= limit:
                break
    return list(dict.fromkeys(out))[:limit]


# ---------------------------------------------------------------------------
# CTC scoring
# ---------------------------------------------------------------------------
def log_softmax(logits: np.ndarray) -> np.ndarray:
    x = np.asarray(logits, dtype=np.float64)
    m = x.max(axis=-1, keepdims=True)
    return x - m - np.log(np.exp(x - m).sum(axis=-1, keepdims=True))


def ctc_nll(logp: np.ndarray, target: list[int], blank: int) -> float:
    """Negative log-likelihood of `target` (token ids) under CTC, summed over every alignment.
    logp: (frames, vocab) log-probabilities. Returns inf when the audio is too short for the target."""
    T = logp.shape[0]
    if T == 0:
        return float("inf")
    if not target:
        return float(-logp[:, blank].sum())
    ext = [blank]
    for c in target:
        ext += [c, blank]
    S = len(ext)
    ext_arr = np.array(ext)
    # a skip from s-2 to s is allowed when s is a letter different from the letter at s-2
    skip = np.zeros(S, dtype=bool)
    for s in range(2, S):
        skip[s] = ext[s] != blank and ext[s] != ext[s - 2]
    neg = -np.inf
    alpha = np.full(S, neg)
    alpha[0] = logp[0, blank]
    if S > 1:
        alpha[1] = logp[0, ext[1]]
    for t in range(1, T):
        prev = alpha
        a = prev.copy()
        a[1:] = np.logaddexp(a[1:], prev[:-1])
        a[2:] = np.where(skip[2:], np.logaddexp(a[2:], prev[:-2]), a[2:])
        alpha = a + logp[t, ext_arr]
    total = np.logaddexp(alpha[-1], alpha[-2]) if S > 1 else alpha[-1]
    return float(-total) if np.isfinite(total) else float("inf")


def fold_into_blank(logp: np.ndarray, blank: int, ids) -> np.ndarray:
    """Treats the given tokens (MMS's word separator "|", <s>, </s>, <unk> …) as silence.
    For ONE word they only mark the start and end of speech; MMS often writes "|aso|". Scoring the
    word without this made a perfect "aso" look like a poor fit (it had to explain the "|" frames)."""
    ids = [int(i) for i in (ids or []) if int(i) != blank and 0 <= int(i) < logp.shape[1]]
    if not ids:
        return logp
    out = np.array(logp, dtype=np.float64, copy=True)
    out[:, blank] = np.logaddexp.reduce(np.concatenate([logp[:, [blank]], logp[:, ids]], axis=1), axis=1)
    out[:, ids] = -np.inf
    return out


def greedy_ids(logp: np.ndarray, blank: int) -> list[int]:
    """Best path, repeats merged and blanks removed (what MMS 'heard')."""
    best = logp.argmax(axis=-1)
    out, last = [], None
    for i in best:
        i = int(i)
        if i != last and i != blank:
            out.append(i)
        last = i
    return out


@dataclass
class WordScore:
    score: int                      # 0-100, what the app shows
    acoustic: float                 # 0..1 how well the audio fits the target word
    text: float                     # 0..1 text match of what was heard
    heard_word: str = ""            # another lesson word, or the word with a sound missing ("so"), that fits
                                    # the audio clearly better ("" = none): the app keeps the score under the pass score
    details: dict = field(default_factory=dict)


def score_word(logp: np.ndarray, blank: int, encode, heard_text: str, expected: str, also: str = "",
               others: list[str] | None = None, silence_ids=None) -> WordScore:
    """Combined pronunciation score.

    logp        : (frames, vocab) log-probabilities from MMS for the recording
    encode      : function(text) -> list of token ids for the model (letters it knows; '|' between words)
    others      : similar words of the lesson; if one fits the audio clearly better, that word was said
    silence_ids : tokens that only mark speech edges ("|", <s>, </s>, <unk>): treated as silence
                  when the target is one word
    """
    targets = [t for t in {plain(expected), plain(also)} if t]
    text_sim = similarity(heard_text, expected, also)
    if not targets:
        return WordScore(0, 0.0, text_sim)
    if silence_ids and not any(" " in t for t in targets):
        logp = fold_into_blank(logp, blank, silence_ids)

    free_ids = greedy_ids(logp, blank)
    nll_free = ctc_nll(logp, free_ids, blank)
    best_target, nll_target, n_letters = "", float("inf"), 1
    for t in targets:
        for v in spelling_variants(t):
            ids = encode(v)
            if not ids:
                continue
            nll = ctc_nll(logp, ids, blank)
            if nll < nll_target:
                best_target, nll_target, n_letters = v, nll, len(ids)

    if not np.isfinite(nll_target):
        acoustic = 0.0
        gap = float("inf")
    else:
        # Extra cost of forcing the target word, per letter, compared with the best free reading.
        gap = max(0.0, nll_target - nll_free) / max(1, n_letters)
        acoustic = float(np.exp(-ACOUSTIC_STRICTNESS * max(0.0, gap - ACOUSTIC_TOLERANCE)))

    heard_word, best_other = "", float("inf")
    target_keys = {sound_key(t) for t in targets}
    for w in others or []:
        pw = plain(w)
        if not pw or pw in targets or sound_key(pw) in target_keys:
            continue                                     # same word, other spelling (o/u, c/k …)
        nll = min((ctc_nll(logp, ids, blank) for ids in map(encode, spelling_variants(pw)) if ids), default=float("inf"))
        if nll < best_other:
            best_other, heard_word_candidate = nll, pw
            if nll < nll_target - COMPETITOR_MARGIN:
                heard_word = heard_word_candidate

    # A sound left out (aso said as "so", manok as "mano"): the shorter word fits the audio better.
    if not heard_word and np.isfinite(nll_target) and len(best_target) >= 2:
        target_key = sound_key(best_target)
        for i in range(len(best_target)):
            short = (best_target[:i] + best_target[i + 1:]).strip()
            if not short.replace(" ", "") or sound_key(short) == target_key:
                continue
            ids = encode(short)
            if ids and ctc_nll(logp, ids, blank) < nll_target - MISSING_SOUND_MARGIN:
                heard_word = short
                break

    value = int(round(100 * (ACOUSTIC_WEIGHT * acoustic + (1 - ACOUSTIC_WEIGHT) * text_sim)))
    heard_key = sound_key(heard_text).replace(" ", "")
    heard_exactly = bool(heard_key) and heard_key in {sound_key(t).replace(" ", "") for t in targets}
    if heard_exactly and not heard_word:
        # MMS heard the word itself, on its own: that is strong evidence it was said right.
        value = max(value, int(round(HEARD_EXACTLY_FLOOR + (100 - HEARD_EXACTLY_FLOOR) * acoustic)))
    return WordScore(
        score=max(0, min(100, value)),
        acoustic=round(acoustic, 3),
        text=round(text_sim, 3),
        heard_word=heard_word,
        details={
            "target": best_target,
            "nll_target": None if not np.isfinite(nll_target) else round(nll_target, 2),
            "nll_free": round(nll_free, 2) if np.isfinite(nll_free) else None,
            "gap_per_letter": None if not np.isfinite(gap) else round(gap, 3),
            "nll_best_other": None if not np.isfinite(best_other) else round(best_other, 2),
            "heard_exactly": heard_exactly,
        },
    )


# ---------------------------------------------------------------------------
# Letters the model knows
# ---------------------------------------------------------------------------
def fit_to_letters(text: str, known: set | None) -> str:
    """Spells `text` (already plain: a-z and spaces) with letters a model knows. MMS Pangasinan
    models learned from Pangasinan texts, so loanword letters they never saw are replaced by the
    closest Pangasinan sound (c->k/s, f->p, v->b, z->s, j->dy, x->ks, q->k, ch->ts). Unknown letters
    would otherwise be skipped silently and the word said (or scored) wrong."""
    if not known:
        return text
    out = text
    if "c" not in known:
        out = re.sub(r"ch", "ts", out)
        out = re.sub(r"c(?=[eiy])", "s", out)
        out = out.replace("c", "k")
    for a, b in (("q", "k"), ("f", "p"), ("v", "b"), ("z", "s"), ("j", "dy"), ("x", "ks")):
        if a not in known:
            out = out.replace(a, b)
    return "".join(ch for ch in out if ch in known or ch == " ").strip() or text
