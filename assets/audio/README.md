# Word recordings

Put native-speaker recordings of each word here (for example `aso.mp3`), then set the file name in the
`audio_file` column of the `words` table (phpMyAdmin). The app plays the recording instead of the
text-to-speech voice. Recordings placed in `backend/igiya/audio/` on the XAMPP server also work.

# Background music and button sounds

- `music_home.wav` ("Giya's Garden", Welcome, Home and menus) and `music_play.wav` ("Word Map Hop", Word Map):
  original music made in code by `tool/make_music.py` (marimba, soft ukulele-like strums, bass, light shaker,
  glockenspiel), so there is no copyright to worry about. To change them, edit the notes in that script and run
  `python tool/make_music.py`. They are WAV (not MP3) so they loop without a gap, and mixed quietly (about -24 dB).
- `ui_click.wav`: a soft bubble "pop" for every button (also made by `tool/make_music.py`).
- `ui_right.wav`, `ui_wrong.wav`: right / try-again chimes.

Volumes are in Settings → Sounds (Voice, Click, Game, Music). The music starts at 35 % and plays at half of that
setting at most; it goes quieter while Giya speaks, stops in Say It! (the microphone listens there), on the
Teacher Dashboard, and while the app is in the background.
