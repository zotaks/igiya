"""Puts the native speaker's recordings into the app (offline) and the server copy.

    python tool/bundle_recordings.py <folder of a Recording Studio ZIP, unzipped>

The ZIP comes from the Recording Studio teacher page ("Download all recordings"). The file name of a recording says
which spelling the speaker saw and said ("kanen_20261108085543.wav"), so a word gets a recording only when it is
spelled that way now (a word renamed after it was recorded gets none: record it again). Spellings said the same
("buaya" / "buwaya") share one recording, as in words_lib.php recording_sound().

Writes assets/audio/words/*.wav + assets/data/voice_overrides.json (the app plays them before any AI voice), and
backend/igiya/audio/{words,syllables}/ + audio/recordings_manifest.json (the server links them to its words by
itself: words_lib.php ensure_bundled_recordings).
"""
import json
import re
import shutil
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SAME = {'buwaya': 'buaya', 'masantos_ya_kabuasan': 'masantos_ya_kabwasan', 'masantos_a_kabuasan': 'masantos_ya_kabwasan'}


def slug(text: str) -> str:
    """Same as levels_lib.php audio_slug()."""
    s = unicodedata.normalize('NFD', text.strip().lower())
    s = ''.join(c for c in s if unicodedata.category(c) != 'Mn').replace('ñ', 'n')
    s = re.sub(r'\s+', '_', s)
    return re.sub(r'[^a-z_]', '', s)


def sound(s: str) -> str:
    return SAME.get(s, s)


def main(src: Path):
    manifest = json.loads((src / 'manifest.json').read_text(encoding='utf8'))
    by_sound, said = {}, {}
    for r in manifest['words']:
        m = re.fullmatch(r'words/([a-z_]+)_\d{14}\.wav', r['file'])
        if m and (src / r['file']).is_file():
            by_sound[sound(m.group(1))] = r['file']
            said[r['file']] = r['pangasinan']
    words = json.loads((ROOT / 'assets/data/words.json').read_text(encoding='utf8'))['words']
    overrides, unused = {}, set(by_sound.values())
    for w in words:
        f = by_sound.get(sound(slug(w['pangasinan'])))
        if f:
            overrides[w['pangasinan']] = f
            unused.discard(f)
    app = ROOT / 'assets/audio/words'
    shutil.rmtree(app, ignore_errors=True)
    app.mkdir(parents=True)
    for f in set(overrides.values()):
        shutil.copy(src / f, app / Path(f).name)
    (ROOT / 'assets/data/voice_overrides.json').write_text(
        json.dumps(dict(sorted(overrides.items())), ensure_ascii=False, indent=1) + '\n', encoding='utf8')
    server = ROOT / 'backend/igiya/audio'
    for kind in ('words', 'syllables'):
        (server / kind).mkdir(parents=True, exist_ok=True)
    for r in manifest['words']:
        if r['file'] not in unused:
            shutil.copy(src / r['file'], server / r['file'])
    for s in manifest['syllables']:
        shutil.copy(src / s['file'], server / s['file'])
    manifest['words'] = [r for r in manifest['words'] if r['file'] not in unused]
    (server / 'recordings_manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding='utf8')
    spelled = {w['pangasinan'] for w in words}
    print(f'{len(overrides)} words have a recording, {len(spelled - set(overrides))} still need one, '
          f'{len(manifest["syllables"])} syllables')
    for f in sorted(unused):
        print(f'  not used: {f} (shown as "{said[f]}"; that spelling is not in the word list)')


if __name__ == '__main__':
    main(Path(sys.argv[1]))
