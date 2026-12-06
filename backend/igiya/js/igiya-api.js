// iGiya API client — include this in the app's web screens:
//   <script src="js/igiya-api.js"></script>
// Every call returns a Promise with the JSON from the PHP API.
// If the app runs on another device (tablet), change BASE to the PC's
// address on the same Wi-Fi, e.g. "http://192.168.1.10/igiya/api".
const IgiyaAPI = (() => {
  const BASE = (window.IGIYA_API_BASE || 'http://localhost/igiya/api').replace(/\/$/, '');

  // Storage helpers (private windows may block localStorage)
  const get = (k) => { try { return localStorage.getItem(k); } catch (e) { return null; } };
  const set = (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch (e) {} };

  // A random id for this browser/tablet. A learner's name is linked to the
  // first device that logs in with it.
  function deviceId() {
    let id = get('igiya_device_id');
    if (!id || !/^[A-Za-z0-9-]{16,64}$/.test(id)) {
      const bytes = new Uint8Array(16);
      crypto.getRandomValues(bytes);
      id = 'web-' + Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
      set('igiya_device_id', id);
    }
    return id;
  }
  const token = () => get('igiya_token');

  // Admin Dashboard token (kept only for this browser tab)
  const ADMIN_KEY = 'igiya_admin';
  function currentAdmin() { try { return JSON.parse(sessionStorage.getItem(ADMIN_KEY)); } catch (e) { return null; } }
  function saveAdmin(a) { try { sessionStorage.setItem(ADMIN_KEY, JSON.stringify(a)); } catch (e) {} }
  function forgetAdmin() { try { sessionStorage.removeItem(ADMIN_KEY); } catch (e) {} }
  const teacherKey = () => get('igiya_teacher_key');

  async function call(path, options = {}) {
    const headers = { 'Content-Type': 'application/json' };
    if (token()) headers['X-Igiya-Token'] = token();
    if (teacherKey()) headers['X-Igiya-Teacher-Key'] = teacherKey();
    const admin = currentAdmin();
    if (admin && admin.token) headers['X-Admin-Token'] = admin.token;
    let res;
    try { res = await fetch(BASE + '/' + path, { ...options, headers }); }
    catch (e) { throw new Error('Can’t reach the iGiya server at ' + BASE + '. Is Apache running in XAMPP?'); }
    let data;
    try { data = await res.json(); } catch { throw new Error('The server did not answer with JSON. Is Apache running in XAMPP?'); }
    if (!data.ok) {
      const err = new Error(data.error || 'Request failed');
      err.details = data; err.code = data.code || null; err.status = res.status;
      if (data.code === 'admin_only') err.adminSessionEnded = true;
      throw err;
    }
    return data;
  }
  const post = (path, body) => call(path, { method: 'POST', body: JSON.stringify(body) });
  const admin = (action, body = {}) => post('admin.php', { action, ...body });

  // Remember who is logged in on this device
  const KEY = 'igiya_student';
  function saveStudent(s) { set(KEY, JSON.stringify(s)); }
  function currentStudent() { try { return JSON.parse(get(KEY)); } catch (e) { return null; } }
  function logout() { set(KEY, null); set('igiya_token', null); }

  // Name rule for the Start page: letters (including ñ, ë, accents) and spaces only.
  // Returns { ok, message, invalidCharacters } so the screen can show the warning banner
  // while the child is still typing, before anything is sent to the server.
  function validateName(raw) {
    const name = String(raw || '').replace(/\s+/g, ' ').trim();
    const bad = [...new Set(name.match(/[^\p{L} ]/gu) || [])];
    if (bad.length) return { ok: false, name, invalidCharacters: bad, message: 'Letters only, please! Your name can’t have numbers or symbols.' };
    if (name.length < 2) return { ok: false, name, invalidCharacters: [], message: 'Please type your name (at least 2 letters).' };
    if (name.length > 40) return { ok: false, name, invalidCharacters: [], message: 'Your name is too long (40 letters at most).' };
    return { ok: true, name, invalidCharacters: [], message: '' };
  }

  return {
    validateName,
    currentStudent,
    logout,
    // Login screen: name only. A teacher name returns role 'teacher' (needs_passkey) instead.
    async login(name) {
      const check = validateName(name);
      if (!check.ok) { const err = new Error(check.message); err.details = { invalid_characters: check.invalidCharacters }; throw err; }
      const data = await post('login.php', { name: check.name, device_id: deviceId() });
      if (data.role === 'teacher') return data; // teacher name: ask for the secret key, then call teacherLogin()
      saveStudent(data.student);
      set('igiya_token', data.token);
      return data;
    },
    topics: () => call('topics.php'),
    wordsInTopic: (topicId) => call('words.php?topic_id=' + encodeURIComponent(topicId)),
    allWords: () => call('words.php'),
    randomWords: (n = 5) => call('words.php?random=' + n),
    // activity: 'learn_words' | 'listen_find' | 'say_it' | 'build_word' | 'quiz'
    saveResult({ wordId, activity, isCorrect, answerGiven = null, sessionCode = null, difficulty = null, studentId = null }) {
      const s = studentId || (currentStudent() || {}).student_id;
      if (!s) return Promise.reject(new Error('No student is logged in.'));
      return post('save_result.php', {
        student_id: s, token: token(), word_id: wordId, activity,
        is_correct: !!isCorrect, answer_given: answerGiven, session_code: sessionCode, difficulty,
      });
    },
    // Use one code for all the answers in one quiz run
    newQuizSession: () => 'quiz-' + Date.now() + '-' + Math.random().toString(36).slice(2, 7),
    progress(studentId = null) {
      const s = studentId || (currentStudent() || {}).student_id;
      return call('progress.php?student_id=' + encodeURIComponent(s));
    },
    // ---- teacher only (XAMPP computer, or another computer with the teacher key)
    allRecords: () => call('records.php'),
    studentRecords: (studentId) => call('records.php?student_id=' + encodeURIComponent(studentId)),
    // Frees a learner's name from their tablet (lost/new tablet). Progress is kept.
    releaseDevice: (studentId) => post('release_device.php', { student_id: studentId }),
    setTeacherKey: (key) => set('igiya_teacher_key', key ? String(key).trim() : null),
    hasTeacherKey: () => !!teacherKey(),
    deviceId,

    // ---- Teacher Dashboard API (teacher name + secret key, see api/config.php) ----
    currentAdmin,
    forgetAdmin,
    async teacherLogin(name, passkey) {
      const data = await post('teacher_login.php', { name, passkey });
      saveAdmin({ label: data.admin.label, token: data.token });
      return data;
    },
    async adminLogout() { try { await admin('logout'); } catch (e) {} forgetAdmin(); },
    adminOverview: () => call('admin.php?action=overview'),
    adminStudent: (id) => call('admin.php?action=student&student_id=' + encodeURIComponent(id)),
    renameStudent: (id, name) => admin('rename_student', { student_id: id, name }),
    resetProgress: (id) => admin('reset_progress', { student_id: id }),
    deleteStudent: (id) => admin('delete_student', { student_id: id }),
    unlinkTablet: (id) => admin('release_device', { student_id: id }),
    adminWords: () => call('admin.php?action=words'),
    saveWord: (w) => admin(w.word_id ? 'update_word' : 'add_word', w),
    deleteWord: (id) => admin('delete_word', { word_id: id }),
    admins: () => call('admin.php?action=admins'),
    addAdmin: (label, passkey) => admin('add_admin', { label, passkey }),
    removeAdmin: (id) => admin('remove_admin', { admin_id: id }),
    activityLog: () => call('admin.php?action=log'),
    signOutOthers: () => admin('sign_out_others'),
  };
})();
