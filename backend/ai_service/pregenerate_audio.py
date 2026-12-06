"""
Records every word with the Meta MMS Pangasinan voice ONCE, so "Listen" works
even when the AI service is not running, and offline in the app.

Run on the XAMPP computer while Apache and the AI service are running:
    .venv\\Scripts\\python pregenerate_audio.py                 (every word: normal, slow and by syllable)
    .venv\\Scripts\\python pregenerate_audio.py --normal-only   (only the normal voice: about 3 times faster)
    .venv\\Scripts\\python pregenerate_audio.py http://localhost/igiya/api

Giya AI listens to every word it makes (up to 5 takes), so the first time takes a few seconds a word.
Run it once (for example overnight): afterwards every tablet gets each word at once.

It asks the PHP API for each word (api/ai.php?action=tts), which saves the WAV in
backend htdocs/igiya/audio/mms/, and also copies it into the Flutter project's
assets/audio/mms/ so the next app build has the voice built in.
"""
import json
import sys
import urllib.request
from pathlib import Path

ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
NORMAL_ONLY = "--normal-only" in sys.argv
API = (ARGS[0] if ARGS else "http://localhost/igiya/api").rstrip("/")
ASSETS = Path(__file__).resolve().parents[2] / "assets" / "audio" / "mms"

ACCENTS = str.maketrans("àáâäãèéêëìíîïòóôöõùúûüñ", "aaaaaeeeeiiiiooooouuuun")


def slug(text: str) -> str:
    """Same file name rule as the app (audio_service.dart) and ai.php."""
    s = text.lower().translate(ACCENTS)
    s = "_".join(s.split())
    return "".join(c for c in s if "a" <= c <= "z" or c == "_")


def main():
    with urllib.request.urlopen(f"{API}/words.php", timeout=30) as r:
        words = json.load(r)["words"]
    ASSETS.mkdir(parents=True, exist_ok=True)
    done = 0
    for w in words:
        many = len([s for s in (w.get("syllables") or "").replace(" ", "-").split("-") if s]) > 1
        # normal, slow, and (for words of 2+ syllables) syllable by syllable: "a … SO"
        kinds = [(0, "word")] if NORMAL_ONLY else [(0, "word"), (1, "word")] + ([(0, "syllables")] if many else [])
        for slow, mode in kinds:
            name = slug(w.get("say_as") or w["pangasinan"]) + ("_slow" if slow else "") + ("_syl" if mode == "syllables" else "") + ".wav"
            url = f"{API}/ai.php?action=tts&word_id={w['word_id']}&slow={slow}&mode={mode}"
            try:
                with urllib.request.urlopen(url, timeout=180) as r:
                    data = r.read()
                if not data.startswith(b"RIFF"):
                    raise ValueError(data[:120])
                (ASSETS / name).write_bytes(data)
                done += 1
                print(f"ok   {w['pangasinan']:<14} -> {name}")
            except Exception as e:
                print(f"FAIL {w['pangasinan']:<14} {e}")
    print(f"\n{done} recordings saved in {ASSETS} (and on the server in igiya/audio/mms/).")
    print("Rebuild the app (flutter run / flutter build apk) to include them.")


if __name__ == "__main__":
    main()
