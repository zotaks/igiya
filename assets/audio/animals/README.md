# Real animal sounds

These are **real recordings of the animals**, not AI or synthetic voices. They play with the **Animal sound** button
on a word card (Learn Words) for the words listed in `animals.json`.

All come from **ESC-50**, a research dataset of real field recordings collected from Freesound.org:
Piczak, K. J. (2015). ESC: Dataset for Environmental Sound Classification. *Proceedings of the 23rd ACM International
Conference on Multimedia*, 1015–1018. https://doi.org/10.1145/2733373.2806390 — https://github.com/karolpiczak/ESC-50

Only clips whose original Freesound license is **CC0** (public domain) or **CC BY** (credit the author) were used.
Each was trimmed to the call (at most 3.5 s), faded in/out and set to the same loudness.

| File | Sound | Used for | Original recording (author, license) |
|---|---|---|---|
| dog.mp3 | dog barking | aso | freesound.org/s/114280 — plingativator, CC BY |
| hen.mp3 | hen clucking | manok | freesound.org/s/120586 — dobroide, CC BY |
| rooster.mp3 | rooster crowing | lalong | freesound.org/s/149189 — videog, CC0 |
| crow.mp3 | crow cawing | owak | freesound.org/s/188287 — pepv, CC0 |
| cat.mp3 | cat meowing | pusa | freesound.org/s/256452 — philsapphire, CC0 |
| kitten.mp3 | high cat meow | koting | freesound.org/s/259169 — xtrgamr, CC BY |
| birds.mp3 | birds singing | taras, uni | freesound.org/s/122616 — urupin, CC0 |
| crickets.mp3 | crickets chirping | koryat | freesound.org/s/134802 — ianjuby, CC0 |
| pig.mp3 | pig squealing | belek | freesound.org/s/103420 — confusion_music, CC BY |
| buzzing.mp3 | flying insect buzzing | akot (wasp) | freesound.org/s/130891 — toyoto, CC BY |
| cow.mp3 | cow mooing (bovine bellow) | ngalngal | freesound.org/s/58277 — Benboncan, CC BY |

Full details (original file names, exact links) are in `CREDITS.json`. CC BY requires this credit to stay with the
app; put it in the app's About/credits page and in the paper.

## Not covered yet (add your own recordings)

No suitable real recording was available for: kanding (goat), itik (duck), siwsiw (chick), bakes (monkey),
utot (rat), paniki (bat), ageyet (mosquito), kalabaw/carabao. To add one:

1. Find a real recording with a **CC0 or CC BY** license (Freesound.org: filter by license; Xeno-canto.org for
   birds; or record the animal yourself — village carabao, goats and ducks are easy to record).
2. Trim it to 1–3 s, save as MP3 in this folder, add `"word": "file.mp3"` to `animals.json`, and add the credit to
   the table above and `CREDITS.json`.
3. `flutter test test/animal_sounds_test.dart` checks that every word, file and credit is there.
