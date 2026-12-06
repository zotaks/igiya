# Meta MMS Pangasinan voice (built into the app)

Run `backend/ai_service/pregenerate_audio.py` once (with XAMPP and the AI service running).
It saves one WAV per word here (e.g. `bato.wav`, `bato_slow.wav`), so the next app build
speaks Pangasinan even without the server. The app finds them by the word's spelling.
