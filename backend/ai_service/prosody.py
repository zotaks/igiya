"""
Syllables and stress for Giya's Pangasinan voice (Meta MMS-TTS, VITS). Pure numpy.

The MMS voice reads letters; it does not know where a Pangasinan word is stressed, so it can
put the stress on the wrong syllable (a-so instead of a-SO). Stress in Pangasinan is heard
mostly as a LONGER, slightly louder vowel. iGiya therefore:

  1. splits the word into its syllables (from the word list: "a-so", or the teacher's
     "say it like" spelling, where an accent mark also marks the stress: "a-só"),
  2. tells the voice model to hold the vowel of the stressed syllable longer
     (it changes the model's own letter durations, so the word stays natural; see app.py),
  3. makes that syllable a little louder (+2 dB, smooth edges),
  4. "syllables" mode: says the word syllable by syllable with a short pause between
     (a ... SO) for the Build the Word game and the "By syllable" button.
"""
from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass

import numpy as np

VOWELS = set("aeiou")
SEPARATORS = r"[-·.‧]"          # a-so, a·so, a.so
STRESS_LENGTH = 1.3                   # stressed vowel 30 % longer
STRESS_GAIN_DB = 2.0                  # and 2 dB louder
SYLLABLE_PAUSE = 0.28                 # seconds between syllables in "syllables" mode
# Shortest sounds the voice may make, in model frames (1 frame = 256 samples = 16 ms at 16 kHz).
# Without them the MMS voice sometimes swallows a short first vowel: "aso" came out as "so".
LEAD_IN_FRAMES = 6                    # silence before the word: lets the voice "start up" before the first sound
TAIL_FRAMES = 4                       # silence after the word (the last sound is not cut)
MIN_VOWEL_FRAMES = 5                  # any vowel at least 80 ms
MIN_FIRST_VOWEL_FRAMES = 7            # a word that starts with a vowel (aso, ama, ugaw): at least 110 ms
MIN_CONSONANT_FRAMES = 3              # any consonant at least 50 ms
MIN_SYLLABLE_SHARE = 0.5              # every syllable at least half as loud (-6 dB) as the loudest one


@dataclass
class Plan:
    syllables: list[str]   # spelled with the letters the voice knows, e.g. ["a", "so"]
    stress: int | None     # index of the stressed syllable (0 = first), or None

    @property
    def text(self) -> str:
        return "".join(self.syllables)

    def char_ranges(self) -> list[tuple[int, int]]:
        """[start, end) letter positions of each syllable in `text`."""
        out, pos = [], 0
        for s in self.syllables:
            out.append((pos, pos + len(s)))
            pos += len(s)
        return out

    def stressed_vowels(self) -> list[int]:
        """Letter positions of the vowel(s) of the stressed syllable."""
        if self.stress is None or not (0 <= self.stress < len(self.syllables)):
            return []
        a, b = self.char_ranges()[self.stress]
        return [i for i in range(a, b) if self.text[i] in VOWELS]


def _has_acute(s: str) -> bool:
    return any(unicodedata.name(c, "").endswith("WITH ACUTE") for c in s)


