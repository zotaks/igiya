"""Makes iGiya's background music and click sound (original, made in code, free to use in the app).

    python tool/make_music.py

Writes:
  assets/audio/music_home.wav  "Giya's Garden": calm and bouncy, for Home and the menus (F major, 100 bpm)
  assets/audio/music_play.wav  "Word Map Hop": a little brighter, for the Word Map and games (C major, 112 bpm)
  assets/audio/ui_click.wav    a soft bubble "pop" for buttons
  assets/audio/owl_hoot.wav    Giya's soft little "hoo-hoo" murmur when she shows a message

Small tablet-friendly files: 22,050 Hz mono WAV (WAV loops without a gap; MP3 adds silence at the start).
Each track is an exact number of bars, and the echo at the end is folded back onto the start, so it loops smoothly.
The music is mixed quietly (about -24 dB average); the app plays it at a low volume under everything else.
"""
import os

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')
rng = np.random.default_rng(7)

NOTE = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}


def hz(name):
    """'A4' → 440.0; 'F#3' → 185.0."""
    n, o = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((NOTE[n] + 12 * (o + 1) - 69) / 12)


def env(n, attack, decay):
    t = np.arange(n) / SR
    e = np.exp(-t / decay)
    a = int(attack * SR)
    if a > 0:
        e[:a] *= np.linspace(0, 1, a)
    return e


def marimba(f, dur=0.9):
    n = int(dur * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * f * t) + 0.22 * np.sin(2 * np.pi * 3.9 * f * t) * np.exp(-t / 0.05)
    return tone * env(n, 0.004, 0.32)


def glock(f, dur=1.2):
    n = int(dur * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2.76 * f * t) * np.exp(-t / 0.25)
    return tone * env(n, 0.002, 0.5)


def pluck(f, dur=1.0):
    """Karplus-Strong string (a soft ukulele-like strum)."""
    n = int(dur * SR)
    period = max(2, int(SR / f))
    buf = rng.uniform(-1, 1, period)
    buf = lfilter([0.5, 0.5], [1], buf)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % period]
        buf[i % period] = 0.497 * (buf[i % period] + buf[(i + 1) % period])
    return out * env(n, 0.003, 0.45)


def bass(f, dur=0.6):
    n = int(dur * SR)
    t = np.arange(n) / SR
    return (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)) * env(n, 0.006, 0.22)


def soft_kick(dur=0.25):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 110 * np.exp(-t / 0.05) + 48
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.002, 0.08)


def shaker(dur=0.07):
    n = int(dur * SR)
    b, a = butter(2, [3500 / (SR / 2), 9000 / (SR / 2)], 'band')
    return lfilter(b, a, rng.uniform(-1, 1, n)) * env(n, 0.01, 0.02)


def place(track, sound, at, gain):
    i = int(at * SR)
    j = min(len(track), i + len(sound))
    track[i:j] += sound[:j - i] * gain


def echo(x, delay=0.27, fb=0.28, mix=0.22):
    d = int(delay * SR)
    y = x.copy()
    for i in range(d, len(y)):
        y[i] += fb * y[i - d]
    return x * (1 - mix) + y * mix


def render(bpm, chords, melody, sparkle, swing=0.0, tail=3.0):
    """chords: one chord per bar (list of note names, bass first). melody: (beat, note, beats) in 8th-note beats."""
    beat = 60 / bpm
    bars = len(chords)
    length = bars * 4 * beat
    n = int((length + tail) * SR)
    mel, harm, low, drums = (np.zeros(n) for _ in range(4))
    for b, chord in enumerate(chords):
        t0 = b * 4 * beat
        # bass on 1 and 3, a passing note on the "and" of 4
        place(low, bass(hz(chord[0])), t0, 0.55)
        place(low, bass(hz(chord[0])), t0 + 2 * beat, 0.45)
        place(low, bass(hz(chord[0]) * 1.5), t0 + 3.5 * beat, 0.25)
        # soft strums on 2 and 4, upper notes, slightly spread like fingers
        for k in (1, 3):
            for m, name in enumerate(chord[1:]):
                place(harm, pluck(hz(name)), t0 + k * beat + m * 0.012, 0.22)
        # gentle groove
        place(drums, soft_kick(), t0, 0.35)
        place(drums, soft_kick(), t0 + 2 * beat, 0.25)
        for e in range(8):
            off = e * beat / 2 + (swing * beat / 2 if e % 2 else 0)
            place(drums, shaker(), t0 + off, 0.06 if e % 2 else 0.035)
    for (at, name, _len) in melody:
        off = (at % 2) * swing * beat / 2
        place(mel, marimba(hz(name)), at * beat / 2 + off, 0.42)
    for (at, name) in sparkle:
        place(mel, glock(hz(name)), at * beat / 2, 0.16)
    mix = echo(mel) + harm + low + drums * 0.9
    # fold the tail (last notes ringing, echoes) back onto the start: a seamless loop
    loop = int(length * SR)
    out = mix[:loop].copy()
    out[:n - loop] += mix[loop:]
    # soften the very top a little (kinder on small tablet speakers)
    b, a = butter(2, 7000 / (SR / 2))
    out = lfilter(b, a, out)
    rms = np.sqrt(np.mean(out ** 2))
    out *= 10 ** (-24 / 20) / rms                    # about -24 dBFS average
    peak = np.max(np.abs(out))
    if peak > 0.7:
        out *= 0.7 / peak
    return out


def write(name, x):
    path = os.path.normpath(os.path.join(OUT, name))
    wavfile.write(path, SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))
    print(f'{path}: {len(x) / SR:.1f} s, {os.path.getsize(path) / 1024:.0f} KB')


