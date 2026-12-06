# Connecting the app to XAMPP (when it "does not connect to localhost")

## The most common cause: "localhost" means *this device*

| Where the app runs | Address to use | Why |
|---|---|---|
| Chrome on the XAMPP computer (`flutter run -d chrome`) | `http://localhost/igiya/api` | same computer |
| Android **emulator** on the XAMPP computer | `http://10.0.2.2/igiya/api` | 10.0.2.2 is the emulator's name for the computer |
| **Real tablet or phone** | `http://<computer's Wi-Fi address>/igiya/api`, e.g. `http://192.168.1.10/igiya/api` | on a tablet, "localhost" is the tablet itself, so it can never reach XAMPP |

A real tablet built with the normal settings starts with the emulator address, so it **must** be given the
computer's address once. Since this update the app does it by itself: if the Start page can't connect, it looks for
the iGiya server on the Wi-Fi and saves its address. Teachers can also press **Find server** in Teacher Dashboard →
This tablet (or hold the iGiya logo on the Start page for 3 seconds).

## Five-minute checklist (on the XAMPP computer)

1. **XAMPP Control Panel:** Apache and MySQL both green. If Apache won't start, another program uses port 80
   (Skype, IIS, VMware): close it, or change Apache to port 8080 and add `:8080` to the address.
2. **Server files:** run `backend\xampp_tools\update_server.bat`. It copies `backend\igiya` to
   `C:\xampp\htdocs\igiya` (removing old files, keeping your `config.php` and saved voices).
3. **Database (first time only):** http://localhost/phpmyadmin → Import → `backend/database/igiya.sql`. Or copy
   `igiya.sql` into `htdocs\igiya\tools\` and open http://localhost/igiya/tools/install_db.php on the XAMPP computer
   (it never changes a database that already exists).
4. **Check:** open http://localhost/igiya/api/version.php. It must say `"The iGiya server is up to date."`.
   If not, it says what is missing (for example "MySQL is not running", "The igiya database does not exist yet",
   "MySQL refused the user/password: put your password in DB_PASS").
5. **Tablets:** run `backend\xampp_tools\setup_network.bat` once (as administrator). It
   - allows Apache through Windows Firewall for computers on the same local network (school Wi-Fi is often marked
     *Public* in Windows, which blocks everything by default),
   - checks Apache, MySQL and the iGiya folder,
   - prints the address to type on the tablets, e.g. `http://192.168.1.10/igiya/api`.
   `version.php` also lists it under `tablet_addresses`.
6. On the tablet, open Chrome and go to `http://192.168.1.10/igiya/api/version.php` (your address). If Chrome can't
   open it, the app can't either: the problem is the network or the firewall, not the app.

## What the app's messages mean

| Message in the app | What to do |
|---|---|
| "localhost on a tablet means the tablet itself" | Use the computer's Wi-Fi address, or press Find server |
| "Apache is not running on that port" | Start Apache; add `:8080` if Apache uses port 8080 |
| "The XAMPP computer did not answer" | Same Wi-Fi? Firewall (`setup_network.bat`)? Correct address? |
| "The server has no iGiya API at …" | The folder is not in `C:\xampp\htdocs\igiya` (run `update_server.bat`) |
| "MySQL is not running" / "database does not exist" | Start MySQL / import `igiya.sql` |
| "The iGiya server in XAMPP is older than this app" | Run `update_server.bat` with the new zip |
| "XAMPP answers on http://, not https://" | Change the address to start with `http://` |

## Things that can't be fixed from the app

- **School Wi-Fi with "client isolation"** (common on guest networks): tablets can't see other computers at all.
  Use a separate router or the computer's mobile hotspot for class.
- **The computer's address changes** after a restart (DHCP). Find server handles it, or reserve the address in the
  router.
- **Typed `192.168.1.10` only?** That is fine now: the app adds `http://` and `/igiya/api` by itself.