def make_plan(word: str, syllables: str | None, stress: int | None, say_as: str | None, fit, keep: str = "") -> Plan:
    """Decides what the voice reads, syllable by syllable.

    word     : the word (aso)
    syllables: from the word list (a-so), may be None
    stress   : stressed syllable from the word list, 1 = first (2), may be None
    say_as   : the teacher's "say it like" spelling (a-só / a-so / asso), may be None
    fit      : function(text) -> the text with letters the voice model knows (app.Tts.fit_to_model)
    keep     : letters with a mark that the voice model knows and that change the sound (Pangasinan ë,
               the schwa in andëkët): kept instead of becoming plain e. Stress accents (á, ó) are removed.

    Multi-word entries ("isa pulo") are read as written, without syllable handling.
    """
    source = (say_as or "").strip() or (syllables or "").strip() or word
    if " " in source.strip():
        return Plan([fit(_plain_keep(source, keep))], None)
    parts = [p for p in re.split(SEPARATORS, source.lower()) if p.strip()]
    if len(parts) <= 1 and syllables and not (say_as or "").strip():
        parts = [p for p in re.split(SEPARATORS, syllables.lower()) if p.strip()]
    # stress: an accent mark in "say it like" wins, else the word list's stress
    marked = [i for i, p in enumerate(parts) if _has_acute(p)]
    st = marked[0] if marked else (stress - 1 if stress and 1 <= stress <= len(parts) else None)
    fitted = [fit(_plain_keep(p, keep)) for p in parts]
    kept = [(f, i) for i, f in enumerate(fitted) if f]
    if not kept:
        return Plan([fit(_plain_keep(word, keep))], None)
    new_st = next((k for k, (_, i) in enumerate(kept) if i == st), None) if st is not None else None
    return Plan([f for f, _ in kept], new_st)


def _plain_keep(text: str, keep: str = "") -> str:
    """Letters only, accents removed (ë -> e, ó -> o), ñ -> ny; spaces kept. Letters in `keep`
    (e.g. "ë" when the voice model knows it) stay as they are."""
    t = unicodedata.normalize("NFC", text.lower()).replace("ñ", "ny")
    held = {c: chr(0xE000 + i) for i, c in enumerate(keep)}          # private-use placeholders
    for c, ph in held.items():
        t = t.replace(c, ph)
    t = unicodedata.normalize("NFD", t)
    t = "".join(c for c in t if unicodedata.category(c) != "Mn")
    t = re.sub("[^a-z " + "".join(held.values()) + "]+", "", t)
    for c, ph in held.items():
        t = t.replace(ph, c)
    return re.sub(r"\s+", " ", t).strip()


# ---------------------------------------------------------------------------
# Letters <-> model tokens <-> audio samples
# ---------------------------------------------------------------------------
def token_positions(n_chars: int, n_tokens: int) -> list[int] | None:
    """Token index of each letter. MMS voices put a 'blank' token between letters (add_blank):
    n_tokens = 2 * n_chars + 1 and letter i is token 2i+1. None if the lengths don't fit."""
    if n_tokens == 2 * n_chars + 1:
        return [2 * i + 1 for i in range(n_chars)]
    if n_tokens == n_chars:
        return list(range(n_chars))
    return None


def duration_floor(text: str, positions: list[int] | None, n_tokens: int, first_boost: float = 1.0,
                   first_index: int | None = None) -> np.ndarray:
    """Smallest log-duration of each model token (use with max(): durations only get longer).
    -inf = no minimum. Token 0 and the last token are the blanks around the word (add_blank).
    first_boost > 1: the lead-in and the first sound get that many times more (a retake when the
    first sound was still not heard). first_index: where the word starts in text (after a carrier word: "ya aso")."""
    floor = np.full(n_tokens, -np.inf)
    if n_tokens == 0:
        return floor
    if positions and positions[0] == 1:                 # add_blank: blanks before and after the word
        floor[0] = np.log(LEAD_IN_FRAMES * first_boost)
        floor[-1] = np.log(TAIL_FRAMES)
    if positions:
        first_letter = first_index if first_index is not None else next((i for i, c in enumerate(text) if c.isalpha()), None)
        for i, c in enumerate(text):
            if i >= len(positions) or not c.isalpha():
                continue
            if c in VOWELS:
                frames = MIN_FIRST_VOWEL_FRAMES if i == first_letter else MIN_VOWEL_FRAMES
            else:
                frames = MIN_CONSONANT_FRAMES
            if i == first_letter:
                frames *= first_boost
            floor[positions[i]] = max(floor[positions[i]], np.log(frames))
    return floor


