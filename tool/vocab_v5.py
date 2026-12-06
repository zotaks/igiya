"""Word list version 5: a child-safety review and a syllable recheck of the whole word list.

    python tool/vocab_v5.py

1. Removes words that are insults, slurs or teasing words, crude words (or that sound like crude Tagalog slang),
   and words about violence, gambling or crime: not for elementary learners (REMOVALS).
2. Fixes meanings that were cut off or unclear in the source dictionary (FIXES), and two phrases whose syllables
   did not follow the syllable rule.
3. Writes the list of removed words and fixes into the file, so a school's XAMPP applies them by itself the first
   time the app connects (words_lib.php ensure_vocabulary: "removals" and "fixes").

Updates backend/igiya/data/pangasinan_words.json, assets/data/words.json (the app's offline copy) and
backend/database/igiya.sql (a new installation starts without the removed words).
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tool'))
from add_phrases_v4 import syllabify  # noqa: E402  (the same syllable rule as words_lib.php)

SERVER = ROOT / 'backend' / 'igiya' / 'data' / 'pangasinan_words.json'
APP = ROOT / 'assets' / 'data' / 'words.json'
SQL = ROOT / 'backend' / 'database' / 'igiya.sql'
VERSION = 7  # 6, 7: picture checks after the 3D pictures (12 Nov 2026); same lists, run again

# (pangasinan, english as in the list, why)
REMOVALS = [
    ('tanga', 'stupid', 'insult'),
    ('emel', 'dumb', 'insult'),
    ('niduma', 'abnormal', 'insult'),
    ('bakla', 'homosexual, transvestite', 'often used to tease; dated meaning'),
    ('intsik', 'Chinese', 'often used as a slur'),
    ('bungis', 'harelip', 'used to tease'),
    ('doling', 'cross-eyed', 'used to tease'),
    ('bolilit', 'small person, dwarf', 'used to tease'),
    ('mantangay', "stand outside a person's house shouting insults", 'harassment'),
    ('mansabsab', 'to eat, to eat like a pig', 'used to tease'),
    ('mantai', 'defecate', 'crude'),
    ('etel', 'constipation', 'crude'),
    ('pokpok', 'shake off dust', 'sounds like crude Tagalog slang'),
    ('manpokpok', 'to shake off dust', 'sounds like crude Tagalog slang'),
    ('bolbol', 'thin porridge of boiled rice', 'sounds like crude Tagalog slang'),
    ('buek', 'drink excessively', 'drinking (buek "hair" stays)'),
    ('bitay', 'hang, execute by hanging', 'violence'),
    ('mamitay', 'to hang', 'violence'),
    ('labnot', 'grab and snatch with violence', 'violence'),
    ('sulit', 'cruelty, perversity, tyranny', 'not for children'),
    ('lipot', 'treachery', 'not for children'),
    ('paltik', 'gun', 'weapon'),
    ('langap', 'force a dog to eat by holding its mouth open and', 'cruelty to animals'),
    ('bulang', 'cockfight', 'gambling'),
    ('mibulang', 'participate in cockfighting', 'gambling'),
    ('poslit', 'smuggling', 'crime'),
    ('solambi', 'coquette', 'not for children'),
    ('ina', 'M', 'broken entry ("ina" mother stays)'),
    ('sikil', 'síkil', 'no meaning in the source'),
    ('samsam', 'samsám', 'no meaning in the source'),
]

# Changes to words that stay: {pangasinan, english_from?/english?, syllables?, pangasinan_from?}
FIXES = [
    {'pangasinan': 'lalong', 'english_from': 'rooster, cock', 'english': 'rooster'},
    {'pangasinan': 'ibeg', 'english_from': 'covet, desire, fall in love with', 'english': 'like, want, desire'},
    {'pangasinan': 'ansipa', 'english_from': 'type of river turtle )', 'english': 'a kind of river turtle'},
    {'pangasinan': 'balintawak', 'english_from': 'type of dress for women consisting of a gown with',
     'english': 'balintawak (a Filipino dress for women)'},
    {'pangasinan': 'sawali', 'english_from': 'flattened bamboo made into mat-like panels serving as',
     'english': 'woven bamboo wall panels'},
    {'pangasinan': 'tobong', 'english_from': 'length of bamboo hollowed out to serve as a container for',
     'english': 'hollow bamboo used as a container'},
    {'pangasinan': 'bongbong', 'english_from': 'container made from a hollow bamboo tube two or three',
     'english': 'container made from a bamboo tube'},
    {'pangasinan': 'ngosngos', 'english_from': 'jumping up and squealing etc. of dogs greeting their',
     'english': 'dogs jumping and squealing to greet their owner'},
    {'pangasinan': 'sapsap', 'english_from': 'kind of edible fish with flat', 'english': 'a kind of flat fish (slipmouth)'},
    {'pangasinan': 'atang', 'english_from': 'offering composed of coconut, cake', 'english': 'an offering of coconut and cakes'},
    {'pangasinan': 'gulaman', 'english_from': 'extract from agar-agar seaweed from which a jelly-like',
     'english': 'gulaman (seaweed jelly)'},
    {'pangasinan': 'loblob', 'english_from': 'to revive a fire or make it flare up by putting on more',
     'english': 'to make a fire flare up by adding wood'},
    {'pangasinan': 'atis', 'english_from': 'tree with sweet', 'english': 'sugar apple (atis)'},
    {'pangasinan': 'tebel', 'english_from': 'Ficus nota Merr., Moraceae )', 'english': 'tebel (a kind of fig tree)'},
    {'pangasinan': 'pidaso', 'english_from': "'piece'", 'english': 'piece'},
    {'pangasinan': 'talsik', 'english_from': 'splash!', 'english': 'splash'},
    {'pangasinan': 'kaban', 'english_from': 'cavan', 'english': 'cavan (a rice measure)'},
    {'pangasinan': 'salop', 'english_from': 'ganta', 'english': 'ganta (a rice measure)'},
    {'pangasinan': 'sigi', 'english_from': "expression equivalent to 'O.K.'", 'english': 'okay, go ahead'},
    # syllables (rule: words_lib.php syllabify_word)
    {'pangasinan': 'masantos ya kaagwan', 'syllables': 'ma-san-tos ya ka-ag-wan'},
    {'pangasinan': 'wadya ak', 'syllables': 'wad-ya ak'},
    # a spelling some databases still have (recorded that way in the Recording Studio)
    {'pangasinan_from': 'masantos ya kabuasan', 'pangasinan': 'masantos ya kabwasan', 'syllables': 'ma-san-tos ya ka-bwa-san'},
]


# Pictures: young learners take a picture literally, so it must show exactly the meaning. An emoji that shows
# something else (a beetle for "louse", a cloud for "cotton", a bucket for "well") is taken away: the card then
# shows the word itself, and the picture games leave the word out. (pangasinan, english, picture now, new or None)
PICTURES = [
    ('olo', 'head', '🙂', None), ('ulo', 'head', '🙂', None),
    ('ama', 'father', '👨', '👨‍👧'), ('ina', 'mother', '👩', '👩‍👧'),
    ('kuto', 'louse', '🪲', None),
    ('lua', 'tears', '💧', '😢'),
    ('buek', 'hair', '💇', None),
    ('beneg', 'back', '🧍', None),
    ('akulao', 'wife', '👰', None), ('masiken', 'husband', '🤵', None),
    ('singin', 'twin', '👯', None), ('siping', 'twin', '👯', None),
    ('buer', 'sand', '🏖️', None),
    ('anino', 'shadow', '👤', None),
    ('atep', 'roof', '🏠', None),
    ('bonga', 'fruit', '🍎', '🍎🍌🍇'), ('bunga', 'fruit', '🍎', '🍎🍌🍇'), ('prutas', 'fruit', '🍎', '🍎🍌🍇'),
    ('alar', 'fence', '🚧', None),
    ('dika', 'grass', '🌿', None),
    ('ulat', 'root', '🌱', None), ('lamot', 'root', '🌱', None),
    ('unas', 'sugarcane', '🎋', None),
    ('kapes', 'cotton', '☁️', None),
    ('takel', 'woods / forest', '🪵', '🌲🌳🌲'), ('kakyewan', 'woods / forest', '🪵', '🌲🌳🌲'),
    ('iket', 'net', '🥅', None),
    ('bobon', 'well', '🪣', None),
    ('abel', 'cloth', '🧵', None),
    ('oles', 'blanket', '🛏️', None),
    ('balkes', 'belt', '🎗️', None),
    ('ikamen', 'mat', '🧺', None),
    ('tao', 'people, persons', '👥', '🧑‍🤝‍🧑'),
    ('nabuas', 'tomorrow', '📅', None),
    ('pananak', 'time or month of delivery', '⏰', None),
    ('labi', 'night, evening', '🌙', '🌃'),
    ('dalin', 'earth / soil', '🌍', None),
    ('dapol', 'ash', '🌫️', None),
    ('tawen', 'sky', '🌌', None),
    ('ashoot', 'smoke', '💨', None), ('asiwek', 'smoke', '💨', None),
    ('sabit', 'thorn, spine, fish bone', '🌵', None),
    ('balitok', 'gold', '🥇', None),
    ('ilog', 'river', '🏞️', None),                 # mountains and a park, not clearly a river
    ('tapakan', 'slippers, sandals', '🩴', None),  # the drawing is hard to recognise
    ('kelpa', 'fog', '🌫️', None), ('mankekelpa', 'fog', '🌫️', None),   # a plain white square: not clearly fog
    ('salamat', 'thank you', '🙏', None),          # the folded hands picture is hard to recognise
    # words that had no picture: an exact 3D picture exists for them (checked one by one)
    ('baaw', 'cooked rice', None, '🍚'),
    ('payak', 'wing', None, '🪽'),
    ('mani', 'peanuts', None, '🥜'),
    ('oong', 'mushroom', None, '🍄'),
    ('sabol', 'fountain, spring', None, '⛲'),
    ('buknol', 'knot', None, '🪢'),
    ('sugigi', 'toothbrush', None, '🪥'),
    ('dalayap', 'lime', None, '🍋\u200d🟩'),
    ('patatanolen', 'firecracker', None, '🧨'),
    ('lata', 'tin can', None, '🥫'),
    ('pilak', 'silver, money', None, '🪙'),
    ('siwsiw', 'chick', None, '🐤'),
    ('belek', 'piglet, suckling pig', None, '🐖'),
    ('alumbayar', 'worm (earthworm)', None, '🪱'),
    ('itik', 'native duck', None, '🦆'),
    ('alama', 'small crabs', None, '🦀'),
    ('pagey', 'rice plant', None, '🌾'),
    ('pao', 'Indian mango', None, '🥭'),
    ('saba', 'variety of cooking banana with large squarish fruits', None, '🍌'),
    ('paypay', 'fan', None, '🪭'),
    ('kawing', 'link in a chain', None, '⛓️'),
    ('sapot', 'spiderweb', None, '🕸️'),
    # phrases: one picture each, never the same as another phrase
    ('komosta ka', 'how are you?', '👋', '😊'),
    ('onla kami la', 'we are going now', '🚶', '👨‍👩‍👧'),
    ('kanto ka la', 'where are you?', '❓', '🔎'),
    ('ampetang so panaon natan', 'the weather today is hot', '☀️', '🥵'),
    ('sakey ya ugaw', 'one child', '1️⃣', '🧒'),
    ('duwaran ugaw', 'two children', '2️⃣', '🧒🧒'),
    ('taluran ugaw', 'three children', '3️⃣', '🧒🧒🧒'),
    ('apatiran ugaw', 'four children', '4️⃣', '🧒🧒🧒🧒'),
    ('limaran ugaw', 'five children', '5️⃣', '🧒🧒🧒🧒🧒'),
]
for _p, _e, _old, _new in PICTURES:
    FIXES.append({'pangasinan': _p, 'english_from': _e, 'picture_from': _old, 'picture': _new})


def apply(words: list) -> list:
    gone = {(p, e) for p, e, _ in REMOVALS}
    out = [w for w in words if (w['pangasinan'], w['english']) not in gone]
    for f in FIXES:
        for w in out:
            if w['pangasinan'] != f.get('pangasinan_from', f['pangasinan']):
                continue
            if 'english_from' in f and w['english'] != f['english_from']:
                continue
            if 'picture_from' in f:
                if w.get('picture') == f['picture_from']:
                    w['picture'] = f['picture']
                continue
            if 'english' in f:
                w['english'] = f['english']
            if 'pangasinan_from' in f:
                w['pangasinan'] = f['pangasinan']
            if 'syllables' in f and w['syllables'] != f['syllables']:
                w['syllables'] = f['syllables']
                w['stress'] = None
    return out


def check(words: list):
    """Every word's syllables spell the word and follow the rule (or a fix above)."""
    fixed = {f['pangasinan'] for f in FIXES if 'syllables' in f}
    for w in words:
        if w['syllables'].replace('-', '') != w['pangasinan'].replace('-', '').lower():
            raise SystemExit(f"syllables do not spell the word: {w['pangasinan']} / {w['syllables']}")
        if w['pangasinan'] not in fixed and syllabify(w['pangasinan']) != w['syllables']:
            raise SystemExit(f"syllables do not follow the rule: {w['pangasinan']} / {w['syllables']}")
        n = len(re.split(r'[- ]', w['syllables']))
        if w['stress'] is not None and not 1 <= w['stress'] <= n:
            raise SystemExit(f"stress outside the word: {w['pangasinan']}")


