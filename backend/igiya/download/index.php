<?php
$apkReady = is_file(__DIR__ . '/iGiya.apk') && filesize(__DIR__ . '/iGiya.apk') > 0;
header('Cache-Control: no-cache');
?>
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="description" content="Download iGiya, the Android app for learning Pangasinan.">
  <title>Download iGiya for Android</title>
  <link rel="icon" href="igiya-icon.png">
  <style>
    :root { color-scheme: light; font-family: "Segoe UI", system-ui, sans-serif; color: #183b32; background: #fff9e9; }
    * { box-sizing: border-box; }
    body { margin: 0; }
    main { max-width: 70rem; margin: auto; padding: clamp(1.25rem, 5vw, 3.5rem); }
    .brand { display: inline-flex; align-items: center; gap: .65rem; font-weight: 800; }
    img { display: block; max-width: 100%; border-radius: 24%; }
    .hero { display: grid; grid-template-columns: 1.3fr 1fr; align-items: center; gap: clamp(1.5rem, 6vw, 5rem); padding-block: clamp(2.5rem, 7vw, 6rem); }
    .art { display: grid; place-items: center; min-height: 19rem; border-radius: 2rem; background: radial-gradient(circle, #ffe38e 0 39%, #e7f1df 40% 62%, #f0f6e9 63%); }
    .art img { width: min(52%, 13rem); height: auto; box-shadow: 0 1rem 2rem #1b4c3329; }
    h1 { font-size: clamp(2.75rem, 7vw, 5.5rem); line-height: .98; letter-spacing: -.065em; margin: 0 0 1rem; }
    h2 { font-size: 1.2rem; margin: 0 0 .5rem; }
    p, li { line-height: 1.55; }
    .intro { max-width: 34rem; font-size: 1.15rem; }
    .download { display: inline-block; margin-top: .6rem; padding: .9rem 1.3rem; border-radius: .8rem; background: #17634f; color: white; font-weight: 750; text-decoration: none; }
    .download:hover { background: #104a3a; }
    .download:focus-visible { outline: 3px solid #955200; outline-offset: 4px; }
    .details { display: grid; grid-template-columns: 1fr 1fr; gap: 1rem; }
    .details section { background: #fff; border: 1px solid #e5e1ce; border-radius: 1.25rem; padding: 1.4rem; }
    ol { padding-inline-start: 1.3rem; margin-bottom: 0; }
    @media (max-width: 43rem) { .hero, .details { grid-template-columns: 1fr; } .art { min-height: 13rem; } }
  </style>
</head>
<body>
  <main>
    <div class="brand"><img src="igiya-icon.png" width="40" height="40" alt=""> iGiya</div>
    <div class="hero">
      <div>
        <h1>Learn Pangasinan with iGiya</h1>
        <p class="intro">Explore Pangasinan words with pictures, native-speaker audio, and games for Grades 1–6.</p>
        <?php if ($apkReady): ?>
          <a class="download" href="iGiya.apk" download="iGiya.apk">Download for Android (.apk)</a>
        <?php else: ?>
          <p><strong>The Android download is currently unavailable.</strong></p>
        <?php endif; ?>
      </div>
      <div class="art"><img src="igiya-icon.png" width="192" height="192" alt="Giya the owl"></div>
    </div>
    <div class="details">
      <section>
        <h2>Inside iGiya</h2>
        <p>Listen &amp; Find, Build the Word, and Say It! let learners practice at their own pace. Learners can also take quizzes, complete daily quests, and view their progress.</p>
      </section>
      <section>
        <h2>Install on Android</h2>
        <ol>
          <li>Download and open the APK on your Android device.</li>
          <li>If prompted, allow installs from the browser or file manager you used.</li>
          <li>Tap <strong>Install</strong>, then open iGiya.</li>
        </ol>
      </section>
    </div>
  </main>
</body>
</html>
