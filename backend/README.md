# iGiya backend (XAMPP: PHP + MySQL)

The Flutter app saves students, answers and progress here.

| Path | What it is |
|---|---|
| `database/igiya.sql` | Creates the `igiya` database: tables, a progress view and the 35-word starter list |
| `igiya/api/` | PHP API the app calls |
| `database/upgrade_admin_dashboard.sql` | Updates a database you already imported (keeps all records) |
| `igiya/tools/api-test.html` | Developer page for trying the API by hand |
| `igiya/js/igiya-api.js` | JavaScript client used by the two pages above |
| `xampp_tools/update_server.bat` | Installs/updates `C:\xampp\htdocs\igiya` (removes old files, keeps `config.php` and saved voices) |
| `xampp_tools/setup_network.bat` | Opens Windows Firewall for tablets on the same network, checks Apache/MySQL, shows the address to type |

## Install

1. Start **Apache** and **MySQL** in the XAMPP Control Panel.
2. Open http://localhost/phpmyadmin, click **Import**, choose `database/igiya.sql`, then click **Import** (or **Go**).
   Importing again resets every record.
3. Copy the `igiya` folder into `C:\xampp\htdocs\`, so you have `C:\xampp\htdocs\igiya\api\login.php`.
4. **Set the teacher name and secret key** in `igiya/api/config.php` (`ADMIN_NAME`, `ADMIN_PASSKEY`). See below.
5. Check it: open http://localhost/igiya/api/topics.php (you should see the topics). From the project root you can also run
   `dart run tool/check_backend.dart`.

If MySQL's root user has a password, set `DB_PASS` in `igiya/api/config.php`.

**Updating from an earlier version?** Replace `C:\xampp\htdocs\igiya` with the new `igiya` folder. Your students
and answers are kept: the API adds the new columns and tables by itself the first time they're needed. You can also
run `database/upgrade_admin_dashboard.sql` in phpMyAdmin (SQL tab) to do it right away. Only import `igiya.sql`
again if you want to erase every record.

## Updating the server (do this every time you get a new zip)

1. Stop Apache in XAMPP (MySQL can keep running).
2. Keep a copy of your `C:\xampp\htdocs\igiya\api\config.php` if you changed it (teacher name, secret key).
3. Delete the old `C:\xampp\htdocs\igiya` folder, then copy the new `backend\igiya` folder there.
   (Copying over the old folder can leave old files; Windows may also skip files that are open.)
4. Put your teacher name and secret key back in the new `config.php` (don't copy the old file over it).
5. Start Apache and open **http://localhost/igiya/api/version.php** in a browser. It must say
   `"server_version":20261028` (or newer) and **"The iGiya server is up to date."**

If the app says **"The iGiya server in XAMPP is older than this app"**, or the dashboard shows
**"Use POST for this action."** or **"Unknown action."**, the server copy in htdocs is old: repeat the steps above.

## Giya AI (Meta MMS)

`backend/ai_service` is a small Python service with Meta MMS for Pangasinan: the voice for Listen and the speech
recognition for the Say It! pronunciation score. Set it up once with `setup_ai_service.bat`, then run
`start_ai_service.bat` on class days. Full guide: `../docs/AI_MMS_SETUP.md`. The app works without it (it falls back
to the device voice and recognition).

Settings in `igiya/api/config.php`: `AI_SERVICE_URL`, `AI_PASS_SCORE` (70), `AI_TIMEOUT`, `AI_PHRASES`.
Make sure `C:\xampp\htdocs\igiya\audio\mms\` can be written (the voices are saved there).

## Teacher Dashboard (inside the app)

There is no separate page or link. Everything happens on the app's Start page:

1. The teacher types their **teacher name** where students type their names.
2. The app asks for the **secret key**. The right key opens the Teacher Dashboard instead of the student home.

- The main teacher is set in `igiya/api/config.php`:
  ```php
  const ADMIN_NAME    = 'IGIYA ISUDD TEACHERS';  // letters and spaces, 2–40, capitals don't matter
  const ADMIN_PASSKEY = 'Giya@2026';             // CHANGE THIS: 6+ characters, any letters/numbers/symbols
  ```
  More teachers (each with their own name and key) are added in the dashboard → **Teachers**. Their keys are saved
  only as hashes, and each teacher can change their own key there.
- A student can never use a teacher name. If the teacher name logs you in as a student, the server in
  `C:\xampp\htdocs\igiya` is an older copy: copy the new `igiya` folder over it.
- Teacher powers: see who is online, every student's progress, reset progress, delete, rename, unlink tablet; manage
  words and teachers; server settings for the tablet (**This tablet**); **Security** activity log.
- **Levels & quests** (dashboard menu): turn **locked levels** on/off and set the quiz **pass rate** (50–100%) for the
  whole class. Until a teacher saves, `config.php` decides:
  ```php
  const DEFAULT_LOCK_LEVELS = true;  // Medium after Easy is passed, Hard after Medium; topics in order
  const DEFAULT_PASS_RATE   = 70;    // % of a quiz that must be right
  ```
  Daily and weekly quests need no setup; finished quests are saved in `quest_completions`.
- 5 wrong secret keys lock that tablet out for 15 minutes (`MAX_ADMIN_TRIES`, `LOCK_MINUTES`).
- The dashboard closes after 30 minutes without use (`ADMIN_IDLE_MINUTES`), after 12 hours at most, when
  **Close dashboard** is pressed, or after 10 minutes without a tap in the app.
- **Server address on a tablet:** Dashboard → **This tablet**. If the tablet can't reach the server (so the key can't
  be checked), hold the **iGiya logo** on the Start page for 3 seconds.

## Connecting the app

| Where the app runs | Server address to use |
|---|---|
| Chrome on the XAMPP computer (`flutter run -d chrome`) | `http://localhost/igiya/api` (default) |
| Android emulator | `http://10.0.2.2/igiya/api` (default) |
| Real tablet on the same Wi-Fi | `http://<computer IP>/igiya/api`, e.g. `http://192.168.1.10/igiya/api` |

To set the address on a tablet, tap the **gear button** on the app's Start page. Find the computer's IP with
`ipconfig` (look for the IPv4 address). If the tablet can't connect, allow **Apache HTTP Server** through
Windows Firewall.

## Optional: word recordings on the server

Create `igiya/audio/`, put recordings there (e.g. `aso.mp3`), and set the file name in the `words.audio_file`
column. The app plays them for the **Listen** buttons.

See `../docs/API.md` for every endpoint and `../docs/DATABASE.md` for the tables.
