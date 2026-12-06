# iGiya: An AI-Assisted Pangasinan Language Learning Application with Word and Voice Recognition

iGiya helps young learners in Pangasinan learn to read and say basic Pangasinan words, guided by Giya the owl.

It's a **Flutter** application for Android tablets and the web, with a **PHP + MySQL (XAMPP)** backend for learner records and progress synchronization. It also uses **SQLite** for local vocabulary and learning resources, allowing learners to use supported activities offline.

## Features

- **Welcome page (no login):** Learners type a nickname (letters and spaces only) and answer **"How much Pangasinan do you know?"** (new, some words, or fluent). The app creates a learner profile for the device and adjusts the Word Map to the learner's answer. Shared tablets show **"Who is learning today?"** with the available learner nicknames. Teachers can access the Teacher Dashboard by holding the iGiya logo for 3 seconds.
- **Word Map (main game):** A game-style path of levels, with one level per lesson, hearts, combos, XP, and up to 3 stars per level.
- **Giya the owl guide and buddy:** Giya provides short tips and reacts to learner answers. Learners can tap her to access **Ask Giya** and navigate to app activities.
- **Loading animation:** Giya drives the iGiya e-jeep or dances sideways (`lib/widgets/owl_loader.dart`).
- **Streaks, XP, coins, hearts, weekly leaderboard, and avatar shop:** These features encourage learners to continue practicing.
- **Responsive layout:** The app supports portrait and landscape orientations, tablets, and computer screens. Phones are also supported.
- **My Avatar:** Each learner can customize an avatar using available skin, hair, eyes, clothing, accessories, backgrounds, and frames. Some choices are unlocked through badges.
- **Home:** Displays the learner's avatar, streak, XP, coins, hearts, Word Map, word of the day, Learn Words, Activities, Quizzes, Quests, Leaderboard, and Phrases.
- **Learn Words:** The offline vocabulary dataset contains **1,099 words across 121 topics**, grouped by category. Each word includes available pictures or illustrations, syllables, stress information, meaning, and pronunciation options.
- **Pronunciation under every answer:** Pangasinan word choices display a syllable and stress guide under the word.
- **Activities:**
  - **Listen & Find:** Listen to a word and select its corresponding picture.
  - **Say It!:** Speak a Pangasinan word and receive pronunciation feedback through speech recognition.
  - **Build the Word:** Arrange syllables in the correct order.
- **Quizzes at three levels:**
  - **Easy:** Picture to word (5 questions, 2 choices).
  - **Medium:** Listen to word (8 questions, 3 choices).
  - **Hard:** Read the word and select its meaning (10 questions, 4 choices).
  - Each quiz is timed: Easy 1:30, Medium 2:00, and Hard 2:30. Unanswered questions when time runs out are counted as missed.
  - Each level displays the learner's best score or **New!** if it has not been attempted.
  - The results screen displays the stars earned, remaining time, and answers.
- **My Progress:** Displays words learned, stars, days played, words per topic, activity totals, and best quiz scores per level.
- **Settings:**
  - **Sounds:** Voice sound, click sound, game sound, and slow voice controls.
  - **Screen:** Text size, animations, decorations, and reset-to-normal options.
  - Students can access sound and screen settings. Server configuration and teacher tools are available through the Teacher Dashboard.
  - Settings are saved on the tablet.
- **One name = one tablet:** A learner's name is linked to the tablet where the learner first logs in. The same name cannot be used on another tablet unless the teacher unlinks it. Learner answers and progress are protected by the session token.
- **Teacher Dashboard (inside the app):** Teachers can access the dashboard using their teacher name and secret key. The dashboard allows teachers to:
  - Monitor learners currently using the app and view learner progress.
  - Reset learner progress, delete learner accounts, rename learners, or unlink a tablet.
  - Add, edit, and delete vocabulary words.
  - Manage levels and quests, including quiz pass-rate settings.
  - Add teachers and update their own secret keys.
  - Configure the server connection for the tablet.
  - View security activity logs and download learner reports.
