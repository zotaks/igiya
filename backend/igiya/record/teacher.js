/* iGiya Recording Studio, teacher page: links for a native speaker, progress, and moving recordings as a ZIP. */
'use strict';

(() => {
  const $ = (id) => document.getElementById(id);
  const API = '../api/';
  let token = '';
  try { token = sessionStorage.getItem('igiya_admin_token') || ''; } catch (e) { /* private mode */ }

  async function call(path, { method = 'GET', body } = {}) {
    const headers = { 'Content-Type': 'application/json' };
    if (token) headers['X-Admin-Token'] = token;
    const res = await fetch(API + path, { method, headers, body: body ? JSON.stringify(body) : undefined, credentials: 'same-origin' });
    let json = null;
    try { json = await res.json(); } catch (e) { /* not JSON */ }
    if (res.status === 401 && path.startsWith('admin.php')) { signOut(); throw new Error('Please sign in again.'); }
    if (!res.ok || !json || !json.ok) throw new Error((json && json.error) || ('The server answered ' + res.status + '.'));
    return json;
  }
  const admin = (action, body) => body
    ? call('admin.php', { method: 'POST', body: { action, ...body } })
    : call('admin.php?action=' + encodeURIComponent(action));

  // ---------------------------------------------------------------- sign in

  $('loginForm').onsubmit = async (e) => {
    e.preventDefault();
    $('loginMsg').textContent = '';
    try {
      const r = await call('teacher_login.php', { method: 'POST', body: { name: $('name').value, passkey: $('passkey').value } });
      token = r.token;
      try { sessionStorage.setItem('igiya_admin_token', token); } catch (e2) { /* private mode */ }
      $('passkey').value = '';
      open();
    } catch (err) {
      $('loginMsg').textContent = err.message;
    }
  };

  function signOut() {
    if (token) call('admin.php', { method: 'POST', body: { action: 'logout' } }).catch(() => {});
    token = '';
    try { sessionStorage.removeItem('igiya_admin_token'); } catch (e) { /* private mode */ }
    $('panel').hidden = true;
    $('logoutBtn').hidden = true;
    $('login').hidden = false;
  }
  $('logoutBtn').onclick = signOut;

  async function open() {
    $('login').hidden = true;
    $('panel').hidden = false;
    $('logoutBtn').hidden = false;
    await refresh();
  }

  // ---------------------------------------------------------------- links

  async function refresh() {
    const r = await admin('recorder_links');
    $('progressText').textContent = `Recorded so far: ${r.words_recorded} of ${r.words_total} words & phrases, `
      + `${r.syllables_recorded} of ${r.syllables_total} syllables.`;
    const total = r.words_total + r.syllables_total;
    $('bar').style.width = (total ? 100 * (r.words_recorded + r.syllables_recorded) / total : 0) + '%';
    const box = $('links');
    box.textContent = '';
    if (!r.links.length) {
      box.innerHTML = '<p class="hint">No links yet.</p>';
      return;
    }
    for (const l of r.links) {
      const row = document.createElement('div');
      row.className = 'card';
      row.style.marginBottom = '10px';
      const state = l.active ? `works until ${l.expires_at}` : 'turned off or expired';
      row.innerHTML = `<b></b><br><small></small><br>`;
      row.querySelector('b').textContent = l.label;
      row.querySelector('small').textContent = `${l.saved} recordings saved · last used ${l.last_used || 'never'} · ${state}`;
      if (l.active) {
        const off = document.createElement('button');
        off.className = 'ghost';
        off.textContent = 'Turn off this link';
        off.onclick = async () => {
          if (!confirm('Turn off the link for ' + l.label + '? She will not be able to record with it any more.')) return;
          await admin('revoke_recorder_link', { link_id: l.link_id });
          refresh();
        };
        row.appendChild(off);
      }
      box.appendChild(row);
    }
  }

  $('makeForm').onsubmit = async (e) => {
    e.preventDefault();
    try {
      const r = await admin('create_recorder_link', { label: $('label').value, days: Number($('days').value) });
      // …/igiya/record/teacher.html → …/igiya/record/?k=<key>
      $('linkText').value = location.origin + location.pathname.replace(/record\/(teacher\.html)?$/, '') + r.path;
      $('newLink').hidden = false;
      $('httpsWarn').textContent = location.protocol === 'https:'
        ? ''
        : '⚠ This address is not https://. Phones only allow the microphone on https:// pages (or on this computer). '
          + 'Open this page through your online address (Cloudflare tunnel or web host) to make a link she can use.';
      $('label').value = '';
      refresh();
    } catch (err) {
      alert(err.message);
    }
  };

  $('copyBtn').onclick = async () => {
    try { await navigator.clipboard.writeText($('linkText').value); $('copyBtn').textContent = 'Copied ✓'; }
    catch (e) { $('linkText').select(); document.execCommand('copy'); }
  };
  $('shareBtn').onclick = async () => {
    const text = 'Salamat for helping iGiya! Open this link and record the Pangasinan words:';
    if (navigator.share) {
      try { await navigator.share({ title: 'iGiya Recording Studio', text, url: $('linkText').value }); } catch (e) { /* cancelled */ }
    } else {
      $('copyBtn').click();
    }
  };

  // ---------------------------------------------------------------- ZIP out / in

  $('downloadBtn').onclick = async () => {
    const msg = $('zipMsg');
    try {
      const m = await admin('recordings_manifest');
      const zip = new JSZip();
      const all = [...m.words.map((w) => w.file), ...m.syllables.map((s) => s.file)];
      let n = 0;
      for (const file of all) {
        msg.textContent = `Collecting ${++n} of ${all.length}…`;
        const res = await fetch('../audio/' + file, { credentials: 'same-origin' });
        if (res.ok) zip.file(file, await res.arrayBuffer());
      }
      zip.file('manifest.json', JSON.stringify(m, null, 1));
      msg.textContent = 'Making the ZIP…';
      const blob = await zip.generateAsync({ type: 'blob', compression: 'STORE' });
      const a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = 'iGiya_recordings_' + new Date().toISOString().slice(0, 10) + '.zip';
      a.click();
      msg.className = 'status good';
      msg.textContent = `Downloaded ${m.words.length} word recordings and ${m.syllables.length} syllables.`;
    } catch (err) {
      msg.className = 'status bad';
      msg.textContent = err.message;
    }
  };

  $('zipFile').onchange = async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    const msg = $('zipMsg');
    msg.className = 'status';
    try {
      const zip = await JSZip.loadAsync(file);
      const mf = zip.file('manifest.json');
      if (!mf) throw new Error('That ZIP has no manifest.json. Make it with “Download all recordings”.');
      const m = JSON.parse(await mf.async('string'));
      const missing = [];
      let words = 0;
      let syl = 0;
      const total = (m.words || []).length + (m.syllables || []).length;
      let n = 0;
      for (const w of m.words || []) {
        msg.textContent = `Adding ${++n} of ${total}…`;
        const f = zip.file(w.file);
        if (!f) continue;
        const wav = await IgiyaWav.toBase64(await f.async('blob'));
        const r = await admin('import_recording', { pangasinan: w.pangasinan, english: w.english, wav_base64: wav, ms: w.ms || 0 });
        if (r.words) words++; else missing.push(w.pangasinan);
      }
      for (const s of m.syllables || []) {
        msg.textContent = `Adding ${++n} of ${total}…`;
        const f = zip.file(s.file);
        if (!f) continue;
        const wav = await IgiyaWav.toBase64(await f.async('blob'));
        await admin('save_syllable', { syllable: s.syllable, wav_base64: wav });
        syl++;
      }
      msg.className = 'status good';
      msg.textContent = `Added ${words} word recordings and ${syl} syllables.`
        + (missing.length ? ` Not in this word list: ${missing.join(', ')}.` : '');
      refresh();
    } catch (err) {
      msg.className = 'status bad';
      msg.textContent = err.message;
    } finally {
      e.target.value = '';
    }
  };

  if (token) open().catch(() => signOut());
})();
