<?php
// Import many Pangasinan words at once from a CSV file (opens only on the XAMPP computer).
//   http://localhost/igiya/tools/import_words.php
//
// CSV columns (first row = these names; only the first two are needed):
//   pangasinan, english, category, syllables, stress, say_as, picture
//     category  e.g. Animals, Food, Action Words (new lessons of 10 words are added at the end)
//     syllables e.g. a-so (left empty: made automatically)
//     stress    the stressed syllable, 1 = first (a-SO → 2)
//     say_as    how Giya's AI voice should read the word, only if the spelling misleads it
//     picture   an emoji, e.g. 🐶
// Words that are already in iGiya (same Pangasinan word and English meaning) are skipped.
// Tip: Teacher Dashboard → Words → Download the word list gives a CSV in this format.
require_once __DIR__ . '/../api/words_lib.php';
header_remove('Content-Type');
header('Content-Type: text/html; charset=utf-8');
header("Content-Security-Policy: default-src 'self'; style-src 'unsafe-inline'");

$h = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8');
$result = null;
$error = null;

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    $pdo = db();
    ensure_admin_schema($pdo);
    $teacher = find_teacher($pdo, (string)($_POST['teacher'] ?? ''));
    if (admin_locked($pdo)) {
        $error = 'Too many wrong secret keys. Wait ' . LOCK_MINUTES . ' minutes.';
    } elseif (!$teacher || !check_passkey($teacher, (string)($_POST['passkey'] ?? ''))) {
        record_attempt($pdo, 'admin_fail');
        $error = 'Wrong teacher name or secret key.';
    } elseif (empty($_FILES['csv']['tmp_name']) || !is_uploaded_file($_FILES['csv']['tmp_name'])) {
        $error = 'Choose a CSV file first.';
    } elseif ($_FILES['csv']['size'] > 5 * 1024 * 1024) {
        $error = 'The file is too big (5 MB at most).';
    } else {
        $text = (string)file_get_contents($_FILES['csv']['tmp_name']);
        $text = preg_replace('/^\xEF\xBB\xBF/', '', $text);   // Excel's BOM
        $lines = preg_split('/\r\n|\n|\r/', trim($text));
        $sep = substr_count($lines[0] ?? '', ';') > substr_count($lines[0] ?? '', ',') ? ';' : ',';
        $head = array_map(fn($c) => strtolower(trim($c)), str_getcsv(array_shift($lines) ?? '', $sep));
        if (!in_array('pangasinan', $head, true) || !in_array('english', $head, true)) {
            $error = 'The first row must name the columns, with at least "pangasinan" and "english".';
        } else {
            $rows = [];
            foreach ($lines as $line) {
                if (trim($line) === '') continue;
                $cells = str_getcsv($line, $sep);
                $row = [];
                foreach ($head as $i => $name) $row[$name] = trim((string)($cells[$i] ?? ''));
                $rows[] = $row;
            }
            if (count($rows) > 10000) {
                $error = 'Import at most 10,000 words at a time.';
            } else {
                $label = $teacher['label'];
                $result = import_words($pdo, $rows, 'Imported by ' . $label . ' (' . basename((string)$_FILES['csv']['name']) . ')');
                admin_log($pdo, $label, 'import_words', "{$result['added']} added, {$result['skipped']} already there");
            }
        }
    }
}
?><!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>iGiya – Import words</title>
<style>
  body { font-family: system-ui, sans-serif; background: #FFF6E5; color: #2D2A4A; margin: 0; padding: 24px; }
  main { max-width: 760px; margin: auto; background: #fff; border-radius: 24px; padding: 28px; box-shadow: 0 6px 0 #EADFC8; }
  h1 { margin-top: 0; } label { display: block; font-weight: 700; margin: 14px 0 6px; }
  input[type=text], input[type=password] { width: 100%; padding: 10px; border: 2px solid #EADFC8; border-radius: 12px; font-size: 16px; box-sizing: border-box; }
  button { margin-top: 18px; background: #FFC93C; border: 0; border-radius: 16px; padding: 12px 22px; font-size: 18px; font-weight: 800; box-shadow: 0 5px 0 #E0A800; cursor: pointer; }
  code { background: #F3ECDD; padding: 2px 6px; border-radius: 6px; } .ok { background: #DFF5E5; color: #1F6B35; } .bad { background: #FDE7E9; color: #A3192B; }
  .box { padding: 14px; border-radius: 14px; margin: 16px 0; } table { border-collapse: collapse; } td, th { border: 1px solid #EADFC8; padding: 4px 8px; }
</style></head><body><main>
<h1>📥 Import Pangasinan words</h1>
<p>Upload a CSV file (Excel: <i>Save as → CSV UTF-8</i>). The first row names the columns:</p>
<table><tr><th>pangasinan</th><th>english</th><th>category</th><th>syllables</th><th>stress</th><th>say_as</th><th>picture</th></tr>
<tr><td>aso</td><td>dog</td><td>Animals</td><td>a-so</td><td>2</td><td></td><td>🐶</td></tr></table>
<p>Only <code>pangasinan</code> and <code>english</code> are needed. Empty syllables are made automatically.
New words go into new lessons of <?= LESSON_SIZE ?> words at the end of their category. Words already in iGiya are skipped.
Have a Pangasinan speaker check the words first.</p>
<?php if ($error): ?><div class="box bad"><?= $h($error) ?></div><?php endif; ?>
<?php if ($result): ?><div class="box ok"><b><?= (int)$result['added'] ?></b> words added in <b><?= (int)$result['lessons'] ?></b> new lessons;
  <?= (int)$result['skipped'] ?> were already there.</div>
  <?php if ($result['errors']): ?><div class="box bad"><?= implode('<br>', array_map($h, array_slice($result['errors'], 0, 50))) ?></div><?php endif; ?>
<?php endif; ?>
<form method="post" enctype="multipart/form-data">
  <label>Teacher name</label><input type="text" name="teacher" autocomplete="off" required>
  <label>Secret key</label><input type="password" name="passkey" required>
  <label>CSV file</label><input type="file" name="csv" accept=".csv,text/csv" required>
  <button type="submit">Import words</button>
</form>
<p style="margin-top:24px">After importing, tablets get the new words when they reload the word list
(Teacher Dashboard → This tablet → Reload words, or restart the app).</p>
</main></body></html>