- **Giya AI (Meta MMS):** The application uses a Python **FastAPI** AI service with the pre-trained Meta MMS speech recognition model. The service runs separately from the Flutter application and communicates with it through the backend API.
  - **Native-speaker recordings:** The app prioritizes available Pangasinan recordings bundled in `assets/audio/`. If a bundled recording is unavailable, it can try loading the corresponding recording from the XAMPP server.
  - **Meta MMS Pangasinan voice:** When a native-speaker recording is unavailable, the app can use available pre-generated Meta MMS audio bundled with the application or request audio from the AI service.
  - **Say It! speech recognition:** The app sends the learner's recorded response and target word ID through the backend API to the FastAPI service. The pre-trained Meta MMS model processes the speech and returns a recognition result. The app displays only **Correct** or **Try Again**.
  - **Syllable pronunciation:** The app uses available syllable-by-syllable pronunciation audio. If it is unavailable, it falls back to whole-word pronunciation.
  - **Device speech recognition fallback:** When the AI service is unavailable, the app can use the device's speech recognition as an alternative. Device speech recognition may require an internet connection and may use Filipino (`fil-PH`) because a Pangasinan speech model is not installed on the tablet.
  - See `docs/AI_MMS_SETUP.md` for AI service setup instructions.
- **Smart Review:** Selects words for additional practice based on learner answers, mistakes, and time since practice. Missed words can appear again for review.
- **Daily and weekly quests:** Learners receive daily and weekly activities, such as learning new words, answering correctly in a row, and practicing on different days. Completing quests earns rewards and badges.
- **Locked levels:** Level progression can be managed by the teacher. By default, the Medium quiz opens after Easy is passed, and Hard opens after Medium is passed. The default quiz pass rate is 70%. Learn Words topics can also unlock as learners complete the preceding topics. Previously opened levels remain available, including when offline.
- **Badges:** Learners can earn rewards through learning activities, quizzes, streaks, and quests. Examples include First Word, Word Collector, Explorer, Good Speaker, Level Master, Quest Starter, Quest Hero, Weekly Champion, and Quest Legend.
- **Voice check (calibration):** The Teacher Dashboard provides tools for checking microphone conditions, reviewing pronunciation audio, conducting listening tests, and evaluating speech-recognition performance. See `docs/CALIBRATION.md`.
- **Word manager:** Teachers can search, filter, add, edit, delete, and import vocabulary words. Word lists can also be downloaded as CSV files for language review.
- **Teacher reports:** Teachers can download class and individual learner reports in CSV format.
- **Security:**
  - Server configuration is managed through the Teacher Dashboard or the teacher-only server setup option.
  - Teacher access requires a secret key.
  - Repeated incorrect teacher keys trigger a temporary lockout.
  - The dashboard uses inactivity timeouts and provides an option to close other dashboard sessions.
  - Important administrative actions are recorded in a security activity log.
  - Learner records are protected through individual session tokens.
  - Server-side security measures help protect configuration files, prevent directory listing, and restrict unauthorized requests.
- **Offline support and synchronization:** Vocabulary and supported learning resources are stored locally on the device. Learner answers are placed in a local outbox and synchronized with the server when a connection becomes available. Answers are sent in order, and repeated submissions are handled to avoid duplicate records. Some features, including AI speech recognition and progress synchronization, require access to the server.

## Roles

- **Student:** Uses the application to learn Pangasinan words, complete activities and quizzes, practice pronunciation, and monitor personal progress.
- **Teacher:** Guides learners, manages vocabulary and learning settings, monitors learner progress, and accesses the Teacher Dashboard using a teacher name and secret key.

Teachers do not need a student account. When speech recognition is unavailable on a device, the teacher can assist with the pronunciation activity using the available manual feedback options.

## System Architecture

iGiya uses the following technologies:

| Component                  | Technology                                   | Purpose                                                           |
| -------------------------- | -------------------------------------------- | ----------------------------------------------------------------- |
| Mobile and web application | Flutter and Dart                             | User interface, learning activities, and application functions    |
| Local data storage         | SQLite                                       | Offline vocabulary and learning resources                         |
| Backend                    | Apache, PHP, and MySQL (XAMPP)               | Learner records, progress, teacher functions, and synchronization |
| AI service                 | Python and FastAPI                           | Receives speech requests and provides speech-recognition results  |
| Speech recognition         | Pre-trained Meta MMS                         | Processes recorded Pangasinan speech                              |
| Audio resources            | Native-speaker recordings and Meta MMS audio | Word and pronunciation examples                                   |