def balance(wave: np.ndarray, spans: list[tuple[int, int]], sr: int, share: float = MIN_SYLLABLE_SHARE,
            max_gain_db: float = 9.0) -> np.ndarray:
    """Makes a syllable that came out too soft louder, so it is heard: every syllable at least `share`
    of the loudest syllable's level (the stressed one stays the loudest: share < 1)."""
    x = np.asarray(wave, dtype=np.float32)
    if len(spans) < 2:
        return x
    def level(a, b):
        seg = x[max(0, a):min(x.size, b)]
        return float(np.sqrt(np.mean(seg.astype(np.float64) ** 2))) if seg.size else 0.0
    levels = [level(a, b) for a, b in spans]
    top = max(levels)
    if top <= 0:
        return x
    for (a, b), lv in zip(spans, levels):
        if 0 < lv < share * top:
            gain = min(max_gain_db, 20 * np.log10(share * top / lv))
            x = emphasize(x, (a, b), sr, gain_db=gain)
    return x


def lengthen(log_duration: np.ndarray, token_ids: list[int], factor: float = STRESS_LENGTH) -> np.ndarray:
    """log_duration (…, n_tokens) from the voice model: hold the given tokens `factor` times longer."""
    out = np.array(log_duration, dtype=np.float64, copy=True)
    if token_ids and factor > 0:
        out[..., token_ids] += np.log(factor)
    return out


def syllable_sample_spans(frames: np.ndarray, positions: list[int], ranges: list[tuple[int, int]], hop: int) -> list[tuple[int, int]]:
    """Audio [start, end) of each syllable. frames = frames per token (from the model), hop =
    samples per frame. A syllable starts at the blank before its first letter."""
    frames = np.asarray(frames, dtype=np.int64).flatten()
    edges = np.concatenate([[0], np.cumsum(frames)]) * hop          # edges[t] = audio start of token t
    blanks = bool(positions) and positions[0] == 1                  # add_blank: a blank before each letter
    # syllable k+1 starts where the token before its first letter starts (its blank), or at the letter
    starts = [0] + [int(edges[positions[a] - (1 if blanks else 0)]) for a, _ in ranges[1:]]
    ends = starts[1:] + [int(edges[-1])]
    return [(s, max(s, e)) for s, e in zip(starts, ends)]


def emphasize(wave: np.ndarray, span: tuple[int, int], sr: int, gain_db: float = STRESS_GAIN_DB) -> np.ndarray:
    """Makes one part of the word `gain_db` louder with 15 ms ramps (no clicks)."""
    x = np.asarray(wave, dtype=np.float32).copy()
    a, b = max(0, span[0]), min(x.size, span[1])
    if b <= a or gain_db == 0:
        return x
    g = np.ones(x.size, dtype=np.float32)
    ramp = max(1, int(sr * 0.015))
    level = float(10 ** (gain_db / 20))
    g[a:b] = level
    up = np.linspace(1.0, level, min(ramp, b - a), dtype=np.float32)
    g[a:a + up.size] = up
    g[b - up.size:b] = up[::-1]
    return x * g


def split_with_pauses(wave: np.ndarray, spans: list[tuple[int, int]], sr: int, pause: float = SYLLABLE_PAUSE) -> np.ndarray:
    """a-so -> "a" (pause) "so": each syllable from the whole-word audio (so it keeps its natural
    sound), 10 ms fades, `pause` seconds of silence between."""
    x = np.asarray(wave, dtype=np.float32)
    gap = np.zeros(int(sr * pause), dtype=np.float32)
    fade = max(1, int(sr * 0.01))
    pieces = []
    for i, (a, b) in enumerate(spans):
        seg = x[a:b].copy()
        if seg.size > 2 * fade:
            seg[:fade] *= np.linspace(0, 1, fade, dtype=np.float32)
            seg[-fade:] *= np.linspace(1, 0, fade, dtype=np.float32)
        if i:
            pieces.append(gap)
        pieces.append(seg)
    return np.concatenate(pieces) if pieces else x


