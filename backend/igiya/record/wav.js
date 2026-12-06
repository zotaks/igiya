/* iGiya Recording Studio: records the microphone as a clean WAV file (22,050 Hz, mono, 16-bit), the same kind of file
   the Teacher Dashboard saves. Works in Chrome, Edge, Firefox and Safari (phones too). Needs https (or localhost). */
'use strict';

const IgiyaWav = (() => {
  const OUT_RATE = 22050;
  let ctx = null;
  let stream = null;
  let source = null;
  let node = null;
  let chunks = [];
  let onLevel = null;

  /** Asks for the microphone once (call from a button tap). */
  async function open() {
    if (stream) return;
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      throw new Error('This browser cannot use the microphone here. Open the link in Chrome or Safari, and make sure it starts with https://');
    }
    stream = await navigator.mediaDevices.getUserMedia({
      audio: { channelCount: 1, echoCancellation: false, noiseSuppression: true, autoGainControl: true },
    });
    ctx = new (window.AudioContext || window.webkitAudioContext)();
    source = ctx.createMediaStreamSource(stream);
  }

  /** Starts recording. level(0..1) is called while recording (for the meter). */
  async function start(level) {
    await open();
    if (ctx.state === 'suspended') await ctx.resume();
    chunks = [];
    onLevel = level || null;
    node = ctx.createScriptProcessor(4096, 1, 1);
    node.onaudioprocess = (e) => {
      const data = e.inputBuffer.getChannelData(0);
      chunks.push(new Float32Array(data));
      if (onLevel) {
        let peak = 0;
        for (let i = 0; i < data.length; i += 8) peak = Math.max(peak, Math.abs(data[i]));
        onLevel(Math.min(1, peak * 1.4));
      }
    };
    source.connect(node);
    node.connect(ctx.destination); // needed in some browsers for the processor to run (it outputs silence)
  }

  /** Stops and returns {wav: Blob, base64, ms (speech after trimming), seconds, peak, url} or null if nothing was heard. */
  async function stop() {
    if (!node) return null;
    source.disconnect(node);
    node.disconnect();
    node.onaudioprocess = null;
    node = null;
    const total = chunks.reduce((n, c) => n + c.length, 0);
    const all = new Float32Array(total);
    let off = 0;
    for (const c of chunks) { all.set(c, off); off += c.length; }
    chunks = [];
    const trimmed = trim(all, ctx.sampleRate);
    if (!trimmed) return null;
    const resampled = await resample(trimmed.samples, ctx.sampleRate, OUT_RATE);
    normalize(resampled);
    const wav = encode(resampled, OUT_RATE);
    return {
      wav,
      base64: await toBase64(wav),
      ms: Math.round(trimmed.speechMs),
      seconds: resampled.length / OUT_RATE,
      peak: trimmed.peak,
      url: URL.createObjectURL(wav),
    };
  }

  /** Cuts the silence before and after the voice (keeps 150 ms each side). Null when it was (almost) silent. */
  function trim(x, rate) {
    const frame = Math.round(rate * 0.02);
    const rms = [];
    let peak = 0;
    for (let i = 0; i + frame <= x.length; i += frame) {
      let s = 0;
      for (let j = i; j < i + frame; j++) { s += x[j] * x[j]; peak = Math.max(peak, Math.abs(x[j])); }
      rms.push(Math.sqrt(s / frame));
    }
    if (!rms.length || peak < 0.02) return null;
    const sorted = [...rms].sort((a, b) => a - b);
    const floor = sorted[Math.floor(sorted.length * 0.1)];
    const loud = sorted[Math.floor(sorted.length * 0.95)];
    const threshold = Math.max(floor * 3, loud * 0.12, 0.008);
    let first = rms.findIndex((v) => v > threshold);
    let last = rms.length - 1 - [...rms].reverse().findIndex((v) => v > threshold);
    if (first < 0) return null;
    const speechMs = (last - first + 1) * 20;
    const pad = Math.round(150 / 20);
    first = Math.max(0, first - pad);
    last = Math.min(rms.length - 1, last + pad);
    const samples = x.slice(first * frame, (last + 1) * frame);
    // soft edges: no click
    const fade = Math.min(samples.length >> 2, Math.round(rate * 0.01));
    for (let i = 0; i < fade; i++) {
      samples[i] *= i / fade;
      samples[samples.length - 1 - i] *= i / fade;
    }
    return { samples, speechMs, peak };
  }

  async function resample(x, from, to) {
    if (from === to) return x;
    const length = Math.max(1, Math.round(x.length * to / from));
    const Offline = window.OfflineAudioContext || window.webkitOfflineAudioContext;
    try {
      const off = new Offline(1, length, to);
      const buf = off.createBuffer(1, x.length, from);
      buf.getChannelData(0).set(x);
      const src = off.createBufferSource();
      src.buffer = buf;
      src.connect(off.destination);
      src.start();
      const out = await off.startRendering();
      return out.getChannelData(0).slice();
    } catch (e) {
      // older browsers: plain linear interpolation
      const out = new Float32Array(length);
      const step = from / to;
      for (let i = 0; i < length; i++) {
        const p = i * step;
        const k = Math.floor(p);
        const f = p - k;
        out[i] = (x[k] || 0) * (1 - f) + (x[k + 1] || 0) * f;
      }
      return out;
    }
  }

  /** Brings a quiet recording up to a good level (at most 4×, never clipping). */
  function normalize(x) {
    let peak = 0;
    for (let i = 0; i < x.length; i++) peak = Math.max(peak, Math.abs(x[i]));
    if (peak <= 0) return;
    const gain = Math.min(4, 0.89 / peak);
    if (gain > 1.05 || gain < 1) for (let i = 0; i < x.length; i++) x[i] *= gain;
  }

  function encode(x, rate) {
    const buf = new ArrayBuffer(44 + x.length * 2);
    const v = new DataView(buf);
    const str = (o, s) => { for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
    str(0, 'RIFF'); v.setUint32(4, 36 + x.length * 2, true); str(8, 'WAVE');
    str(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
    v.setUint32(24, rate, true); v.setUint32(28, rate * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true);
    str(36, 'data'); v.setUint32(40, x.length * 2, true);
    for (let i = 0; i < x.length; i++) {
      const s = Math.max(-1, Math.min(1, x[i]));
      v.setInt16(44 + i * 2, s < 0 ? s * 0x8000 : s * 0x7fff, true);
    }
    return new Blob([buf], { type: 'audio/wav' });
  }

  function toBase64(blob) {
    return new Promise((resolve, reject) => {
      const r = new FileReader();
      r.onload = () => resolve(String(r.result).split(',')[1]);
      r.onerror = reject;
      r.readAsDataURL(blob);
    });
  }

  return { open, start, stop, toBase64 };
})();