The Teacher Dashboard is part of the Flutter application. It is not a separate web dashboard.

The AI service communicates with the application through the backend API. The application sends the recorded response and target word ID for speech recognition. The AI service returns the recognition result, which the application uses to display **Correct** or **Try Again**.

## Design

The application design follows the Figma file **UI iGiya**. It uses a child-friendly interface with a cream background, Fredoka titles, Nunito text, Giya the owl, and rounded cards and buttons.

The layout adjusts to different screen sizes and orientations to support Android tablets, phones, and computers.

## Project Structure

```text
igiya_alpha/
├─ android/             Android application
├─ web/                 Web application shell
├─ lib/
│  ├─ main.dart         Application entry point
│  ├─ config.dart       Default server configuration
│  ├─ models/           Student, Topic, Word, and progress models
│  ├─ services/         API, session, vocabulary, audio, and speech services
│  ├─ screens/          Login, Home, lessons, activities, quizzes, and settings
│  │  └─ admin/         Teacher Dashboard screens
│  ├─ widgets/          Giya owl, cards, buttons, pictures, and other widgets
│  └─ theme/            Colors and text styles
├─ assets/
│  ├─ data/             Offline vocabulary data
│  ├─ fonts/            Application fonts
│  ├─ audio/            Native-speaker recordings and pronunciation audio
│  └─ images/           Vocabulary pictures and illustrations
├─ backend/
│  ├─ database/         MySQL database scripts
│  ├─ igiya/api/        PHP backend API
│  └─ ai_service/      Python FastAPI AI service
├─ docs/                Setup guides, API documentation, and project references
├─ test/                Unit and widget tests
└─ tool/                Development and checking tools
```

## Getting Started

### 1. Backend Setup

Follow the instructions in `backend/README.md`.

1. Install and open XAMPP.
2. Start **Apache** and **MySQL**.
3. Open phpMyAdmin and import `backend/database/igiya.sql`.
4. Run `backend\xampp_tools\update_server.bat` to copy the PHP backend files to `C:\xampp\htdocs\igiya`.
5. Configure the teacher name and secret key in `C:\xampp\htdocs\igiya\api\config.php`.
6. Use the example configuration file `backend/igiya/api/config.example.php` as a reference when preparing a new configuration.

Do not upload private configuration files, passwords, or secret keys to a public repository.

### 2. AI Service Setup

Follow `docs/AI_MMS_SETUP.md` for the required Python environment, dependencies, and Meta MMS model setup.

The AI service is hosted separately from the Flutter application. Start the FastAPI service when using AI-powered speech recognition and other AI service functions.

The Python virtual environment and downloaded model files are not required in the source-code repository. Install dependencies and obtain the required model files using the setup instructions.

### 3. App Setup

The Flutter SDK is required.

Run the following commands from the project directory:

```bash
flutter pub get
flutter test
dart run tool/check_backend.dart
```

To run the web application:

```bash
flutter run -d chrome
```

The web application uses the configured backend API address.

To run the Android application:

```bash
flutter run
```

Connect an Android device or start an emulator before running the command.

### 4. Connecting an Android Tablet

When a real tablet cannot connect to the configured server, the app can search for the XAMPP computer on the same Wi-Fi network.

You can also:

1. Hold the iGiya logo on the Start page for 3 seconds.
2. Open the Teacher Dashboard and go to **This tablet**.
3. Select **Find server**, or manually enter the XAMPP computer's IP address.

For example:

```text
192.168.1.10
```

The app uses the server API path:

```text
http://192.168.1.10/igiya/api
```

On the XAMPP computer, run `backend\xampp_tools\setup_network.bat` to configure the network and firewall settings.

For connection troubleshooting, see `docs/CONNECTING.md`.

You can also set the API address when building the application:

