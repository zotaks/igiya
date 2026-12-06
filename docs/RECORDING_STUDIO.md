# Recording Studio: a native speaker records from far away

The native speaker opens a link on her phone or computer, records each word, phrase and syllable, and every
recording is saved into iGiya at once (the same files the Teacher Dashboard saves, so the app plays them right away,
before any AI voice). She needs no account, no app and no password. The link only allows recording.

| Page | Who | Address |
|---|---|---|
| Teacher page | you | `<your address>/igiya/record/teacher.html` (or Teacher Dashboard → **Recording Studio**) |
| Studio | the speaker | the link you make on the teacher page: `<your address>/igiya/record/?k=…` |

**The microphone only works on `https://` pages** (phones and browsers require it). Both ways below give you a free
`https://` address.

---

## Way 1 (recommended): a free web host for a few weeks: InfinityFree

She can record whenever she likes, even when your computer is off. When she is done, you bring the recordings home
with one ZIP file.

1. **Make an account** at https://www.infinityfree.com (free, no credit card) and create a hosting account with a
   free subdomain, e.g. `igiya-studio.infinityfreeapp.com`.
2. **Database:** in the control panel → *MySQL Databases*, create a database. Note the **host name, database name,
   user and password** it shows. Open *phpMyAdmin* for it → *Import* → choose `backend/database/igiya.sql` → *Go*.
3. **Settings:** on your computer, copy the `backend/igiya` folder, open `igiya/api/config.php` in the copy and set:
   - `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASS` (from step 2; `DB_PORT` stays 3306);
   - **`ADMIN_PASSKEY`: a new secret key** (the default one is printed in this project, so change it before going online).
4. **Upload:** control panel → *Online File Manager* (or FileZilla with the FTP details) → open `htdocs` → upload the
   whole `igiya` folder (so you have `htdocs/igiya/api`, `htdocs/igiya/record` …).
5. **https:** in the client area, turn on the free SSL certificate for your subdomain (*SSL/TLS*), wait until it says
   it is active, and check that `https://<your subdomain>/igiya/api/version.php` opens and says `"ok":true`.
6. **Make her link:** open `https://<your subdomain>/igiya/record/teacher.html`, sign in with your teacher name and the
   new secret key, type her name → **Make the link** → **Share…** (or Copy) and send it to her (Messenger, email…).
7. **Bring the recordings home** (any time, as often as you like):
   - on the online teacher page: **Download all recordings (ZIP)**;
   - on the school computer, with XAMPP running: open `http://localhost/igiya/record/teacher.html`, sign in →
     **Add recordings from a ZIP** → choose the file. Words are matched by their spelling, so it works even if the two
     word lists number their words differently. Then tablets get the recordings from your XAMPP as usual.

Notes about InfinityFree: its security check only lets real browsers in, so the iGiya *app* cannot connect to the
online copy (use it only for recording; the app keeps using your XAMPP). The online copy has no AI service, which
the Studio does not need. Free plans have daily limits; a few hundred recordings a day is well within them.

## Way 2 (same day, no upload): open your own XAMPP to the internet with a free Cloudflare Tunnel

Recordings go straight into your own computer's iGiya. Your computer must stay on, with XAMPP and the tunnel
running, while she records.

1. **Protect phpMyAdmin first** (the tunnel connects from your own computer, so XAMPP's "local only" rule would let
   internet visitors into phpMyAdmin). Open `C:\xampp\apache\conf\extra\httpd-xampp.conf`, find the
   `<Directory "C:/xampp/phpMyAdmin">` block, and replace its `Require …` line (`Require local`, or
   `Require all granted` in older XAMPP) with:
   ```
       <RequireAll>
           Require local
           Require expr "-z req('CF-Connecting-IP')"
       </RequireAll>
   ```
   Save, then **Stop** and **Start** Apache in the XAMPP Control Panel. (iGiya itself already refuses tunnel requests
   for its teacher-only pages and tools.)
2. **Install cloudflared** (once): open PowerShell and run `winget install --id Cloudflare.cloudflared`
   (or download `cloudflared-windows-amd64.exe` from https://github.com/cloudflare/cloudflared/releases).
3. **Start the tunnel:** with Apache and MySQL started, run in PowerShell:
   ```
   cloudflared tunnel --url http://localhost:80
   ```
   It prints an address like `https://quiet-river-1234.trycloudflare.com`. Keep this window open.
4. Open `https://quiet-river-1234.trycloudflare.com/igiya/record/teacher.html`, sign in, **Make the link**, send it.
5. Check: `https://…trycloudflare.com/phpmyadmin` must say **Forbidden**.
6. When she is done, close the PowerShell window (Ctrl+C): the address stops working.

The address changes every time you start the tunnel. Her link's key (`?k=…`) stays valid, so next time just send
her the new address with the same `?k=…` part. Quick Tunnels are free and need no account, but Cloudflare offers no
uptime guarantee for them: fine for recording sessions, not for running the school app.

---

## For the speaker (you can paste this to her)

> Salamat for helping iGiya! Open the link in **Chrome** or **Safari**, tap **Allow the microphone and start**.
> For each word: tap the red **Record**, say the word once, clearly, like talking to a child, tap **Stop**, listen,
> then **Save** (or **Again**). The word list starts with everyday phrases, then the lesson words. The **Syllables**
> tab has short sounds like "ma", "so": say just the sound, the way it sounds in the example words. You can stop any
> time and continue later with the same link. Use a quiet room.

## Good to know

- **What she records first:** Everyday Phrases, then the lessons in Word Map order. A word spelled the same in two
  lessons ("lima" hand / five) is recorded once and used for both. Syllables are listed most-used first (they let
  iGiya build any word from her voice: Teacher Dashboard → Syllable voice).
- **Check the recordings:** Teacher Dashboard → Voice check (words) and Syllable voice (syllables) play them; you can
  re-record or delete any of them there. Every save is in the activity log as "Studio: <her name>".
- **Turning a link off:** teacher page → Links → **Turn off this link**. Links also expire (3 to 30 days).
- **Safety limits:** the link only records (no learner data, no settings); at most 30 saves a minute; WAV files only,
  4 MB at most each. Recordings: 22,050 Hz mono WAV, silence trimmed, level evened out.
- **Privacy:** her voice is personal data. Ask her consent for using the recordings in iGiya (and in your study), as
  you do for other recordings under the Data Privacy Act of 2012 (RA 10173).
