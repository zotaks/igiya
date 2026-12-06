"""
Builds a list of the most COMMON Pangasinan words (default 5,000) from real Pangasinan text,
for a native-speaker reviewer to check before the words go into iGiya.

    python tool/build_common_words.py                         (downloads the Leipzig corpus)
    python tool/build_common_words.py --leipzig pag_community_2017.tar.gz --text my_texts/ --top 5000

Sources (cite them in the paper):
  * Leipzig Corpora Collection, Pangasinan community corpus 2017 (pag_community_2017):
    6,012 sentences, 79,080 words, 11,854 different words.
    https://curl.corpora.uni-leipzig.de/languages/pag  (download: https://wortschatz.uni-leipzig.de/en/download)
    Goldhahn, D., Eckart, T., & Quasthoff, U. (2012). Building large monolingual dictionaries at the
    Leipzig Corpora Collection: From 100 to 200 languages. Proceedings of LREC 2012, 759-765.
  * --text: any other Pangasinan text you are allowed to use, as .txt files (DepEd mother-tongue
    learner materials, Pangasinan Wikipedia articles, stories written by teachers ...). More text
    makes the ranking more reliable: 79,080 words is small, so below about rank 2,000 many words
    appear only 2-3 times.
  * Meanings already in iGiya (backend/igiya/data/pangasinan_words.json: Benton 1971/2018 via ACD,
    ABVD) are filled in. Check new meanings in Benton, R. A. (2018). Pangasinan Dictionary.
    University of Hawai'i Press (open access, CC BY-NC-SA 4.0): https://muse.jhu.edu/book/61297

Output (in tool/out/):
  common_words_review.csv  rank, word, count, per million, syllables, meaning (if known), flags,
                           and empty columns for the reviewer: english, category, OK / fix
  common_words_import.csv  after review: only the rows marked OK with an English meaning, in the
                           columns Teacher Dashboard -> Words -> Import expects
                           (python tool/build_common_words.py --make-import)

Flags help the reviewer (nothing is removed automatically, Pangasinan shares words with Ilocano,
Tagalog and Spanish): english? / tagalog? / spanish? = also a common word in that language,
name? = mostly written with a capital letter, short = 1 letter.
"""
from __future__ import annotations

import argparse
import collections
import csv
import io
import json
import re
import sys
import tarfile
import unicodedata
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tool" / "out"
LEIPZIG_URL = "https://downloads.wortschatz-leipzig.de/corpora/pag_community_2017.tar.gz"
WORDS_JSON = ROOT / "backend" / "igiya" / "data" / "pangasinan_words.json"

ENGLISH = set("""the a an and or of to in on at for with is are was were be been it this that he she they we you i
my your his her our their not no yes but if so as by from up down out about what who how when where why all
can will would just do does did have has had me him them us there here one two three new good man day""".split())
TAGALOG = set("""ang ng mga sa si ni kay nang ay at na ka ko mo niya natin namin ninyo nila ito iyan iyon dito
diyan doon hindi oo opo po ba lang din rin pa may mayroon wala kung para pero dahil kasi""".split())
SPANISH = set("""el la los las de del y que en por con para un una es se lo como pero mas muy""".split())

WORD = re.compile(r"[^\W\d_]+(?:[-'’][^\W\d_]+)*", re.UNICODE)


def norm(token: str) -> str:
    t = unicodedata.normalize("NFC", token.lower()).replace("’", "'")
    return t.strip("-'")


def syllabify(word: str) -> str:
    """Same rule as syllabify_word() in backend/igiya/api/words_lib.php: (C)V(C), "ng" is one
    consonant, one consonant between vowels starts the next syllable (a-so), two are split (am-pe),
    of three the last two stay together when they are like "pl", "tr" (sam-plo)."""
    if " " in word:
        return " ".join(syllabify(w) for w in word.split())
    ph, i = [], 0
    while i < len(word):
        if word[i] == "n" and i + 1 < len(word) and word[i + 1] == "g":
            ph.append("ng"); i += 2; continue
        if word[i] not in "-'":
            ph.append(word[i])
        i += 1
    vowels = [k for k, p in enumerate(ph) if p in ("a", "e", "i", "o", "u", "ë", "á", "é", "í", "ó", "ú")]
    if len(vowels) <= 1:
        return "".join(ph)
    onset2 = {"br", "dr", "gr", "kr", "pr", "tr", "fr", "bl", "kl", "gl", "pl", "fl", "ts"}
    bounds = []
    for a, b in zip(vowels, vowels[1:]):
        n = b - a - 1
        if n <= 0:
            bounds.append(b)
        elif n <= 2:
            bounds.append(b - 1)
        else:
            bounds.append(b - 2 if ph[b - 2] + ph[b - 1] in onset2 else b - 1)
    parts, start = [], 0
    for bnd in bounds:
        parts.append("".join(ph[start:bnd])); start = bnd
    parts.append("".join(ph[start:]))
    return "-".join(parts)


