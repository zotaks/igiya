# iGiya on basic class tablets (ABC Tech X10 Plus)

The ABC Tech X10 Plus is an entry-level tablet: UNISOC SC9863A (8 × Cortex-A55, 1.6 GHz, 28 nm),
PowerVR GE8320 graphics, Android 12 (specs: gadgeto-info, "ABC TECH X8, X10 and X10+", 2023). iGiya is
made so the tablet only shows the app, records and plays sound: **all the AI (Meta MMS voice, speech
recognition, scoring) runs on the XAMPP computer**, never on the tablet.

## 1. Always install the release build (the biggest difference)

`flutter run` makes a *debug* build: several times slower and bigger in memory. For class, run
`tool\build_tablet_apk.bat` and install `build\app\outputs\flutter-apk\app-arm64-v8a-release.apk` on each
tablet (or `app-armeabi-v7a-release.apk` if Android says "App not installed").

## 2. What the app does to stay smooth

| What | Why |
|---|---|
| **Basic tablet mode, automatic** | The first time the app runs on a tablet it watches 150 frames. If more than a quarter are too slow for 60 frames a second, it turns off animations and background decorations (Settings → Screen; they can be turned back on). Checked once per tablet. |
| Word list read in the background | The 1,000+ words from the server (or the copy in the app) are decoded on a background thread, so the screen doesn't freeze at start. |
| Giya's voices: last 60 kept in memory | About 3 MB at most, instead of growing with every word played. |
| Fit to screen with few layouts | A page is measured 2–4 times when it changes, not on every animation frame. |
| No AI on the tablet | Recording is 16 kHz mono WAV (about 32 KB a second); the XAMPP computer does the scoring. |
| Server keeps the voices | Giya's voice for a word is made once and saved on the XAMPP computer; tablets just download a small WAV. |

## 3. In class

- Close other apps on the tablets; keep at least 1–2 GB of storage free.
- Turn off battery saver while using iGiya (it slows the processor down further).
- Use the school Wi-Fi close to the router: Say It! sends each recording to the XAMPP computer.
- The XAMPP computer does the heavy work: a laptop with 8 GB of memory or more scores a word in about 1–3 seconds.
  With many tablets at once, children may wait a little longer for Giya's answer.