def seq(start, notes):
    """'F4:2 A4:1 C5:1' from 8th-note beat `start` → [(beat, note, len)]."""
    out, at = [], start
    for item in notes.split():
        name, ln = item.split(':') if ':' in item else (item, '1')
        if name != '-':
            out.append((at, name, float(ln)))
        at += float(ln)
    return out


# ---------------------------------------------------------------- "Giya's Garden" (F major, 100 bpm, 16 bars)
F, Dm, Bb, C = ['F2', 'A3', 'C4', 'F4'], ['D2', 'A3', 'D4', 'F4'], ['A#1', 'A#3', 'D4', 'F4'], ['C2', 'G3', 'C4', 'E4']
Gm = ['G2', 'A#3', 'D4', 'G4']
home_chords = [F, Dm, Bb, C, F, Dm, Gm, C, Bb, C, F, Dm, Bb, C, F, F]
A = 'C5:2 A4:1 C5:1 D5:2 C5:2 | A4:2 F4:1 A4:1 G4:4 | F4:1 G4:1 A4:2 D5:2 C5:1 A#4:1 | A4:2 G4:2 -:4'
B = 'C5:2 A4:1 C5:1 F5:2 E5:1 D5:1 | C5:2 A4:2 F4:4 | A#4:1 C5:1 D5:2 C5:2 A#4:2 | A4:2 G4:1 A4:1 F4:4'
home_mel = []
for bar0, phrase in [(0, A), (4, A.replace('G4:2 -:4', 'C5:2 -:4')), (8, B), (12, A.replace('A4:2 G4:2 -:4', 'G4:2 F4:2 -:4'))]:
    home_mel += seq(bar0 * 8, phrase.replace('|', ''))
home_sparkle = [(0, 'F6'), (32, 'A5'), (64, 'C6'), (96, 'F6'), (124, 'C6')]

# ---------------------------------------------------------------- "Word Map Hop" (C major, 112 bpm, 16 bars)
Cc, Am, Ff, Gg = ['C2', 'E3', 'G3', 'C4'], ['A1', 'E3', 'A3', 'C4'], ['F2', 'F3', 'A3', 'C4'], ['G2', 'D3', 'G3', 'B3']
Em = ['E2', 'E3', 'G3', 'B3']
play_chords = [Cc, Am, Ff, Gg, Cc, Am, Ff, Gg, Ff, Gg, Em, Am, Ff, Gg, Cc, Cc]
P = 'E5:1 G5:1 E5:1 C5:1 D5:2 G4:2 | A4:1 C5:1 E5:1 A5:1 G5:2 E5:2 | F5:1 E5:1 D5:1 C5:1 A4:2 C5:2 | D5:1 E5:1 D5:1 B4:1 G4:4'
Q = 'A4:1 C5:1 F5:1 A5:1 G5:2 F5:2 | G5:1 F5:1 E5:1 D5:1 B4:2 G4:2 | G4:1 B4:1 E5:1 G5:1 E5:2 B4:2 | C5:1 E5:1 A5:1 E5:1 C5:4'
R = 'F5:1 E5:1 F5:1 A5:1 G5:2 E5:2 | D5:1 E5:1 F5:1 D5:1 B4:4 | C5:1 E5:1 G5:1 C6:1 G5:2 E5:2 | C5:4 -:4'
play_mel = seq(0, P.replace('|', '')) + seq(32, P.replace('G4:4', 'C5:4').replace('|', '')) + seq(64, Q.replace('|', '')) + seq(96, R.replace('|', ''))
play_sparkle = [(0, 'C6'), (16, 'G5'), (32, 'E6'), (64, 'A5'), (96, 'C6'), (112, 'G5')]


def click():
    """A soft, friendly bubble pop (40 ms)."""
    n = int(0.045 * SR)
    t = np.arange(n) / SR
    f = 700 + 900 * (1 - np.exp(-t / 0.012))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.001, 0.012)
    fade = int(0.008 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)          # no tick at the end
    return x / np.max(np.abs(x)) * 0.4


def owl_hoot():
    """Giya's murmur: two soft, round "hoo" sounds, the second a little lower (about 0.6 s), like a small owl."""
    out = []
    for k, (f0, f1, dur) in enumerate([(560, 500, 0.20), (500, 430, 0.26)]):
        n = int(dur * SR)
        t = np.arange(n) / SR
        f = np.linspace(f0, f1, n) * (1 + 0.012 * np.sin(2 * np.pi * 7 * t))      # a little vibrato
        ph = 2 * np.pi * np.cumsum(f) / SR
        tone = np.sin(ph) + 0.28 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)          # round "oo": mostly the low tone
        shape = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.6                       # soft in, soft out
        breath = lfilter(*butter(2, [800 / (SR / 2), 2500 / (SR / 2)], 'band'), rng.uniform(-1, 1, n)) * 0.05
        out.append((tone + breath) * shape)
        if k == 0:
            out.append(np.zeros(int(0.07 * SR)))
    x = np.concatenate(out)
    b, a = butter(2, 3000 / (SR / 2))
    x = lfilter(b, a, x)
    return x / np.max(np.abs(x)) * 0.35


if __name__ == '__main__':
    write('music_home.wav', render(100, home_chords, home_mel, home_sparkle, swing=0.18))
    write('music_play.wav', render(112, play_chords, play_mel, play_sparkle, swing=0.12))
    write('ui_click.wav', click())
    write('owl_hoot.wav', owl_hoot())