def leipzig_counts(path: Path) -> tuple[collections.Counter, collections.Counter]:
    """(word counts, how often each word was capitalised) from a Leipzig corpus .tar.gz."""
    counts, caps = collections.Counter(), collections.Counter()
    with tarfile.open(path, "r:gz") as tar:
        members = {Path(m.name).name: m for m in tar.getmembers() if m.isfile()}
        words = next((m for n, m in members.items() if n.endswith("-words.txt")), None)
        sentences = next((m for n, m in members.items() if n.endswith("-sentences.txt")), None)
        if sentences is not None:          # count ourselves: also tells us about capital letters
            for line in io.TextIOWrapper(tar.extractfile(sentences), encoding="utf-8"):
                text = line.split("\t", 1)[-1]
                for i, m in enumerate(WORD.finditer(text)):
                    w = norm(m.group())
                    if w:
                        counts[w] += 1
                        if m.group()[:1].isupper() and i > 0:
                            caps[w] += 1
        elif words is not None:
            for line in io.TextIOWrapper(tar.extractfile(words), encoding="utf-8"):
                parts = line.rstrip("\n").split("\t")
                if len(parts) >= 3 and parts[2].isdigit():
                    w = norm(parts[1])
                    if WORD.fullmatch(w or "-"):
                        counts[w] += int(parts[2])
                        if parts[1][:1].isupper():
                            caps[w] += int(parts[2])
        else:
            sys.exit(f"{path} has no *-sentences.txt or *-words.txt (is it a Leipzig corpus?)")
    return counts, caps


def text_counts(folder: Path) -> tuple[collections.Counter, collections.Counter]:
    counts, caps = collections.Counter(), collections.Counter()
    files = [folder] if folder.is_file() else sorted(folder.rglob("*.txt"))
    for f in files:
        for line in f.read_text(encoding="utf-8", errors="replace").splitlines():
            for i, m in enumerate(WORD.finditer(line)):
                w = norm(m.group())
                if w:
                    counts[w] += 1
                    if m.group()[:1].isupper() and i > 0:
                        caps[w] += 1
    return counts, caps


def known_meanings() -> dict[str, str]:
    try:
        data = json.loads(WORDS_JSON.read_text(encoding="utf-8"))
        return {w["pangasinan"].lower(): w["english"] for w in data["words"]}
    except Exception:
        return {}


def build(args):
    counts, caps = collections.Counter(), collections.Counter()
    if not args.no_leipzig:
        path = Path(args.leipzig) if args.leipzig else OUT / "pag_community_2017.tar.gz"
        if not path.exists():
            OUT.mkdir(parents=True, exist_ok=True)
            print(f"Downloading {LEIPZIG_URL} …")
            try:
                urllib.request.urlretrieve(LEIPZIG_URL, path)
            except Exception as e:
                sys.exit(f"Download failed ({e}). Download the Pangasinan corpus by hand from "
                         "https://wortschatz.uni-leipzig.de/en/download (Pangasinan) and run again with --leipzig <file>.")
        c, k = leipzig_counts(path)
        counts.update(c); caps.update(k)
        print(f"Leipzig: {sum(c.values()):,} words, {len(c):,} different")
    for t in args.text or []:
        c, k = text_counts(Path(t))
        counts.update(c); caps.update(k)
        print(f"{t}: {sum(c.values()):,} words, {len(c):,} different")
    if not counts:
        sys.exit("No text was read.")
    total = sum(counts.values())
    meanings = known_meanings()
    OUT.mkdir(parents=True, exist_ok=True)
    out = OUT / "common_words_review.csv"
    with out.open("w", newline="", encoding="utf-8-sig") as f:      # utf-8-sig: opens right in Excel
        w = csv.writer(f)
        w.writerow(["rank", "pangasinan", "count", "per_million", "syllables", "meaning_in_igiya", "flags",
                    "english (reviewer)", "category (reviewer)", "reviewer: OK / fix"])
        for rank, (word, n) in enumerate(counts.most_common(args.top), 1):
            flags = [name for name, test in (
                ("english?", word in ENGLISH), ("tagalog?", word in TAGALOG), ("spanish?", word in SPANISH),
                ("name?", caps[word] > 0.6 * n), ("short", len(word) == 1)) if test]
            w.writerow([rank, word, n, round(n / total * 1e6, 1), syllabify(word), meanings.get(word, ""),
                        " ".join(flags), meanings.get(word, ""), "", ""])
    once = sum(1 for _, n in counts.most_common(args.top) if n <= 2)
    print(f"\nSaved {min(args.top, len(counts)):,} words to {out}")
    print(f"{once:,} of them were seen only once or twice: add more Pangasinan text (--text) for a more reliable list.")
    print("Next: the language reviewer fills 'english', 'category' and 'OK' in Excel, saves as CSV, then run --make-import.")


def make_import(args):
    src = Path(args.review or OUT / "common_words_review.csv")
    rows = list(csv.DictReader(src.open(encoding="utf-8-sig")))
    out = OUT / "common_words_import.csv"
    kept = 0
    with out.open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["pangasinan", "english", "category", "syllables"])
        for r in rows:
            ok = (r.get("reviewer: OK / fix") or "").strip().lower() in ("ok", "yes", "y", "✓")
            english = (r.get("english (reviewer)") or "").strip()
            if ok and english:
                w.writerow([r["pangasinan"], english, (r.get("category (reviewer)") or "Everyday Words").strip(), r["syllables"]])
                kept += 1
    print(f"{kept:,} reviewed words saved to {out}. Open it in Excel, copy the rows, and paste them in "
          "Teacher Dashboard → Words → Import words.")


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--leipzig", help="the Leipzig Pangasinan corpus .tar.gz (downloaded if not given)")
    p.add_argument("--no-leipzig", action="store_true", help="use only --text")
    p.add_argument("--text", action="append", help="a .txt file or a folder of .txt files with Pangasinan text")
    p.add_argument("--top", type=int, default=5000)
    p.add_argument("--make-import", action="store_true", help="turn the reviewed CSV into the import file")
    p.add_argument("--review", help="the reviewed CSV (default tool/out/common_words_review.csv)")
    args = p.parse_args(argv)
    make_import(args) if args.make_import else build(args)


if __name__ == "__main__":
    main()
