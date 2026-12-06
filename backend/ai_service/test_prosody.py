"""Unit tests for prosody.py (no model needed):  python test_prosody.py"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import prosody  # noqa: E402


def fit(t):  # the voice knows a-z
    return "".join(c for c in t if "a" <= c <= "z" or c == " ")


def test_plan_from_word_list():
    p = prosody.make_plan("aso", "a-so", 2, None, fit)
    assert p.syllables == ["a", "so"] and p.stress == 1
    assert p.text == "aso" and p.stressed_vowels() == [2]


def test_plan_accent_in_say_as_wins():
    p = prosody.make_plan("agew", "a-gew", 1, "a-géw", fit)
    assert p.syllables == ["a", "gew"] and p.stress == 1 and p.stressed_vowels() == [2]


def test_plan_schwa_and_ng():
    p = prosody.make_plan("andëkët", "an-dë-kët", 3, None, fit)
    assert p.syllables == ["an", "de", "ket"] and p.stress == 2
    p = prosody.make_plan("ngipen", "ngi-pen", 2, None, fit)
    assert p.syllables == ["ngi", "pen"] and p.stressed_vowels() == [4]


def test_plan_no_stress_and_phrases():
    assert prosody.make_plan("sali", "sa-li", None, None, fit).stress is None
    p = prosody.make_plan("isa pulo", "i-sa pu-lo", None, None, fit)
    assert p.syllables == ["isa pulo"] and p.stress is None


def test_token_positions():
    assert prosody.token_positions(3, 7) == [1, 3, 5]      # add_blank
    assert prosody.token_positions(3, 3) == [0, 1, 2]
    assert prosody.token_positions(3, 5) is None


def test_lengthen_only_stressed_tokens():
    logd = np.zeros((1, 1, 7))
    out = prosody.lengthen(logd, [5], 1.3)
    assert np.isclose(np.exp(out[0, 0, 5]), 1.3) and np.count_nonzero(out) == 1


def test_syllable_spans_with_blanks():
    # "aso", tokens: _ a _ s _ o _   frames each:
    frames = [2, 5, 1, 3, 1, 6, 2]
    spans = prosody.syllable_sample_spans(frames, [1, 3, 5], [(0, 1), (1, 3)], hop=256)
    # syllable "so" starts at the blank before s = token 2 -> after 2+5 frames
    assert spans == [(0, 7 * 256), (7 * 256, 20 * 256)]


def test_emphasize_and_split():
    sr = 16000
    wave = np.ones(sr, dtype=np.float32) * 0.1
    loud = prosody.emphasize(wave, (8000, 16000), sr, 6.0)
    assert np.isclose(loud[12000], 0.1 * 10 ** (6 / 20), atol=1e-4) and np.isclose(loud[2000], 0.1)
    out = prosody.split_with_pauses(wave, [(0, 8000), (8000, 16000)], sr, pause=0.25)
    assert out.size == sr + int(sr * 0.25)
    assert np.all(out[8000:8000 + 4000] == 0)


def test_every_word_in_the_list_gets_a_plan():
    import json
    words = json.loads((Path(__file__).resolve().parents[1] / "igiya" / "data" / "pangasinan_words.json").read_text(encoding="utf8"))["words"]
    for w in words:
        p = prosody.make_plan(w["pangasinan"], w["syllables"], w["stress"], w.get("say_as"), fit)
        assert p.text.replace(" ", "") == prosody._plain_keep(w["pangasinan"]).replace(" ", ""), w
        if w["stress"] and " " not in w["pangasinan"]:
            assert p.stressed_vowels(), w


def test_count_syllables():
    assert prosody.count_syllables(prosody.make_plan("aso", "a-so", 2, None, fit)) == 2
    assert prosody.count_syllables(prosody.make_plan("isa pulo", "i-sa pu-lo", None, None, fit)) == 4
    assert prosody.count_syllables(prosody.make_plan("dua", "du-a", 2, None, fit)) == 2


def test_pace_shift_hits_the_target_rate():
    sr, hop = 16000, 256
    frames_now = 0.4 * sr / hop                    # the model would say "aso" in 0.4 s
    shift = prosody.pace_shift(frames_now, 2, 3.0, sr, hop)
    seconds = frames_now * np.exp(shift) * hop / sr
    assert abs(seconds - 2 / 3.0) < 1e-6           # 2 syllables at 3 per second = 0.67 s
    # one syllable never shorter than MIN_WORD_SECONDS; never more than 2.5x the model's own timing
    assert abs(frames_now * np.exp(prosody.pace_shift(frames_now, 1, 6.0, sr, hop)) * hop / sr - 0.45) < 1e-6
    assert abs(np.exp(prosody.pace_shift(10, 9, 1.5, sr, hop)) - 2.5) < 1e-9
    assert prosody.pace_shift(frames_now, 2, None, sr, hop) == 0.0


def test_first_vowel_is_never_swallowed():
    # "aso" with add_blank: tokens _ a _ s _ o _ (7); the model made the "a" 1 frame long
    pos = prosody.token_positions(3, 7)
    floor = prosody.duration_floor("aso", pos, 7)
    model = np.log(np.array([1, 1, 1, 4, 1, 9, 1], dtype=float))
    frames = np.round(np.exp(np.maximum(model, floor)), 6)
    assert frames[0] >= prosody.LEAD_IN_FRAMES                 # lead-in before the word
    assert frames[1] >= prosody.MIN_FIRST_VOWEL_FRAMES         # the a of aso is heard
    assert frames[3] == 4 and frames[5] == 9                   # longer sounds are not changed
    assert frames[2] == 1                                      # blanks between letters are free
    assert frames[6] >= prosody.TAIL_FRAMES


def test_soft_syllable_is_made_audible():
    sr = 16000
    t = np.arange(sr // 2) / sr
    a = 0.2 * np.sin(2 * np.pi * 200 * t)                     # "a": too soft (-14 dB)
    so = 0.5 * np.sin(2 * np.pi * 200 * t)                     # "SO": stressed
    wav = np.concatenate([a, so]).astype(np.float32)
    spans = [(0, a.size), (a.size, wav.size)]
    out = prosody.balance(wav, spans, sr)
    rms = lambda x: float(np.sqrt(np.mean(x ** 2)))
    ratio = rms(out[: a.size // 2 + 2000][2000:]) / rms(out[a.size:])
    assert 0.45 < ratio <= 0.55, ratio                        # raised to half of SO (-6 dB): heard, still softer
    same = prosody.balance(np.concatenate([so, so]).astype(np.float32), spans, sr)
    assert np.allclose(same, np.concatenate([so, so]))        # already even: unchanged


def test_retake_makes_the_first_sound_longer():
    pos = prosody.token_positions(3, 7)
    normal = np.exp(prosody.duration_floor("aso", pos, 7))
    retake = np.exp(prosody.duration_floor("aso", pos, 7, first_boost=2.3))
    assert retake[1] > 2 * normal[1] and retake[0] > 2 * normal[0]   # longer lead-in and "a"
    assert retake[5] == normal[5]                                      # the rest is not changed


def test_slow_pace_holds_the_vowels():
    pos = prosody.token_positions(3, 7)
    w = prosody.pace_weights("aso", pos, 7)
    ld = np.log(np.array([2, 4, 1, 5, 1, 6, 2.0]))
    new = np.exp(prosody.paced_durations(ld, w, 40))
    assert abs(new.sum() - 40) < 1e-6                     # the word lasts as long as asked
    assert new[1] / 4 > 2 and new[5] / 6 > 2               # vowels a, o held much longer
    assert new[3] / 5 < 1.6                                # the s only a little
    assert new[0] == 2 and new[6] == 2                     # silence around the word unchanged


def test_schwa_kept_when_the_voice_knows_it():
    assert prosody._plain_keep("Andëkët", "ë") == "andëkët"
    assert prosody._plain_keep("Andëkët") == "andeket"
    assert prosody._plain_keep("a-só", "ë") == "aso"       # stress accent removed


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("PASS", name)
