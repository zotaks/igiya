"""Word list version 4: everyday Pangasinan phrases from "Learn Pangasinan Words" (J. S. Trinidad, Parents Abroad,
https://jstrinidad18.wixsite.com/parentsabroad/books, "Commonly-used Pangasinan sentences"), and corrections from
the iGiya team: "masantos ya kabwasan" (good morning) and "onpatanir" (goodbye).

    python tool/add_phrases_v4.py

Updates backend/igiya/data/pangasinan_words.json (the server adds the new words and applies the corrections by
itself: words_lib.php ensure_vocabulary) and assets/data/words.json (the app's offline copy).
Phrases chosen for young learners (greetings, home, school, weather, counting). Spelling as on the site,
"Narasan kala?" written as "narasan ka la". Stress: not given by the source, so left empty (the teacher can set
it in the Teacher Dashboard, and recorded syllables or words always win).
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / 'backend' / 'igiya' / 'data' / 'pangasinan_words.json'
APP = ROOT / 'assets' / 'data' / 'words.json'
SOURCE = 'PA'   # Parents Abroad: J. S. Trinidad, Learn Pangasinan Words

VOWELS = set('aeiouë')
ONSET2 = {'br', 'dr', 'gr', 'kr', 'pr', 'tr', 'fr', 'bl', 'kl', 'gl', 'pl', 'fl', 'ts'}


def syllabify_part(word: str) -> str:
    """Same rule as words_lib.php syllabify_word: (C)V(C), "ng" is one consonant, b/p/k/d/t + w starts a syllable."""
    ph, i = [], 0
    while i < len(word):
        if word[i] == 'n' and i + 1 < len(word) and word[i + 1] == 'g':
            ph.append('ng')
            i += 2
        else:
            ph.append(word[i])
            i += 1
    vowels = [k for k, p in enumerate(ph) if p in VOWELS]
    if len(vowels) <= 1:
        return ''.join(ph)
    bounds = []
    for a, b in zip(vowels, vowels[1:]):
        n = b - a - 1
        if n <= 0:
            bounds.append(b)
        elif n == 2 and ph[b - 1] == 'w' and ph[b - 2] in ('b', 'p', 'k', 'd', 't'):
            bounds.append(b - 2)             # "bw" said like "bu" starts the syllable: ka-bwa-san (but ban-wa, pal-ya)
        elif n <= 2:
            bounds.append(b - 1)
        else:
            bounds.append(b - 2 if ph[b - 2] + ph[b - 1] in ONSET2 else b - 1)
    parts, start = [], 0
    for bnd in bounds:
        parts.append(''.join(ph[start:bnd]))
        start = bnd
    parts.append(''.join(ph[start:]))
    return '-'.join(parts)


def syllabify(phrase: str) -> str:
    """'man-aral ak la' → 'man-a-ral ak la' (a hyphen in the word is a syllable break too)."""
    return ' '.join('-'.join(syllabify_part(p) for p in w.split('-')) for w in phrase.lower().split())


# (topic, pangasinan, english, picture)
# At the END of the lesson order, so the Word Map's existing level numbers (and the stars saved for them) stay the same.
NEW_TOPICS = [
    (212, 'Everyday Phrases 2', 2, 900),
    (213, 'Everyday Phrases 3', 3, 901),
    (214, 'Everyday Phrases 4', 4, 902),
]
PHRASES = [
    # lesson 1 (topic 211): greetings
    (211, 'masantos ya kaagwan', 'good afternoon', '🌤️'),
    (211, 'masantos ya labi', 'good evening', '🌙'),
    (211, 'unalis ak la', 'I’m going', '🚶'),
    # lesson 2: at home
    (212, 'narasan ka la', 'are you hungry?', '🍚'),
    (212, 'makakainom ak lay danom', 'I want to drink water', '💧'),
    (212, 'natsawan ak la', 'I’m tired', '😮‍💨'),
    (212, 'makakaugip ak la', 'I’m sleepy', '😴'),
    (212, 'man-emes ka la', 'take a bath', '🛁'),
    (212, 'ilukas mo may pwerta', 'open the door', '🚪'),
    (212, 'ilukas mo may bintana', 'open the window', '🪟'),
    (212, 'irep moy silew', 'turn off the lights', '💡'),
    (212, 'manlinis kay abong', 'clean the house', '🧹'),
    # lesson 3: going out and school
    (213, 'kanto ka unla', 'where are you going?', '🧭'),
    (213, 'kanto ka la', 'where are you?', '❓'),
    (213, 'wadya ak', 'I’m here', '🙋'),
    (213, 'pawil ka diya', 'come back here', '↩️'),
    (213, 'sempet ka ya masapbay', 'come home early', '🏠'),
    (213, 'undago ak la', 'I’m going to school now', '🏫'),
    (213, 'man-aral ak la', 'I’m going to study', '📚'),
    (213, 'ag ka natatakot', 'don’t be afraid', '🤗'),
    # lesson 4: weather and counting
    (214, 'ampetang so panaon natan', 'the weather today is hot', '☀️'),
    (214, 'ambetel so panaon natan', 'the weather today is cold', '🥶'),
    (214, 'balbaleg ya abong', 'big house', '🏡'),
    (214, 'sakey ya ugaw', 'one child', '1️⃣'),
    (214, 'duwaran ugaw', 'two children', '2️⃣'),
    (214, 'taluran ugaw', 'three children', '3️⃣'),
    (214, 'apatiran ugaw', 'four children', '4️⃣'),
    (214, 'limaran ugaw', 'five children', '5️⃣'),
]
# Corrections of words already in the list (the server applies them too).
CORRECTIONS = [
    {'topic_id': 211, 'from': 'masantos a kabuasan', 'pangasinan': 'masantos ya kabwasan', 'english': 'good morning',
     'picture': '🌅', 'source': SOURCE},
    {'topic_id': 211, 'from': 'tila la', 'pangasinan': 'onpatanir', 'english': 'goodbye', 'picture': '👋', 'source': 'iGiya'},
    {'topic_id': 211, 'from': 'onla kami la', 'pangasinan': 'onla kami la', 'english': 'we are going now', 'picture': '🚶',
     'source': 'B'},
]


def update(path: Path, server: bool):
    data = json.loads(path.read_text(encoding='utf8'))
    data['version'] = 4
    topics = {t['topic_id']: t for t in data['topics']}
    for tid, name, lesson, order in NEW_TOPICS:
        row = {'topic_id': tid, 'name': name, 'category': 'Phrases', 'lesson': lesson, 'sort_order': order}
        if not server:
            row['word_count'] = 0
        topics.setdefault(tid, row)
    data['topics'] = sorted(topics.values(), key=lambda t: (t['sort_order'], t['topic_id']))
    words = data['words']
    for c in CORRECTIONS:
        for w in words:
            if w['topic_id'] == c['topic_id'] and w['pangasinan'] == c['from']:
                w.update(pangasinan=c['pangasinan'], syllables=syllabify(c['pangasinan']), english=c['english'],
                         picture=c['picture'], stress=None)
                if server:
                    w['source'] = c['source']
    have = {(w['topic_id'], w['pangasinan']) for w in words}
    next_id = max(w['word_id'] for w in words) + 1
    for tid, pang, eng, pic in PHRASES:
        if (tid, pang) in have:
            continue
        row = {'word_id': next_id, 'topic_id': tid, 'pangasinan': pang, 'syllables': syllabify(pang), 'stress': None,
               'english': eng, 'picture': pic, 'color_hex': None}
        row.update({'source': SOURCE} if server else {'image_file': None, 'audio_file': None})
        words.append(row)
        next_id += 1
    if server:
        data['corrections'] = [{**c, 'syllables': syllabify(c['pangasinan'])} for c in CORRECTIONS]
        if 'Parents Abroad' not in data['sources']:
            data['sources'] += ('; Trinidad, J. S. Learn Pangasinan Words: commonly-used Pangasinan sentences '
                                '(Parents Abroad, https://jstrinidad18.wixsite.com/parentsabroad/books), source "PA"')
    else:
        counts = {}
        for w in words:
            counts[w['topic_id']] = counts.get(w['topic_id'], 0) + 1
        for t in data['topics']:
            t['word_count'] = counts.get(t['topic_id'], 0)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n', encoding='utf8')
    print(f'{path.name}: {len(data["topics"])} topics, {len(words)} words')


if __name__ == '__main__':
    assert syllabify('man-aral ak la') == 'man-a-ral ak la', syllabify('man-aral ak la')
    assert syllabify('masantos ya kabwasan') == 'ma-san-tos ya ka-bwa-san'
    update(SERVER, server=True)
    update(APP, server=False)
