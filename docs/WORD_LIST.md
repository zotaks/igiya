# Word list (1,095 words)

iGiya now has **1,095 Pangasinan words in 117 lessons** (about 10 words each, grouped by category: Animals, Body,
Family, Nature, Colors, Numbers, Home, Food, Plants & Farming, Water & Sea, Clothes, People & Work, Things & Tools,
Places, Time, Feelings, Describing Words, Action Words, Everyday Words). The full list with syllables, the stressed
syllable and a column for the reviewer is in `docs/pangasinan_words.csv` (open it in Excel).

| Where the words come from | Words | License |
|---|---|---|
| The 35 starter words below (checked against the sources listed under them) | 35 | — |
| Austronesian Comparative Dictionary (Blust, Trussel & Smith), lexibank/acd. Its Pangasinan forms and glosses come from Benton (1971), *Pangasinan Dictionary*, with the stressed vowel marked | 855 | CC BY 4.0 |
| Austronesian Basic Vocabulary Database (Greenhill, Blust & Gray), lexibank/abvd, language 405 | 205 | CC BY 4.0 |

**Why not 5,000 yet?** These are all the Pangasinan words that are available under an open license. Copying a
whole published dictionary would break its copyright, and invented words would teach children wrong Pangasinan.
To reach 5,000, a Pangasinan speaker (or a dictionary you have permission to use) can add words with
**Teacher Dashboard → Words → Import words** (paste rows from Excel) or `http://localhost/igiya/tools/import_words.php`
(a CSV file). Columns: `pangasinan, english, category, syllables, stress, say_as, picture`. Missing syllables are
made automatically, and words go into new lessons of 10.

**Please review.** Words from the dictionaries are marked "⚠️ Check" in the Word manager. Spelling varies by town,
and Benton (1971) uses older spellings (*olo* where many now write *ulo*). Use **Download list** (CSV), let a
Pangasinan speaker mark OK / fix in the last column, and fix words in the Word manager.

**Syllables and stress.** Syllables follow the Pangasinan (C)V(C) pattern, with *ng* as one sound (a-so, am-pu-ti,
sam-plo). The stressed syllable comes from Benton's accent marks (shown in capitals: a·SO) and is shown under every
answer choice. "Say it like" lets a teacher tell Giya's voice how to read a word whose spelling misleads it.

**Pictures.** 196 words have a picture (emoji, color or number); picture games (Listen & Find, Easy quiz) only use
those. Other words show the word itself in a circle until a picture is added (`assets/images/` + Word manager).

## Starter words (35)

Every word was checked against a published source. Have a native-speaker teacher in Pangasinan review the
spelling, syllable breaks and recordings before classroom use. Spelling varies by town, and Benton (1971) uses
older spellings, such as *olo* where many people now write *ulo*.

| Topic | Words |
|---|---|
| Animals | aso (dog), sira (fish), manok (bird / chicken), oleg (snake) |
| Body | olo (head), mata (eye), lima (hand), sali (foot), ngipen (tooth), dila (tongue) |
| Family | ama (father), ina (mother), ogaw (child) |
| Nature | agew (sun / day), bitewen (star), oran (rain), dayat (sea), bato (stone) |
| Colors | ambalanga (red), amputi (white), andëkët (black), duyaw (yellow), asul (blue), ampasesing (green) |
| Numbers | sakey, dua, talo, apat, lima, anem, pito, walo, siam, samplo (1–10) |
| Home | abong (house) |

The greeting **"Maabig ya agew!"** (good day) is used on the Home screen.

## Sources

- R. A. Benton, *Pangasinan Reference Grammar*, Basic Vocabulary (Swadesh 200-word list), University of Hawaii Press, 1971 (https://archive.org/details/rosettaproject_pag_vocab-1)
- R. A. Benton, *Pangasinan Dictionary*, University of Hawaii Press (https://manifold.uhpress.hawaii.edu/projects/pangasinan-dictionary)
- Wikipedia, "Pangasinan language": numbers and greetings (https://en.wikipedia.org/wiki/Pangasinan_language)
- I Love Pangasinan, "Saray Kolor ëd Pangasinan": colors (https://ilovepangasinan.com/mother-tongue-pangasinan-saray-kolor-ed-pangasinan/)
- Glosbe Pangasinan–English dictionary: abong = house, maabig ya agew = good day (https://glosbe.com/pag/en/abong)

*Nuang* (carabao) was left out on purpose: it is Ilocano, not Pangasinan.
- Blust, R., Trussel, S. & Smith, A. D. (2023). *CLDF dataset derived from Blust's "Austronesian Comparative Dictionary"* (lexibank/acd). CC BY 4.0.
- Greenhill, S. J., Blust, R. & Gray, R. D. (2008). The Austronesian Basic Vocabulary Database (lexibank/abvd). CC BY 4.0.

## Growing the list toward 5,000 common words

There is no published "5,000 most common Pangasinan words" list. A common-word list has to be counted from real
Pangasinan text, then checked by a native speaker. `tool/build_common_words.py` does the counting:

```bash
python tool/build_common_words.py                 # downloads the Leipzig Pangasinan corpus and ranks its words
python tool/build_common_words.py --text deped_pangasinan_modules/ --top 5000   # add more Pangasinan text
# the language reviewer fills english / category / OK in tool/out/common_words_review.csv, then:
python tool/build_common_words.py --make-import   # → tool/out/common_words_import.csv
```

Paste the import file's rows in Teacher Dashboard → Words → **Import words** (up to 6,000 at a time; a 5,000-word
import takes a few minutes, the app waits up to 15).

Sources for the list (cite them):

- **Frequency (which words are common):** Leipzig Corpora Collection, Pangasinan community corpus 2017
  (`pag_community_2017`: 6,012 sentences, 79,080 words, 11,854 different words),
  https://curl.corpora.uni-leipzig.de/languages/pag. Goldhahn, D., Eckart, T., & Quasthoff, U. (2012). Building large
  monolingual dictionaries at the Leipzig Corpora Collection: From 100 to 200 languages. *Proceedings of LREC 2012*.
  79,080 words is small: below about rank 2,000 most words occur only 2–3 times, so add more Pangasinan text
  (e.g. DepEd mother-tongue learner materials, stories by teachers) for a more reliable ranking.
- **Meanings and spelling:** Benton, R. A. (2018). *Pangasinan Dictionary*. University of Hawai'i Press. Open access,
  CC BY-NC-SA 4.0: https://muse.jhu.edu/book/61297 (also https://scholarspace.manoa.hawaii.edu).
- **Grammar / syllables:** Benton, R. A. (1971). *Pangasinan Reference Grammar*. University of Hawai'i Press, open
  access on ScholarSpace: https://scholarspace.manoa.hawaii.edu/items/e8b1b239-047e-4c6d-9627-c1b0e7540d36

`WORD_REVIEW_FLAGS.csv` lists entries of the current list the reviewer should check first (meanings that look cut off,
unusual spellings such as *bisokof* for "snail", probably *bisokol*).
