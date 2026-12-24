"use strict";
/* What the bench works out and shows, without any 3D: the muscle signal, the echo and the microwave. The lab and the page version share it. */
window.Bench = (() => {
  const clamp = (v, a = 0, b = 1) => Math.min(Math.max(v, a), b), mix = (a, b, t) => a + (b - a) * t, ease = (a, b, dt, s) => a + (b - a) * (1 - Math.exp(-dt * s)), smooth = (v, a = 0, b = 1) => { v = clamp((v - a) / (b - a)); return v * v * (3 - 2 * v); };
  // A muscle signal with three disturbances on top. Take them off one by one and every squeeze stands out.
  function muscle() {
    const N = 420, wave = new Float32Array(N), env = new Float32Array(N), clean = [false, false, false], level = [0, 0, 0], m = { clean, level, grip: 0 }; let head = 0, smoothV = 0, tw = 0;
    const effort = (t) => { const p = t % 3.1; return smooth(p, 0.5, 0.75) * smooth(p, 1.75, 1.45) + 0.75 * smooth(p, 2.2, 2.35) * smooth(p, 2.85, 2.65); };
    m.step = (t, dt) => {
      for (let i = 0; i < 3; i++) level[i] = ease(level[i], clean[i] ? 1 : 0, dt, 7);
      const steps = Math.max(1, Math.round(dt * 130)); for (let s = 0; s < steps; s++) { tw += dt / steps; const e = effort(tw), muscle = (Math.random() * 2 - 1) * (0.05 + e * 0.62), move = Math.sin(tw * 1.9) * 0.55 + Math.sin(tw * 3.3 + 1) * 0.25, hum = Math.sin(tw * 63) * 0.32, hiss = (Math.random() * 2 - 1) * 0.42; const v = muscle + move * (1 - level[0]) + hum * (1 - level[1]) + hiss * (1 - level[2]); wave[head] = v; smoothV = mix(smoothV, Math.abs(v), 0.055); env[head] = smoothV; head = (head + 1) % N; }
      const dirty = 3 - level[0] - level[1] - level[2], want = clamp(smoothV * 4.2 - 0.24 - dirty * 0.02), jitter = dirty * 0.1 * Math.sin(t * 31) * Math.sin(t * 17); m.grip = ease(m.grip, clamp(dirty > 0.4 ? 0.35 + jitter + (want - 0.5) * 0.25 : want), dt, 14);
    };
    m.say = () => clean.every(Boolean) ? "Clean. Now the hand closes when the muscle does." : "Take the noise away and the hand can follow.";
    m.draw = (g, w, h) => {
      g.fillStyle = "#04080b"; g.fillRect(0, 0, w, h); g.strokeStyle = "rgba(150,190,200,.14)"; g.lineWidth = 1.5; g.beginPath(); for (let i = 1; i < 10; i++) { g.moveTo(i * w / 10, 0); g.lineTo(i * w / 10, h); } for (let i = 1; i < 8; i++) { g.moveTo(0, i * h / 8); g.lineTo(w, i * h / 8); } g.stroke();
      const all = level[0] * level[1] * level[2], mid = h * 0.46, amp = h * 0.3; g.strokeStyle = `rgba(255,${Math.round(150 - 40 * all)},80,.95)`; g.lineWidth = 3; g.beginPath(); for (let i = 0; i < N; i++) { const v = wave[(head + i) % N]; g.lineTo(i / (N - 1) * w, mid - v * amp); } g.stroke();
      if (all > 0.02) { g.globalAlpha = all; g.fillStyle = "rgba(255,255,255,.12)"; g.strokeStyle = "#fff"; g.lineWidth = 5; g.beginPath(); for (let i = 0; i < N; i++) g.lineTo(i / (N - 1) * w, mid - env[(head + i) % N] * amp * 2.3); g.stroke(); g.globalAlpha = 1; }
      g.font = "600 25px ui-monospace,Menlo,monospace"; g.fillStyle = "rgba(220,235,240,.85)"; g.fillText("MUSCLE", 22, h - 22); g.textAlign = "right"; g.fillStyle = all > 0.8 ? "#ff8a55" : "rgba(220,235,240,.6)"; g.fillText(all > 0.8 ? (m.grip > 0.45 ? "SQUEEZE" : "RELAXED") : "TOO NOISY TO READ", w - 22, h - 22); g.textAlign = "left";
    };
    return m;
  }
  // A pulse goes out and comes back: far is where the box stands, from 0 to 1.
  function echo() {
    const m = { far: 0.55, now: 0.55, gap: 0.5, trip: 1, p: 0, cm: 75 };
    m.step = (t, dt) => { m.now = ease(m.now, m.far, dt, 9); m.gap = 0.1 + m.now * 0.62; m.trip = m.gap / 0.52; m.p = t % (0.35 + m.trip * 2); m.cm = Math.round(20 + m.now * 100); };
    // The pulses under way: which way each one goes, and how far it has come.
    m.pulses = () => Array.from({ length: 8 }, (_, i) => { const back = i > 3, q = m.p - (i % 4) * 0.055 - (back ? m.trip : 0); return q < 0 || q > m.trip ? null : { back, go: q / m.trip }; }).filter(Boolean);
    m.say = () => `The echo takes ${(m.cm * 2 / 34.3).toFixed(1)} thousandths of a second to come back.`;
    m.draw = (g, w, h) => {
      g.fillStyle = "#04080b"; g.fillRect(0, 0, w, h); const X = (s) => 24 + s / 3 * (w - 48), base = h * 0.56; g.strokeStyle = "rgba(150,190,200,.2)"; g.lineWidth = 2; g.beginPath(); g.moveTo(24, base); g.lineTo(w - 24, base); g.stroke();
      const burst = (c, when, size) => { const live = clamp((m.p - when) / 0.2); if (live <= 0) return; g.strokeStyle = c; g.lineWidth = 3.5; g.beginPath(); for (let i = 0; i <= 90; i++) { const u = i / 90; if (u > live) break; g.lineTo(X(when) + u * 74, base - Math.sin(u * 60) * size * Math.sin(u * Math.PI) ** 0.8 * h * 0.23); } g.stroke(); }; burst("#cfe4f2", 0, 1); burst("#ff7a45", m.trip * 2, 0.95 - m.now * 0.35);
      if (m.p > m.trip * 2) { g.strokeStyle = "rgba(255,255,255,.35)"; g.setLineDash([6, 8]); g.beginPath(); g.moveTo(X(0.06), base + 82); g.lineTo(X(m.trip * 2) + 8, base + 82); g.stroke(); g.setLineDash([]); } g.fillStyle = "#fff"; g.font = "600 52px -apple-system,system-ui,sans-serif"; g.fillText(m.cm + " cm", 24, 62); g.font = "500 25px -apple-system,system-ui,sans-serif"; g.fillStyle = "rgba(220,235,240,.7)"; g.fillText("sent", X(0) + 4, base + 116); g.fillStyle = "#ff8a55"; g.fillText("echo", X(m.trip * 2) + 6, base + 116);
    };
    return m;
  }
  // The microwave's brain: time, a door, and everything stops the moment it opens.
  function oven() {
    const SEG = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f];
    const O = { left: 0, on: false, open: false, swing: 0, spin: 0, light: 0, done: 0, seen: "" };
    O.min = () => { if (!O.on) O.left = Math.min(O.left + 60, 5999); }; O.ten = () => { if (!O.on) O.left = Math.min(O.left + 10, 5999); }; O.start = () => { if (O.left > 0 && !O.open) O.on = !O.on; }; O.door = () => { O.open = !O.open; O.done = 0; };
    O.step = (dt) => { const run = O.on && !O.open; if (run) { O.left -= dt; O.spin += dt * 0.9; if (O.left <= 0) { O.left = 0; O.on = false; O.done = 4; } } O.done = Math.max(0, O.done - dt); O.swing = ease(O.swing, O.open ? 1.75 : 0, dt, 6); O.light = ease(O.light, run || O.open ? 1 : 0, dt, 9); };
    O.say = () => O.done > 0 ? "Done." : O.on && O.open ? "Door open, so everything stops. Close it and it carries on." : O.on ? "Heating. Try opening the door." : O.open ? "Door open: it won’t start." : O.left ? "Ready to start." : "Add some time.";
    // Draws only when something changed, and says so.
    O.draw = (g, w, h, t) => { const s = Math.ceil(O.left - 1e-6), text = String(Math.floor(s / 60)).padStart(2, "0") + String(s % 60).padStart(2, "0"), blink = O.done > 0 && O.done % 0.5 < 0.25 || O.on && O.open && t % 1 < 0.45, key = text + blink; if (key === O.seen) return false; O.seen = key; g.fillStyle = "#0a0302"; g.fillRect(0, 0, w, h); for (let d = 0; d < 4; d++) { const x = 26 + d * 116 + (d > 1 ? 28 : 0), y = 18, a = 74, b = 56, bits = SEG[+text[d]]; [[x + 8, y, a - 16, 12], [x + a - 6, y + 8, 12, b - 10], [x + a - 6, y + b + 8, 12, b - 10], [x + 8, y + b * 2 - 2, a - 16, 12], [x - 6, y + b + 8, 12, b - 10], [x - 6, y + 8, 12, b - 10], [x + 8, y + b - 1, a - 16, 12]].forEach(([X, Y, W2, H2], i) => { g.fillStyle = bits >> i & 1 && !blink ? "#ff4a26" : "#1c0805"; g.beginPath(); g.roundRect(X, Y, W2, H2, 5); g.fill(); }); } g.fillStyle = blink ? "#1c0805" : "#ff4a26"; g.fillRect(250, 48, 11, 11); g.fillRect(250, 92, 11, 11); return true; };
    return O;
  }
  return { muscle, echo, oven };
})();