def update(path: Path, server: bool):
    data = json.loads(path.read_text(encoding='utf8'))
    before = len(data['words'])
    data['words'] = apply(data['words'])
    check(data['words'])
    data['version'] = VERSION
    if server:
        data['removals'] = [{'pangasinan': p, 'english': e, 'why': why} for p, e, why in REMOVALS]
        data['fixes'] = FIXES
    else:
        count = {}
        for w in data['words']:
            count[w['topic_id']] = count.get(w['topic_id'], 0) + 1
        for t in data['topics']:
            t['word_count'] = count.get(t['topic_id'], 0)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n', encoding='utf8')
    print(f'{path.relative_to(ROOT)}: {before} -> {len(data["words"])} words')


def sql_text(s: str) -> str:
    return "'" + s.replace("'", "''") + "'"


def update_sql():
    """Rows look like:   (12,3,'ina','i-na',2,'mother','👩',NULL,'B'),"""
    lines = SQL.read_text(encoding='utf8').split('\n')
    row = re.compile(r"^  \((\d+),(\d+),('(?:[^']|'')*'),'[^']*',(?:\d+|NULL),('(?:[^']|'')*'),")
    gone = {(sql_text(p), sql_text(e)) for p, e, _ in REMOVALS}
    english = {(sql_text(f['pangasinan']), sql_text(f['english_from'])): sql_text(f['english'])
               for f in FIXES if 'english_from' in f and 'english' in f}
    pictures = {(sql_text(p), sql_text(e), 'NULL' if old is None else sql_text(old)): ('NULL' if new is None else sql_text(new))
                for p, e, old, new in PICTURES}
    out, removed = [], 0
    for line in lines:
        m = row.match(line)
        if m and (m.group(3), m.group(4)) in gone:
            removed += 1
            if line.rstrip().endswith(');'):          # it ended the INSERT: the row before it ends it now
                if not out[-1].rstrip().endswith('),'):
                    raise SystemExit('cannot remove the only row of an INSERT: ' + line)
                out[-1] = out[-1].rstrip()[:-1] + ';'
            continue
        if m:
            pic = re.match(r"('(?:[^']|'')*'|NULL)", line[m.end():])
            key = (m.group(3), m.group(4), pic.group(1) if pic else '')
            if key in pictures:
                line = line[:m.end()] + pictures[key] + line[m.end() + len(pic.group(1)):]
        if m and (m.group(3), m.group(4)) in english:
            new = english[(m.group(3), m.group(4))]
            line = line[:m.start(4)] + new + line[m.end(4):]
        out.append(line)
    SQL.write_text('\n'.join(out), encoding='utf8')
    print(f'{SQL.relative_to(ROOT)}: {removed} rows removed')


if __name__ == '__main__':
    update(SERVER, server=True)
    update(APP, server=False)
    update_sql()
