# Word bank and vocabulary references

## What the word bank is

The word bank holds real Pangasinan words that are **not in the lessons yet**. Learners never get them
(the app's word list, `words.php` and `topics.php`, only reads the lesson words). Each bank word is:

| Status | Meaning |
|---|---|
| Needs native voice recording | no native speaker recording yet |
| Recorded | a native speaker recorded it: ready for a teacher to add |
| In the lessons | a teacher added it: it is a normal lesson word now (Learn Words, Word Map, activities) |
| Removed | a teacher pulled it from the list (can be put back) |

Teacher Dashboard → Content → **Word bank**: record a word, change its class (category), add it to the
lessons (one word, or every recorded word at once), remove it or put it back, and import more words.
A native speaker far away can record bank words with the **Recording Studio** link; they are listed after the
lesson words as "Word bank (not in lessons yet)".

When a word is added, it goes into a lesson of its class. If that class's last lesson is full (10 words), a new
lesson is made **after** the existing ones, so Word Map levels and the stars learners already earned stay the same.

All counts are counted by the server from the database at that moment (`api/library.php`); nothing is typed in:

- Teacher Dashboard: *N words in lessons · N with native voice · N need native voice recording · N recorded, ready to add*
- Learners (My Progress): *N words to learn · N more words are coming soon: they are waiting for a native speaker to record them*

## Where the bank words come from

`backend/igiya/data/word_bank.json` (28 words) is built by `tool/build_word_bank.py` from the two open datasets the
lesson list already uses. The script skips every word already in the lessons, including other spellings of it
(Benton's morpheme hyphens like *man-sorsor* = *mansorsor*, and older Spanish-style spellings in ABVD like
*lucasan* = *lukasan*, *agueyet* = *ageyet*), the words removed for children in `tool/vocab_v5.py`, and meanings
not suitable for elementary learners. After that, only 28 new entries remain in those two datasets: almost all of
their Pangasinan words are already in iGiya.

To grow the bank toward thousands of words, add entries from a source you can cite, through Word bank → Import:

- Benton's *Pangasinan Dictionary* (PDF, CC BY-NC-SA): copy entries with their page number into the import.
- `tool/build_common_words.py`: ranks the most frequent words in the Leipzig Pangasinan corpus; a native speaker
  reviews them (`tool/out/common_words_review.csv`) before they are imported.

Meanings and spellings come from the sources as published and still need a native speaker's review before
they are added to the lessons.

## Lesson words (current) by source

Counted from the `source` field of `backend/igiya/data/pangasinan_words.json` (1,099 entries):

| Source in the data | Words |
|---|---|
| Benton 1971 via ACD (CC BY 4.0) | 825 |
| ABVD (CC BY 4.0) | 205 |
| PA: Trinidad, *Learn Pangasinan Words* | 29 |
| B: Benton, Swadesh basic word list | 21 |
| W: Wikipedia, numbers | 10 |
| B, C / C: Benton + I Love Pangasinan, colors | 6 |
| iGiya: written by the team (needs a reviewer or a source) | 2 |
| G: Glosbe | 1 |

Note: the ACD dataset's own bibliography gives its Pangasinan source (`benton1971`) as Benton's *Pangasinan
Reference Grammar* (1971), while iGiya's data calls it the *Pangasinan Dictionary* (also 1971). Cite the ACD
dataset and "Benton (1971), as cited in ACD" unless you confirm which book the entries come from.

## References (APA)

Benton, R. A. (1971). *Pangasinan dictionary*. University of Hawai'i Press. https://manifold.uhpress.hawaii.edu/projects/pangasinan-dictionary

Benton, R. A. (1971). *Pangasinan reference grammar*. University of Hawai'i Press. Basic vocabulary list: https://archive.org/details/rosettaproject_pag_vocab-1

Blust, R., Trussel, S., Forkel, R., & Smith, A. D. (n.d.). *Austronesian Comparative Dictionary* (CLDF dataset lexibank/acd) [Data set]. CC BY 4.0. https://github.com/lexibank/acd (cite the DOI of the release you used)

Greenhill, S. J., Blust, R., & Gray, R. D. (2008). The Austronesian Basic Vocabulary Database: From bioinformatics to lexomics. *Evolutionary Bioinformatics, 4*, 271–283. Data: https://github.com/lexibank/abvd (CC BY 4.0)

Trinidad, J. S. (n.d.). *Learn Pangasinan words: Commonly-used Pangasinan sentences*. Parents Abroad. https://jstrinidad18.wixsite.com/parentsabroad/books

Wikipedia contributors. (n.d.). Pangasinan language. In *Wikipedia*. https://en.wikipedia.org/wiki/Pangasinan_language

I Love Pangasinan. (n.d.). *Saray kolor ëd Pangasinan*. https://ilovepangasinan.com/mother-tongue-pangasinan-saray-kolor-ed-pangasinan/

Glosbe. (n.d.). *Pangasinan–English dictionary*. https://glosbe.com/pag/en/abong

Goldhahn, D., Eckart, T., & Quasthoff, U. (2012). Building large monolingual dictionaries at the Leipzig Corpora Collection. *Proceedings of LREC 2012* (only if the corpus route is used).
