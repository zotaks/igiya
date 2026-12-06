<?php
// Rendered only after export.php redeems a teacher's one-time ticket.
if (!isset($report, $t)) {
    http_response_code(404);
    exit;
}
$escape = static fn($value): string => htmlspecialchars((string)$value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
$title = ucfirst($report['period']) . ' Learner Progress Report';
$start = $report['start'];
$end = $report['end'];
$filename = 'iGiya_' . $report['period'] . '_progress_' . $start . '.html';
header('Content-Type: text/html; charset=utf-8');
header('Content-Disposition: attachment; filename="' . $filename . '"');
header('Cache-Control: no-store');
header("Content-Security-Policy: default-src 'none'; img-src data:; style-src 'unsafe-inline'; frame-ancestors 'none'");
$logoFile = dirname(__DIR__) . '/images/isudd-report-logo.png';
$logo = is_readable($logoFile) ? file_get_contents($logoFile) : false;
?>
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?= $escape($title) ?></title>
<style>
  @page { size: A4 landscape; margin: 13mm; }
  * { box-sizing: border-box; }
  body { margin: 0 auto; max-width: 1080px; padding: 26px; color: #162344; font: 14px Arial, sans-serif; }
  header { display: flex; gap: 20px; align-items: center; border-bottom: 2px solid #153478; padding: 0 0 14px; }
  img { width: 80px; height: 80px; object-fit: contain; }
  h1 { font-size: 25px; margin: 6px 0 0; }
  .school { font-weight: bold; color: #153478; }
  p { margin: 8px 0; }
  .metadata { display: flex; flex-wrap: wrap; gap: 10px 24px; margin: 16px 0; }
  .table { overflow-x: auto; }
  table { border-collapse: collapse; width: 100%; }
  caption { text-align: left; font-weight: bold; padding: 0 0 8px; }
  th, td { padding: 8px 10px; border: 1px solid #c3cce0; text-align: right; }
  th { background: #e7eefb; color: #153478; }
  th:nth-child(2), td:nth-child(2) { text-align: left; overflow-wrap: anywhere; }
  tbody tr:nth-child(even) { background: #f5f8ff; }
  footer { margin-top: 16px; color: #374563; }
  .print-note { padding: 10px; margin-bottom: 14px; background: #edf3ff; }
  @media print {
    body { max-width: none; padding: 0; font-size: 11px; }
    .print-note { display: none; }
    thead { display: table-header-group; }
    tr { break-inside: avoid; }
    .table { overflow: visible; }
  }
</style>
</head>
<body>
<p class="print-note">Use your browser’s Print menu and select Save as PDF to export a copy.</p>
<header>
  <?php if ($logo !== false): ?>
    <img src="data:image/png;base64,<?= base64_encode($logo) ?>" alt="ISUdD school logo">
  <?php endif; ?>
  <div>
    <div class="school">Universidad de Dagupan · School of Basic Education</div>
    <h1><?= $escape($title) ?></h1>
    <p>iGiya Pangasinan Language Learning Application</p>
  </div>
</header>
<section class="metadata">
  <div><strong>Period</strong> <?= $escape($start) ?> through <?= $escape($end) ?></div>
  <div><strong>Prepared by</strong> <?= $escape($t['admin_label']) ?></div>
  <div><strong>Learners with activity</strong> <?= count($report['rows']) ?></div>
</section>
<div class="table">
<table>
  <caption>Learner standings and recorded activity</caption>
  <thead><tr><th scope="col">Rank</th><th scope="col">Learner</th><th scope="col">XP</th><th scope="col">Answers</th><th scope="col">Correct</th><th scope="col">Words viewed</th><th scope="col">Days active</th></tr></thead>
  <tbody>
  <?php if (!$report['rows']): ?>
    <tr><td colspan="7" style="text-align:center">No activity recorded for this period.</td></tr>
  <?php endif; ?>
  <?php foreach ($report['rows'] as $row): ?>
    <tr>
      <td><?= $row['rank'] ?></td><td><?= $escape($row['name']) ?></td><td><?= $row['xp'] ?></td>
      <td><?= $row['answers'] ?></td><td><?= $row['correct'] ?></td><td><?= $row['words_viewed'] ?></td><td><?= $row['days_active'] ?></td>
    </tr>
  <?php endforeach; ?>
  </tbody>
</table>
</div>
<footer>XP includes points from correct answers and Word Map stars. Words viewed counts distinct Learn Words cards.</footer>
</body>
</html>
