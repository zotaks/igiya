"""Builds backend/igiya/data/word_bank.json: real Pangasinan entries that are NOT yet in iGiya's lessons.

Sources (both CC BY 4.0): Benton 1971 entries in lexibank/acd (Language 920) and ABVD Pangasinan (Language 405).
Usage: python build_bank.py <project_root> <acd_forms.csv> <abvd_forms.csv> <abvd_parameters.csv>
"""
import csv
import json
import re
import sys
import unicodedata
from pathlib import Path

root = Path(sys.argv[1])
sys.path.insert(0, str(root / 'tool'))
from add_phrases_v4 import syllabify  # noqa: E402  same syllable rule as words_lib.php
import vocab_v5  # noqa: E402  the child-safety removals already used for the lesson words

acd_forms, abvd_forms, abvd_params = sys.argv[2:5]

ACCENTED = {'á': 'a', 'à': 'a', 'â': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'í': 'i', 'ì': 'i', 'î': 'i',
            'ó': 'o', 'ò': 'o', 'ô': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u'}

# Not for elementary learners (same spirit as tool/vocab_v5.py REMOVALS), checked on the English meaning.
UNSAFE = re.compile(r"\b(sex\w*|copulat\w*|penis|vagina|vulva|testic\w*|scrotum|genital\w*|anus|buttock\w*|breast\w*|nipple\w*|"
                    r"semen|menstr\w*|pregnan\w*|womb|prostitut\w*|adulter\w*|lewd|lust\w*|naked|nude|whore|rape\w*|"
                    r"kill\w*|murder\w*|slaughter\w*|stab\w*|behead\w*|corpse|blood|gun|rifle|weapon\w*|bomb\w*|war\b|"
                    r"poison\w*|suicid\w*|hang\w* (him|her|one)self|torture\w*|beat(ing)? up|"
                    r"drunk\w*|liquor|wine|gin\b|beer|intoxicat\w*|gambl\w*|cockfight\w*|bet(ting)?\b|steal\w*|thief|theft|"
                    r"stupid|idiot|fool\w*|insult\w*|curse\w*|swear\w*|devil|demon|witch\w*|sorcer\w*|ghost\w*|evil spirit|"
                    r"excrement|feces|faeces|shit|defecat\w*|urin\w*|fart\w*|vomit\w*|pus\b|"
                    r"whip\w*|lash\w*|welt|tobacco|cigar\w*|slave\w*|ugly|fat person|cripple\w*|deaf|dumb|retard\w*|harelip|cross-eyed|dwarf|leper|"
                    r"bastard|illegitimate|concubine|mistress|homosexual|effeminate)\b", re.I)


def plain(form: str):
    """'baléy' -> ('baley', stressed vowel index 1-based among vowels or None)."""
    s = unicodedata.normalize('NFC', form.strip().lower())
    out, stress_vowel, vowel_no = [], None, 0
    for ch in s:
        if ch in ACCENTED:
            vowel_no += 1
            stress_vowel = vowel_no
            out.append(ACCENTED[ch])
        else:
            if ch in 'aeiouë':
                vowel_no += 1
            out.append(ch)
    return ''.join(out), stress_vowel


def variant_key(word: str) -> str:
    """One key for spellings of the same word: Benton's morpheme hyphens, old Spanish-style spelling (c/qu -> k,
    'ao'/'oa' -> w, 'ue' -> we, 'gu' before e/i), as in ABVD's 'lucasan' = 'lukasan', 'caoigi' = 'kawigi'."""
    w = word.replace('-', '').replace(' ', '')
    w = w.replace('ë', 'e')
    w = re.sub(r'qu', 'k', w)
    w = re.sub(r'gu(?=[ei])', 'g', w)
    w = w.replace('c', 'k')
    w = w.replace('ao', 'aw').replace('oa', 'wa').replace('oe', 'we').replace('ue', 'we').replace('ua', 'wa')
    w = w.replace('ia', 'ya').replace('io', 'yo')
    w = re.sub(r'(.)\1', r'\1', w)
    w = w.replace('u', 'o')  # Pangasinan u/o are spelled both ways (kutkot/kotkot)
    return w


def stress_syllable(syllables: str, stress_vowel):
    if not stress_vowel:
        return None
    seen = 0
    for i, syl in enumerate(syllables.split('-'), 1):
        seen += sum(1 for c in syl if c in 'aeiouë')
        if seen >= stress_vowel:
            return i
    return None


MD_LINK = re.compile(r'\[([^\]]*)\]\([^)]*\)')


def clean_gloss(text: str) -> str:
    t = MD_LINK.sub(r'\1', text or '')
    t = t.replace('_', '').replace('*', '')
    t = re.split(r'(?:;|\(| e\.g\.| cf\.| -- | — |\bsee\b)', t)[0]
    t = re.sub(r'\s+', ' ', t).strip(' ,.:')
    if len(t) > 70:
        cut = t[:70]
        t = cut[:cut.rfind(',')] if ',' in cut else cut[:cut.rfind(' ')]
    return t.strip(' ,.:')


CATEGORIES = [
    ('Animals', r'\b(dog|cat|bird|fish|chicken|hen|rooster|pig|goat|cow|carabao|horse|snake|lizard|frog|insect|ant|bee|wasp|fly|mosquito|'
                r'louse|crab|shrimp|eel|turtle|monkey|rat|mouse|deer|duck|egg|feather|wing|tail|animal|worm|spider|beetle|butterfly|squid|shell|clam|snail)s?\b'),
    ('Body', r'\b(head|hair|eye|ear|nose|mouth|lip|tooth|teeth|tongue|neck|shoulder|arm|hand|finger|nail|leg|foot|feet|knee|'
             r'skin|bone|belly|stomach|back|chest|heart|liver|lung|cheek|chin|forehead|eyebrow|body|navel|throat|elbow|wrist|ankle|heel)s?\b'),
    ('Family', r'\b(father|mother|child|son|daughter|brother|sister|sibling|grand\w+|aunt|uncle|cousin|nephew|niece|wife|husband|spouse|'
               r'parent|baby|twin|in-law|relative|family|godparent|godchild)s?\b'),
    ('Food', r'\b(rice|food|eat|cook\w*|meal|fruit|banana|coconut|mango|bean|vegetable|meat|salt|sugar|vinegar|soup|bread|cake|'
             r'drink|water to drink|corn|yam|taro|cassava|pepper|ginger|onion|garlic|oil|honey|spice|sweet|sour|bitter|taste)s?\b'),
    ('Colors', r'\b(red|white|black|yellow|blue|green|color|colour|brown|orange|violet|purple|gr[ae]y)\b'),
    ('Numbers', r'\b(one|two|three|four|five|six|seven|eight|nine|ten|hundred|thousand|first|second|third|number|count|half|pair)\b'),
    ('Nature', r'\b(sun|moon|star|sky|cloud|rain|wind|storm|thunder|lightning|fire|smoke|earth|soil|sand|stone|rock|mountain|hill|'
               r'river|sea|lake|water|wave|flood|dust|mud|ash|weather|day|night|dawn)s?\b'),
    ('Plants & Farming', r'\b(tree|plant|leaf|leaves|root|seed|flower|grass|bamboo|vine|branch|bark|field|farm\w*|harvest|plow|weed|palm|nipa|sprout)s?\b'),
    ('Home', r'\b(house|home|roof|wall|floor|door|window|stair\w*|room|kitchen|table|chair|bed|mat|pillow|pot|jar|basket|plate|cup|'
             r'spoon|bowl|broom|stove|ladder|post|fence|yard)s?\b'),
    ('Clothes', r'\b(cloth\w*|shirt|dress|skirt|pants|hat|shoe|slipper|belt|ring|earring|necklace|comb|needle|thread|sew\w*|weave\w*|blanket)s?\b'),
    ('Things & Tools', r'\b(knife|bolo|axe|hammer|nail|rope|string|net|hook|tool|box|bag|sack|stick|pole|wood|money|coin|gold|silver|'
                       r'iron|paper|book|ball|toy|boat|cart|wheel|chain|lamp|candle|key)s?\b'),
    ('Places', r'\b(road|path|street|town|village|city|market|church|school|place|bridge|field|land|island|shore|bank|side|corner|'
               r'north|south|east|west|left|right|inside|outside|near|far|above|below|top|bottom)\b'),
    ('Time', r'\b(day|night|morning|noon|afternoon|evening|today|tomorrow|yesterday|week|month|year|time|season|hour|now|later|early|late|age)s?\b'),
    ('Feelings', r'\b(happy|sad|angry|afraid|fear|shy|ashamed|love|like|tired|hungry|thirsty|cry|laugh|smile|feel\w*|worry|lonely|proud|glad|homesick\w*)\b'),
    ('People & Work', r'\b(person|people|man|woman|boy|girl|friend|teacher|farmer|fisherman|worker|work|chief|leader|neighbor|guest|'
                      r'stranger|carpenter|priest|owner|servant|buyer|seller)s?\b'),
]
CATEGORIES = [(c, re.compile(p, re.I)) for c, p in CATEGORIES]


def category(english: str) -> str:
    if re.match(r'^to\s|^be\s|^become\s', english, re.I):
        return 'Action Words'
    for c, rx in CATEGORIES:
        if rx.search(english):
            return c
    if re.search(r'\b\w+(ful|ous|ive|less|ish|y)\b$', english) and len(english.split()) <= 2:
        return 'Describing Words'
    if re.match(r'^[a-z]+$', english) and english.endswith(('ing',)):
        return 'Action Words'
    return 'Everyday Words'


# Meanings the source gives only as grammar notes, said plainly for teachers.
GLOSS_FIX = {
    'si': 'marker before a person\'s name',
    'so': 'marker before a thing (the)',
    'ka': 'you (one person, familiar)',
    'kuan': 'it is said, they say',
    'ay': 'oh! (hesitation or surprise)',
    'awey': 'I don\'t know!',
}
SKIP = {'ka an', 'lee t'}   # broken entries (an affix written as a word, a cut-off form)


def main():
    lesson = json.load(open(root / 'backend/igiya/data/pangasinan_words.json', encoding='utf-8'))
    have = {variant_key(plain(w['pangasinan'])[0]) for w in lesson['words']}
    removed = {variant_key(plain(p)[0]) for p, *_ in vocab_v5.REMOVALS}
    keys = {}

    entries = {}

    def add(form, gloss, source, ref):
        if not form or form.startswith('-') or form.endswith('-') or '(' in form or '/' in form:
            return
        word, sv = plain(form)
        word = word.replace('-', '')                 # Benton's morpheme breaks: man-sorsor -> mansorsor
        if not re.fullmatch(r"[a-zë]+(?: [a-zë]+)?", word) or len(word) < 2:
            return
        key = variant_key(word)
        if key in have or key in removed or word in SKIP:
            return
        if key in keys and keys[key] != word:      # another spelling of a bank word: keep the first (Benton)
            word = keys[key]
        keys.setdefault(key, word)
        english = GLOSS_FIX.get(word, clean_gloss(gloss))
        if not english or len(english) < 2 or UNSAFE.search(gloss or '') or UNSAFE.search(english):
            return
        e = entries.get(word)
        if e is None:
            syl = syllabify(word)
            entries[word] = {'pangasinan': word, 'syllables': syl, 'stress': stress_syllable(syl, sv), 'english': english,
                             'category': 'Everyday Words' if word in GLOSS_FIX else category(english), 'source': source, 'source_ref': ref}
        elif english.lower() not in e['english'].lower() and len(e['english']) + len(english) < 60:
            e['english'] += ', ' + english

    for r in csv.DictReader(open(acd_forms, encoding='utf-8')):
        if r['Language_ID'] == '920':
            add(r['Form'], r['Description'], 'Benton 1971 via ACD (CC BY 4.0)', 'lexibank/acd form ' + r['ID'])
    params = {p['ID']: p['Name'] for p in csv.DictReader(open(abvd_params, encoding='utf-8'))}
    for r in csv.DictReader(open(abvd_forms, encoding='utf-8')):
        if r['Language_ID'] == '405':
            add(r['Form'], params.get(r['Parameter_ID'], ''), 'ABVD (CC BY 4.0)', 'lexibank/abvd form ' + r['ID'])

    rows = sorted(entries.values(), key=lambda e: (e['category'], e['pangasinan']))
    for i, e in enumerate(rows, 1):
        e['bank_id'] = i
    out = {
        'version': 1,
        'note': 'iGiya word bank: real Pangasinan entries that are NOT in the lessons yet. The app never shows them to learners. '
                'Each waits for a native speaker recording and a teacher decision (Teacher Dashboard -> Word bank: adopt into a '
                'lesson, or remove). Category is only a suggestion from the English meaning; the teacher can change it. '
                'Meanings and spellings come from the sources as published and still need a native speaker review.',
        'sources': 'Benton, R. A. (1971), as published in the Austronesian Comparative Dictionary (Blust, Trussel, Forkel & Smith), '
                   'lexibank/acd, CC BY 4.0; Greenhill, Blust & Gray (2008), Austronesian Basic Vocabulary Database, lexibank/abvd '
                   '(language 405), CC BY 4.0.',
        'count': len(rows),
        'words': [{k: e[k] for k in ('bank_id', 'pangasinan', 'syllables', 'stress', 'english', 'category', 'source', 'source_ref')} for e in rows],
    }
    path = root / 'backend/igiya/data/word_bank.json'
    path.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    from collections import Counter
    print(len(rows), Counter(e['category'] for e in rows).most_common())


main()
