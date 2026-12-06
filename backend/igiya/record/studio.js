/* iGiya Recording Studio (for the native speaker): record each word, phrase and syllable; saved straight into iGiya. */
'use strict';

(() => {
  const $ = (id) => document.getElementById(id);
  const key = new URLSearchParams(location.search).get('k') || '';
  const API = '../api/recorder.php?k=' + encodeURIComponent(key);
  const LIMIT = { words: 8000, syllables: 3000 };     // longest recording, ms

  let data = null;
  let tab = 'words';
  let onlyTodo = true;
  let current = null;           // the item on screen
  let recording = false;
  let take = null;              // the last recording (not saved yet)
  let stopTimer = null;

  const show = (id, on = true) => { $(id).hidden = !on; };

  async function api(method, body) {
    const res = await fetch(API, {
      method,
      headers: body ? { 'Content-Type': 'application/json' } : {},
      body: body ? JSON.stringify(body) : undefined,
      credentials: 'same-origin',
    });
    let json = null;
    try { json = await res.json(); } catch (e) { /* not JSON */ }
    if (!res.ok || !json || !json.ok) throw new Error((json && json.error) || ('The server answered ' + res.status + '.'));
    return json;
  }

  // ---------------------------------------------------------------- start

  async function load() {
    if (!/^[a-f0-9]{32}$/.test(key)) return fail('This link is not complete. Ask the teacher to send it again.');
    try {
      data = await api('GET');
    } catch (e) {
      return fail(e.message);
    }
    show('loading', false);
    $('speaker').textContent = data.speaker;
    show('welcome');
    updateProgress();
  }

  function fail(text) {
    show('loading', false);
    $('errorText').textContent = text;
    show('error');
  }

  $('startBtn').onclick = async () => {
    $('micHelp').textContent = '';
    try {
      await IgiyaWav.open();
    } catch (e) {
      $('micHelp').textContent = (e && e.name === 'NotAllowedError')
        ? 'The microphone was not allowed. Tap the 🔒 or ⓘ next to the address, allow the microphone, then tap the button again.'
        : (e.message || 'The microphone could not start.');
      return;
    }
    show('welcome', false);
    show('studio');
    goTo(firstTodo());
  };

  // ---------------------------------------------------------------- the list

  const items = () => (tab === 'words' ? data.words : data.syllables);
  const visible = () => items().filter((it) => !onlyTodo || !it.recorded || it === current);
  const firstTodo = () => items().find((it) => !it.recorded) || (onlyTodo ? null : items()[0]);

  function updateProgress() {
    const w = data.words.filter((x) => x.recorded).length;
    const s = data.syllables.filter((x) => x.recorded).length;
    show('progress');
    const total = data.words.length + data.syllables.length;
    $('bar').style.width = (total ? (100 * (w + s) / total) : 0) + '%';
    $('counts').textContent = `${w} of ${data.words.length} words & phrases · ${s} of ${data.syllables.length} syllables`;
    $('tabWords').textContent = `(${data.words.length - w} to go)`;
    $('tabSyl').textContent = `(${data.syllables.length - s} to go)`;
  }

  function renderList() {
    $('listName').textContent = tab === 'words' ? 'words & phrases' : 'syllables';
    const box = $('list');
    box.textContent = '';
    for (const it of visible()) {
      const b = document.createElement('button');
      b.textContent = (it.recorded ? '✓ ' : '') + (it.pangasinan || it.syllable);
      if (it.recorded) b.className = 'done';
      if (it === current) b.classList.add('current');
      b.onclick = () => { goTo(it); window.scrollTo({ top: 0, behavior: 'smooth' }); };
      box.appendChild(b);
    }
  }

  function goTo(it) {
    resetTake();
    current = it;
    if (!it) {
      show('item', false);
      show('done');
      renderList();
      return;
    }
    show('done', false);
    show('item');
    const list = items();
    $('position').textContent = `${list.indexOf(it) + 1} / ${list.length}`;
    if (tab === 'words') {
      $('lesson').textContent = it.lesson || '';
      $('picture').textContent = it.picture || '';
      $('word').textContent = it.pangasinan;
      $('syllables').textContent = syllableLine(it.syllables, it.stress);
      $('meaning').textContent = it.english ? '“' + it.english + '”' : '';
      $('tip').textContent = it.pangasinan.includes(' ')
        ? 'Say the whole phrase once, naturally, like talking to a child.'
        : 'Say the word once, clearly and not too fast.';
    } else {
      $('lesson').textContent = `Used in ${it.words} word${it.words === 1 ? '' : 's'}`;
      $('picture').textContent = '';
      $('word').textContent = it.syllable;
      $('syllables').textContent = '';
      $('meaning').textContent = it.examples && it.examples.length ? 'as in: ' + it.examples.join(', ') : '';
      $('tip').textContent = 'Say only this syllable, short and clear, the way it sounds inside those words.';
    }
    show('savedBtn', !!it.recorded);
    renderList();
  }

  /** "ma-san-tos ya ka-bwa-san" → "ma · san · tos   ya   ka · bwa · san"; the stressed syllable in CAPITALS. */
  function syllableLine(syl, stress) {
    if (!syl) return '';
    let n = 0;
    return syl.split(' ').map((w) => w.split('-').map((s) => {
      n++;
      return stress && n === stress ? s.toUpperCase() : s;
    }).join(' · ')).join('     ');
  }

  // ---------------------------------------------------------------- recording

  function resetTake() {
    if (take && take.url) URL.revokeObjectURL(take.url);
    take = null;
    show('review', false);
    show('controls');
    show('player', false);
    $('player').removeAttribute('src');
    $('status').textContent = '';
    $('status').className = 'status';
    $('meter').style.width = '0';
  }

  $('recBtn').onclick = async () => {
    if (!recording) {
      resetTake();
      try {
        await IgiyaWav.start((lvl) => { $('meter').style.width = Math.round(lvl * 100) + '%'; });
      } catch (e) {
        return status(e.message || 'The microphone could not start.', 'bad');
      }
      recording = true;
      $('recBtn').textContent = '■ Stop';
      $('recBtn').classList.add('on');
      status('Listening… say it now, then tap Stop.');
      stopTimer = setTimeout(stopRecording, LIMIT[tab]);
    } else {
      stopRecording();
    }
  };

  async function stopRecording() {
    if (!recording) return;
    clearTimeout(stopTimer);
    recording = false;
    $('recBtn').textContent = '● Record';
    $('recBtn').classList.remove('on');
    $('meter').style.width = '0';
    const res = await IgiyaWav.stop();
    if (!res) return status('I couldn’t hear anything. Move a little closer and try again.', 'bad');
    take = res;
    $('player').src = res.url;
    show('player');
    show('controls', false);
    show('review');
    if (res.peak > 0.99) status('It may be too loud. Listen: if it sounds rough, hold the phone a bit farther and tap Again.', 'bad');
    else status('Listen. If it sounds right, tap Save.');
    $('player').play().catch(() => {});
  }

  $('againBtn').onclick = () => { resetTake(); $('recBtn').click(); };

  $('saveBtn').onclick = async () => {
    if (!take || !current) return;
    $('saveBtn').disabled = true;
    status('Saving…');
    const body = tab === 'words'
      ? (current.bank_id ? { bank_id: current.bank_id, wav_base64: take.base64, ms: take.ms }
                         : { word_id: current.word_id, wav_base64: take.base64, ms: take.ms })
      : { syllable: current.syllable, wav_base64: take.base64 };
    try {
      const r = await api('POST', body);
      current.recorded = true;
      if (r.audio_file) current.audio_file = r.audio_file;
      updateProgress();
      status('Saved ✓ Salamat!', 'good');
      const done = current;
      setTimeout(() => {
        if (current !== done) return;
        const list = items();
        const after = list.slice(list.indexOf(done) + 1).find((x) => !onlyTodo || !x.recorded);
        goTo(after || firstTodo());
      }, 700);
    } catch (e) {
      status('Not saved: ' + e.message + ' Tap Save to try again.', 'bad');
    } finally {
      $('saveBtn').disabled = false;
    }
  };

  function status(text, kind) {
    $('status').textContent = text;
    $('status').className = 'status' + (kind ? ' ' + kind : '');
  }

  // ---------------------------------------------------------------- moving around

  function step(dir) {
    const list = visible();
    const i = list.indexOf(current);
    const next = list[(i + dir + list.length) % list.length];
    goTo(next || null);
  }
  $('skipBtn').onclick = () => step(1);
  $('prevBtn').onclick = () => step(-1);

  $('savedBtn').onclick = () => {
    if (!current) return;
    const file = tab === 'words' ? current.audio_file : current.file;
    if (!file) return;
    $('player').src = '../audio/' + file + '?t=' + Date.now();
    show('player');
    $('player').play().catch(() => {});
  };

  document.querySelectorAll('.tab').forEach((b) => {
    b.onclick = () => {
      if (recording) return;
      document.querySelectorAll('.tab').forEach((x) => x.classList.toggle('active', x === b));
      tab = b.dataset.tab;
      goTo(firstTodo());
    };
  });

  $('onlyTodo').onchange = (e) => {
    onlyTodo = e.target.checked;
    goTo(current && (!onlyTodo || !current.recorded) ? current : firstTodo());
  };

  load();
})();