```bash
flutter run --dart-define=IGIYA_API=http://192.168.1.10/igiya/api
```

### 5. Build an Android APK

Run:

```bash
flutter build apk --release
```

The generated APK is saved in:

```text
build/app/outputs/flutter-apk/
```

## Say It! Speech Recognition

Say It! allows learners to practice pronouncing Pangasinan words.

- When the Giya AI service is available, the application sends the recorded response and target word ID to the FastAPI service for Meta MMS speech recognition.
- The application displays only **Correct** or **Try Again** as pronunciation feedback.
- When the AI service is unavailable, the app can use the device's speech recognition as an alternative.
- Device speech recognition may require an internet connection. The tablet may use Filipino (`fil-PH`) because a Pangasinan speech-recognition model is not installed on the device.
- For the tablet recognizer, an answer is accepted when one of its guesses is at least **70% similar** to the target word. The matching process considers spelling and sound variations, including common Pangasinan letter variations such as o/u and c/k.
- A longer word that merely contains the target word does not automatically count as a correct match.
- Android requests microphone permission the first time the feature is used.

The 70% matching threshold describes the tablet speech-recognition matching process. It should not be interpreted as the overall accuracy of the Meta MMS model.

See `lib/services/pronunciation_matcher.dart` for the tablet recognition matching logic.

## Audio and Pictures

### Audio

- The application prioritizes available native-speaker recordings bundled in `assets/audio/`.
- If a bundled native-speaker recording is unavailable, the app can try loading the corresponding recording from the XAMPP server.
- The app can use available pre-generated Meta MMS Pangasinan audio bundled with the application or request audio from the AI service when a native-speaker recording is unavailable.
- Syllable pronunciation uses available syllable-by-syllable audio. If unavailable, the application falls back to whole-word pronunciation.
- The application also supports device text-to-speech for selected voice features.
- Animal sound recordings are stored separately under `assets/audio/animals/`.

### Pictures

- Vocabulary pictures and illustrations are stored under `assets/images/`.
- The application can also load supported pictures from the XAMPP server.
- Supported visual representations include image files, color illustrations, number illustrations, and emoji-based artwork.
- If an image is missing or cannot be loaded, the application displays a fallback illustration.

## If the Android Build Complains About Gradle Versions

If the Android project has incompatible Gradle or Android Gradle Plugin versions, you may need to recreate the Android platform folder.

1. Rename `android/` to `android_old/`.
2. Run:

```bash
flutter create --platforms=android --org com.igiya .
```

3. Copy the required permissions and `<queries>` entries from the old `AndroidManifest.xml` into the new manifest.

Check that the new manifest retains the required internet and microphone permissions, cleartext traffic configuration if needed, and the speech-recognition and text-to-speech service queries.

Do not delete the old Android folder until you have confirmed that the new project builds and contains the required settings.

## Word List

The offline vocabulary dataset contains **1,099 words across 121 topics**.

The vocabulary includes the 35 study words checked against published sources, along with additional dictionary words based on sources such as Benton through ACD and ABVD.

For more information, see:

- `docs/WORD_LIST.md` — vocabulary sources and references.
- `docs/WORD_REVIEW_FLAGS.csv` — vocabulary entries flagged for review.
- `tool/build_common_words.py` — tool for expanding the vocabulary using the Leipzig Pangasinan corpus.

The planned expansion toward 5,000 common words is a development goal and does not represent the current number of words in the offline dataset.

A native-speaker teacher should review the vocabulary before classroom use.

## Documentation

Additional project documentation is available in the `docs/` folder:

| File                   | Description                       |
| ---------------------- | --------------------------------- |
| `docs/API.md`          | Backend API information           |
| `docs/AI_MMS_SETUP.md` | AI service and Meta MMS setup     |
| `docs/CALIBRATION.md`  | Voice check and calibration guide |
| `docs/CONNECTING.md`   | Server connection troubleshooting |
| `docs/WORD_LIST.md`    | Vocabulary sources and references |

For backend installation and configuration, see `backend/README.md`.

---

**iGiya** — Helping young learners explore and practice the Pangasinan language through interactive learning and speech recognition.