# ---------------------------------------------------------------------------
# Pace: syllables per second
# ---------------------------------------------------------------------------
# Adults reading aloud say about 5-8 syllables a second (Pellegrino, Coupé & Marsico, 2011,
# "A cross-language perspective on speech information rate", Language 87(3), 539-558).
# Caregivers slow down on new words for young children, which helps them learn the words
# (Shi, Gu, Grzyb & Vigliocco, 2020, CogSci). iGiya says single new words, so it uses
# about half the adult rate by default (3.0 syllables/s; the Slow voice about 2.25).
DEFAULT_SYLLABLE_RATE = 3.0
MIN_WORD_SECONDS = 0.45       # a one-syllable word still needs time to be heard clearly


def count_syllables(plan: "Plan") -> int:
    """Syllables of what the voice reads: the planned syllables, or (one piece, e.g. a phrase)
    one per vowel, the same rule as the word list's syllables (a vowel = a syllable: du-a, si-am)."""
    if len(plan.syllables) > 1:
        return len(plan.syllables)
    return max(1, sum(1 for c in plan.text if c in VOWELS))


def pace_shift(frames_now: float, n_syllables: int, syl_rate: float | None, sr: int, hop: int) -> float:
    """Log factor to add to every letter duration so the word lasts n_syllables / syl_rate seconds
    (at least MIN_WORD_SECONDS). frames_now = the model's own total duration in frames.
    Limited to 0.5x-2.5x of the model's own timing so the voice never sounds broken."""
    if not syl_rate or syl_rate <= 0 or frames_now <= 0:
        return 0.0
    target_frames = max(MIN_WORD_SECONDS, n_syllables / float(syl_rate)) * sr / hop
    factor = min(2.5, max(0.5, target_frames / frames_now))
    return float(np.log(factor))

# How much of a slow-down each kind of sound takes. People who speak slowly to children hold the
# VOWELS longer; consonants stay almost as they are (a long "s" or "k" sounds wrong). Stretching every
# sound equally, as before, made slow words sound smeared.
PACE_WEIGHT_VOWEL = 1.0
PACE_WEIGHT_CONSONANT = 0.35
PACE_WEIGHT_BLANK = 0.5          # the short transitions between sounds (add_blank tokens)


def pace_weights(text: str, positions: list[int] | None, n_tokens: int) -> np.ndarray | None:
    """Share of the slow-down each model token takes (see PACE_WEIGHT_*); None if unknown."""
    if not positions or n_tokens <= 0:
        return None
    w = np.full(n_tokens, PACE_WEIGHT_BLANK if positions[0] == 1 else 0.0)
    if positions[0] == 1:
        w[0] = w[-1] = 0.0                       # the silence before and after the word
    for i, c in enumerate(text):
        if i < len(positions) and c.isalpha():
            w[positions[i]] = PACE_WEIGHT_VOWEL if c in VOWELS else PACE_WEIGHT_CONSONANT
    return w


def paced_durations(log_duration: np.ndarray, weights: np.ndarray, target_frames: float,
                    max_factor: float = 2.0) -> np.ndarray:
    """Changes the model's letter durations so the word lasts target_frames, mostly by holding the
    vowels longer: duration_i * exp(k * weight_i), with k found by bisection. The whole word is never
    more than max_factor times longer (or shorter) than the model's own timing."""
    ld = np.asarray(log_duration, dtype=np.float64)
    now = float(np.exp(ld).sum())
    if now <= 0 or target_frames <= 0 or weights is None or not np.any(weights > 0):
        return ld
    target = min(max(target_frames, now / max_factor), now * max_factor)
    lo, hi = -6.0, 6.0
    for _ in range(50):
        k = (lo + hi) / 2
        if float(np.exp(ld + k * weights).sum()) < target:
            lo = k
        else:
            hi = k
    return ld + ((lo + hi) / 2) * weights
