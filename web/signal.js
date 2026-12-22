"use strict";
/* The signal: everything the one coloured line does. The filter in the opening, the ECG that unfolds into its scalogram,
   the three lab instruments, the circle that becomes a sine, and the chat's voice. */
AJ.signal = (() => {
  const { theme, el, clamp, smooth, still, css, look, loop, fit } = AJ;
  const TAU = 2 * Math.PI;
  const hiss = (t) => Math.sin(t * 731.3) * 0.5 + Math.sin(t * 1213.7 + 1) * 0.3 + Math.sin(t * 1987.1 + 2) * 0.2;
  function ultrasound(stage, time) {
    const local = time % 3, carrier = Math.sin(2 * Math.PI * 15 * local);
    const win = (centre) => { const d = Math.abs(local - centre) / 0.21; return d < 1 ? 1 - Math.pow(d, 6) : 0; };
    if (stage === 0) return 0.85 * win(0.55) * carrier;
    if (stage === 1) return 0.07 * win(1.9) * carrier + 0.05 * hiss(time);
    if (stage === 2) return 0.85 * win(1.9) * carrier + 0.015 * hiss(time);
    return 0.9 * win(1.9);
  }
  // A made-up EMG: a muscle that tightens every second and a half.
  function biosignal(filters, time) {
    const near = (time % 1.5 - 0.75) / 0.24, effort = Math.exp(-near * near);
    let v = effort * (Math.sin(time * 139) * 0.5 + Math.sin(time * 211 + 1) * 0.35 + Math.sin(time * 87 + 2) * 0.35);
    if (!filters.has(0)) v += 0.38 * Math.sin(2 * Math.PI * 0.31 * time);
    if (!filters.has(1)) v += 0.09 * Math.sin(2 * Math.PI * 50 * time);
    if (!filters.has(2)) v += 0.07 * hiss(time);
    return v;
  }
  // A rod on a wheel with a PID loop that can be switched off. A toy, not the vehicle's code.
  function balanceModel() {
    const m = { tilt: 0.14, rate: 0, sum: 0, last: null, pushes: 0, since: 0 };
    m.stand = () => { m.tilt = 0.14; m.rate = 0; m.sum = 0; };
    m.push = () => { if (Math.abs(m.tilt) >= 1.35) m.stand(); m.pushes += 1; m.rate += m.pushes % 2 ? 1.9 : -1.9; };
    m.advance = (now, controller, selfPush) => {
      const elapsed = m.last == null ? 0 : Math.min(now - m.last, 0.05);
      m.last = now;
      if (elapsed <= 0) return;
      if (selfPush) { m.since += elapsed; if (m.since > 3.2) { m.since = 0; m.push(); } }
      const dt = elapsed / 4;
      for (let i = 0; i < 4; i++) {
        if (Math.abs(m.tilt) >= 1.35) { m.rate = 0; break; }
        m.sum += m.tilt * dt;
        const control = controller ? 70 * m.tilt + 30 * m.sum + 13 * m.rate : 0;
        m.rate += (14 * Math.sin(m.tilt) - control * Math.cos(m.tilt)) * dt;
        m.tilt += m.rate * dt;
      }
      m.tilt = Math.max(-1.35, Math.min(1.35, m.tilt));
    };
    return m;
  }
  // Noise that belongs to the signal and travels with it: the same place always has the same bump.
  const chance = (n) => { const s = Math.sin(n * 127.1) * 43758.5453; return (s - Math.floor(s)) * 2 - 1; };
  const rough = (u) => { const i = Math.floor(u), f = u - i, s = f * f * (3 - 2 * f); return chance(i) * (1 - s) + chance(i + 1) * s; };

  function line(g, from, to, step, y, color, width) {
    g.beginPath();
    for (let x = from; x < to; x += step) x === from ? g.moveTo(x, y(x)) : g.lineTo(x, y(x));
    g.lineTo(to, y(to)); g.strokeStyle = color; g.lineWidth = width; g.stroke();
  }

  // ---------- The opening: noise comes in from the left, the filter stands where the pointer puts it, and the signal leaves clean.
  function filter(words) {
    const canvas = el("canvas", { "aria-hidden": "true" });
    const handle = el("div", { class: "filter", role: "slider", tabindex: "0", "aria-label": words.hint, "aria-valuemin": "0", "aria-valuemax": "100" }, el("span", { class: "raw", text: words.raw }), el("span", { class: "clean", text: words.clean }));
    const band = el("div", { class: "band" }, canvas, handle);
    // It starts at the right edge, so the page opens on noise alone, and sweeps in.
    let at = still.matches ? 0.36 : 1.02, goal = 0.36, touched = false, pace = 0;
    const aim = (v) => { goal = clamp(v, 0.04, 0.96); handle.setAttribute("aria-valuenow", Math.round(goal * 100)); touched = true; wake(); };
    const wake = loop(band, (time, dt) => {
      const sheet = fit(canvas);
      if (!sheet) return;
      const { g, width: w, height: h } = sheet, c = look.colors, big = Math.min(h * 0.33, 92), long = Math.max(230, w * 0.2);
      if (still.matches) at = goal; else { pace += ((goal - at) * (touched ? 170 : 14) - pace * (touched ? 24 : 7.4)) * dt; at += pace * dt; }
      const x0 = at * w, flow = time * 90;
      const clean = (x) => { const u = (x - flow) / long; return Math.sin(u * TAU) * 0.72 + Math.sin(u * TAU * 0.382 + 1) * 0.28; };
      const y = (x) => { const u = x - flow, dirt = 1 - smooth(x, x0 - 26, x0 + 26); return h / 2 - big * (clean(x) + (dirt ? dirt * (rough(u / 2.6) * 0.62 + rough(u / 9) * 0.42 + rough(u / 31) * 0.3) : 0)); };
      line(g, 0, Math.max(1, x0), 1.5, y, css(c.muted, 0.75), 1.4);
      if (x0 < w) line(g, Math.max(0, x0), w, 3, y, css(c.focus), 4);
      handle.style.transform = "translateX(" + x0 + "px)";
      handle.firstChild.style.opacity = smooth(at, 0.06, 0.14); handle.lastChild.style.opacity = 1 - smooth(at, 0.84, 0.92);
    });
    const place = (e) => { const r = band.getBoundingClientRect(); aim((e.clientX - r.left) / r.width); };
    band.addEventListener("pointermove", (e) => { if (e.pointerType === "mouse" || e.buttons) place(e); }, { passive: true });
    band.addEventListener("pointerdown", place);
    handle.addEventListener("keydown", (e) => { const step = { ArrowLeft: -0.05, ArrowRight: 0.05 }[e.key]; if (step) { e.preventDefault(); aim(goal + step); } });
    return band;
  }

  // ---------- The ECG: made-up rhythms, from a few bumps per beat.
  const RHYTHMS = { normal: [0.86], af: [0.52, 0.94, 0.63, 0.47, 0.81, 0.58, 1.02, 0.68, 0.49, 0.77] };
  const Q = [-0.030, 0.010, -0.10], R = [0, 0.011, 1], S = [0.032, 0.012, -0.20], T = [0.25, 0.045, 0.26], P = [-0.17, 0.025, 0.13];
  const RIPPLES = [[6.3, 0.035], [8.1, 0.02]];
  function beats(name) { let time = 0; return RHYTHMS[name].map((gap) => { const start = time; time += gap; return start; }); }
  const period = (name) => RHYTHMS[name].reduce((a, b) => a + b, 0);
  function value(name, time) {
    const span = period(name), local = time % span, waves = name === "normal" ? [P, Q, R, S, T] : [Q, R, S, T];
    let v = 0;
    for (const beat of beats(name)) for (const shift of [-span, 0, span]) {
      const distance = local - beat - shift;
      if (Math.abs(distance) >= 0.5) continue;
      for (const [offset, width, height] of waves) { const x = (distance - offset) / width; v += height * Math.exp(-x * x / 2); }
    }
    if (name === "af") for (const [rate, height] of RIPPLES) v += height * Math.sin(2 * Math.PI * rate * time);
    return v;
  }

  // The trace lies flat across the page. As the reader scrolls, it unfolds into the real scalogram of the same rhythm: time across,
  // frequency into the depth, strength as height. Plain WebGL: 14,080 points, drawn only when something moved.
  const VERTEX = `attribute vec2 at; attribute vec2 high; uniform float rhythm, spread, yaw, pitch, aspect, zoom, lift; varying float v; varying float back; varying float rim;
    void main() { float h = mix(high.x, high.y, rhythm); v = h; back = at.y; rim = smoothstep(0., .03, at.x) * smoothstep(1., .97, at.x);
      vec3 p = vec3(at.x * 2. - 1., h * .34 * spread + lift, (at.y - .5) * 1.25 * spread);
      p.xz = mat2(cos(yaw), -sin(yaw), sin(yaw), cos(yaw)) * p.xz;
      float up = p.y * cos(pitch) + p.z * sin(pitch), far = p.z * cos(pitch) - p.y * sin(pitch), w = 1. + far * .42;
      gl_Position = vec4(p.x * zoom, up * aspect * zoom - .16 * w, far * .4 * w, w); }`;
  const PIXEL = `precision mediump float; uniform vec4 low, high_, ink; uniform float lines, shows; varying float v; varying float back; varying float rim;
    void main() { float t = smoothstep(.12, .95, v); vec3 body = mix(low.rgb, high_.rgb, t * .82); vec3 c = mix(body, mix(ink.rgb, high_.rgb, smoothstep(.2, .7, v)), lines);
      float a = mix(1., .1 + .75 * t, lines) * shows * rim; gl_FragColor = vec4(mix(c, low.rgb, back * .35) * a, a); }`;
  function unfolding(state) {
    const sheet = el("canvas", { class: "gl", "aria-hidden": "true" }), over = el("canvas", { class: "over", "aria-hidden": "true" });
    const T = window.TERRAIN, gl = T && sheet.getContext("webgl", { antialias: true, premultipliedAlpha: true });
    let set = null, count = 0, wires = 0, mixed = state.rhythm === "af" ? 1 : 0, turned = 0, swing = 0, held = null, old = "";
    function start() {
      const bytes = (text) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0)), a = bytes(T.normal), b = bytes(T.af), W = T.wide, H = T.high;
      const points = new Float32Array(W * H * 4), faces = [], rows = [];
      for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
        const i = y * W + x; points.set([x / (W - 1), y / (H - 1), a[i] / 255, b[i] / 255], i * 4);
        if (x < W - 1) { rows.push(i, i + 1); if (y < H - 1) faces.push(i, i + 1, i + W, i + 1, i + W + 1, i + W); }
      }
      const program = gl.createProgram();
      for (const [kind, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, PIXEL]]) { const s = gl.createShader(kind); gl.shaderSource(s, source); gl.compileShader(s); gl.attachShader(program, s); }
      gl.linkProgram(program);
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return;
      gl.useProgram(program);
      gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, points, gl.STATIC_DRAW);
      for (const [name, offset] of [["at", 0], ["high", 8]]) { const p = gl.getAttribLocation(program, name); gl.enableVertexAttribArray(p); gl.vertexAttribPointer(p, 2, gl.FLOAT, false, 16, offset); }
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array([...faces, ...rows]), gl.STATIC_DRAW);
      count = faces.length; wires = rows.length;
      const where = {}; set = (name, ...v) => gl["uniform" + v.length + "f"](where[name] ??= gl.getUniformLocation(program, name), ...v);
      gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.clearColor(0, 0, 0, 0);
    }
    if (gl) { start(); sheet.addEventListener("webglcontextlost", (e) => { e.preventDefault(); set = null; }); sheet.addEventListener("webglcontextrestored", () => { start(); old = ""; wake(); }); }

    const draw = (time, dt) => {
      const top = fit(over);
      if (!top) return;
      const { g, width: w, height: h } = top, c = look.colors, goal = state.rhythm === "af" ? 1 : 0, spread = set ? smooth(state.progress, 0.14, 0.78) : 0;
      mixed += (goal - mixed) * (still.matches ? 1 : 1 - Math.exp(-dt * 7)); if (Math.abs(goal - mixed) < 0.002) mixed = goal;
      if (!held && !still.matches) { turned += swing * dt; swing *= Math.exp(-dt * 3); turned *= Math.exp(-dt * 0.5); }
      const flat = 1 - smooth(spread, 0.04, 0.42), narrow = w < h, seconds = narrow ? 3 : 6, per = w / seconds, base = h * 0.6;
      if (flat > 0) {
        const t = still.matches ? 0 : time, y = (x) => { const at = t + x / per; return base - (value("normal", at) * (1 - mixed) + value("af", at) * mixed) * h * 0.3 * flat; };
        g.globalAlpha = flat; line(g, 0, w, 1.5, y, css(c.focus), narrow ? 3 : 4); g.globalAlpha = 1;
      }
      if (!set) return;
      const key = [spread, mixed, turned, w, h, look.scheme, look.palette].join();
      if (key === old) return;
      old = key;
      const ratio = Math.min(window.devicePixelRatio || 1, 2), W = Math.round(w * ratio), H = Math.round(h * ratio);
      if (sheet.width !== W || sheet.height !== H) { sheet.width = W; sheet.height = H; }
      gl.viewport(0, 0, W, H); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      if (spread <= 0.02) return;
      const tone = (name, k) => set(name, k[0] / 255, k[1] / 255, k[2] / 255, 1);
      set("rhythm", mixed); set("spread", spread); set("aspect", w / h); set("zoom", narrow ? 1.75 : 1 - 0.16 * spread); set("yaw", -0.42 * spread + turned); set("pitch", 0.62 * spread); set("shows", smooth(spread, 0.02, 0.2));
      tone("low", c.canvas); tone("high_", c.focus); tone("ink", c.ink);
      set("lines", 0); set("lift", 0); gl.drawElements(gl.TRIANGLES, count, gl.UNSIGNED_SHORT, 0);
      set("lines", 1); set("lift", 0.0035); gl.drawElements(gl.LINES, wires, gl.UNSIGNED_SHORT, count * 2);
    };
    const wake = loop(over, draw, "10%");
    sheet.addEventListener("pointerdown", (e) => { held = { x: e.clientX, turned }; sheet.setPointerCapture(e.pointerId); });
    sheet.addEventListener("pointermove", (e) => { if (!held) return; const to = clamp(held.turned + (e.clientX - held.x) / 420, -1.3, 1.3); swing = (to - turned) * 30; turned = to; wake(); });
    for (const end of ["pointerup", "pointercancel"]) sheet.addEventListener(end, () => { held = null; });
    return { nodes: [sheet, over], wake, solid: () => Boolean(set) };
  }

  // ---------- The lab instrument: one screen, three channels. The newest moment is the dot; the line runs off to the left.
  function instrument() {
    const canvas = el("canvas", { "aria-hidden": "true" }), model = balanceModel(), past = [];
    const now = { kind: "", stage: 2, filters: new Set(), controller: true, since: 0, before: null };
    // Each channel gives the height of the line at a moment, from -1 to 1.
    const read = (kind, stage, filters) => kind === "ultrasound" ? (t) => stage === 3 ? ultrasound(3, t) * 1.3 - 0.55 : ultrasound(stage, t) * 0.85 : kind === "biosignal" ? (t) => biosignal(filters, t) * 0.8
      : (t, ago) => {
        // The tilt as it was that long ago, from what was written down each frame.
        const when = model.clock - ago; let low = 0, high = past.length - 1;
        if (high < 0 || when <= past[0][0]) return 0;
        while (high - low > 1) { const mid = (low + high) >> 1; if (past[mid][0] <= when) low = mid; else high = mid; }
        const [t0, a] = past[low], [t1, b] = past[high], share = t1 > t0 ? clamp((when - t0) / (t1 - t0)) : 1;
        return Math.tanh((a + (b - a) * share) * 2.4);
      };
    let clock = 0, shown = () => 0;
    const wake = loop(canvas, (time, dt) => {
      const sheet = fit(canvas);
      if (!sheet) return;
      const { g, width: w, height: h } = sheet, c = look.colors, narrow = w < 700, head = w * (narrow ? 0.74 : 0.8), per = head / (narrow ? 2.2 : 4.4);
      if (still.matches) clock = 2.6; else clock += dt * (now.kind === "balance" ? 1 : 0.62);
      if (now.kind === "balance") {
        model.advance(still.matches ? 0 : time, now.controller, false);
        model.clock = (model.clock || 0) + dt; past.push([model.clock, model.tilt]); if (past.length > 900) past.splice(0, 200);
      }
      const turnOver = still.matches ? 1 : smooth(now.since += dt, 0, 0.55), before = now.before, high = h * 0.42;
      const y = (x) => { const ago = (head - x) / per, t = 60 + clock - ago, v = shown(t, ago); return h / 2 - high * clamp(turnOver < 1 && before ? before(t, ago) * (1 - turnOver) + v * turnOver : v, -1.1, 1.1); };
      line(g, 0, head, 1, y, css(c.focus), narrow ? 2.5 : 3);
      g.beginPath(); g.moveTo(head, h / 2); g.lineTo(w, h / 2); g.strokeStyle = css(c.line); g.lineWidth = 1; g.stroke();
      if (now.kind === "balance") {
        // The vehicle itself, beside the trace of its tilt.
        const x = (head + w) / 2, foot = h * 0.86, wheel = h * 0.09, rod = h * 0.5, lean = model.tilt, tx = x + Math.sin(lean) * rod, ty = foot - wheel - Math.cos(lean) * rod;
        g.clearRect(head + 12, 0, w, h);
        g.beginPath(); g.moveTo(head + 20, foot); g.lineTo(w, foot); g.strokeStyle = css(c.line); g.lineWidth = 2; g.stroke();
        g.beginPath(); g.moveTo(x, foot - wheel); g.lineTo(tx, ty); g.strokeStyle = css(c.ink); g.lineWidth = Math.max(5, h * 0.022); g.stroke();
        g.beginPath(); g.arc(x, foot - wheel, wheel, 0, TAU); g.fillStyle = css(c.canvas); g.fill(); g.lineWidth = 3; g.stroke();
        g.beginPath(); g.arc(tx, ty, wheel * 0.62, 0, TAU); g.fillStyle = css(c.ink); g.fill();
      }
      g.beginPath(); g.arc(head, y(head), narrow ? 5 : 7, 0, TAU); g.fillStyle = css(c.focus); g.fill();
    });
    function show(change) {
      now.before = now.kind ? shown : null; now.since = 0; Object.assign(now, change);
      shown = read(now.kind, now.stage, new Set(now.filters)); wake();
    }
    return { canvas, now, show, push: () => { model.push(); wake(); }, stand: () => model.stand() };
  }

  // ---------- Once round the circle, and the circle unrolls into a sine. The point can be turned by hand.
  function circle(node, label) {
    const canvas = el("canvas", { role: "img", "aria-label": label });
    let angle = 0.9, speed = 0.9, held = false, history = [];
    const middle = () => { const w = canvas.clientWidth, h = canvas.clientHeight, r = Math.min(h * 0.38, w * 0.15), side = parseFloat(getComputedStyle(document.querySelector("section")).paddingLeft) || 20; return { w, h, r, x: side + r + 4, y: h / 2 }; };
    const wake = loop(canvas, (time, dt) => {
      const sheet = fit(canvas);
      if (!sheet) return;
      const { g } = sheet, c = look.colors, { w, r, x, y } = middle(), begin = x + r * 1.55, px = x + r * Math.cos(angle), py = y - r * Math.sin(angle), per = r * 1.1;
      if (!still.matches) { if (!held) { speed += (0.9 - speed) * (1 - Math.exp(-dt * 0.8)); angle += speed * dt; } history.push([time, angle]); history = history.filter(([t]) => time - t < (w - begin) / 90 + 1); }
      g.beginPath(); g.arc(x, y, r, 0, TAU); g.moveTo(x - r, y); g.lineTo(w, y); g.strokeStyle = css(c.line); g.lineWidth = 1.5; g.stroke();
      g.beginPath(); g.moveTo(x, y); g.lineTo(px, py); g.strokeStyle = css(c.ink); g.lineWidth = 2; g.stroke();
      g.beginPath(); g.moveTo(px, py); g.lineTo(begin, py); g.setLineDash([3, 6]); g.strokeStyle = css(c.muted); g.lineWidth = 1.2; g.stroke(); g.setLineDash([]);
      g.beginPath();
      if (still.matches || history.length < 2) for (let s = begin; s <= w; s += 3) g.lineTo(s, y - r * Math.sin(angle - (s - begin) / per));
      else {
        for (let i = history.length - 1; i >= 0; i--) { const [t, a] = history[i], [t2, a2] = history[Math.min(i + 1, history.length - 1)], parts = Math.ceil((t2 - t) * 90 / 4) || 1; for (let k = 1; k <= parts; k++) g.lineTo(begin + (time - t2 + (t2 - t) * k / parts) * 90, y - r * Math.sin(a2 + (a - a2) * k / parts)); }
        // Before it has been drawn for long enough, the rest is what steady turning would have left.
        const [t0, a0] = history[0]; for (let s = begin + (time - t0) * 90; s <= w + 3; s += 3) g.lineTo(s, y - r * Math.sin(a0 - (s - begin - (time - t0) * 90) / 100));
      }
      g.strokeStyle = css(c.focus); g.lineWidth = 4; g.stroke();
      g.beginPath(); g.arc(px, py, held ? 12 : 9, 0, TAU); g.fillStyle = css(c.focus); g.fill();
    });
    const turn = (e) => { const b = canvas.getBoundingClientRect(), m = middle(), to = Math.atan2(m.y - (e.clientY - b.top), e.clientX - b.left - m.x); let by = (to - angle) % TAU; if (by > Math.PI) by -= TAU; if (by < -Math.PI) by += TAU; angle += by; speed = clamp(by * 60, -9, 9); wake(); };
    node.addEventListener("pointerdown", (e) => { const b = canvas.getBoundingClientRect(), m = middle(); if (Math.hypot(e.clientX - b.left - m.x, e.clientY - b.top - m.y) > m.r * 1.6) return; e.preventDefault(); held = true; node.setPointerCapture(e.pointerId); turn(e); });
    node.addEventListener("pointermove", (e) => { if (held) turn(e); });
    for (const end of ["pointerup", "pointercancel"]) node.addEventListener(end, () => { held = false; });
    // A finger that starts on the circle turns it; anywhere else it scrolls the page.
    node.addEventListener("touchmove", (e) => { if (held) e.preventDefault(); }, { passive: false });
    node.append(canvas);
  }

  // The chat while it works: the same noise and the same clean line, small.
  function voice(state) {
    const canvas = el("canvas", { "aria-hidden": "true" });
    let clean = 0;
    loop(canvas, (time, dt) => {
      const sheet = fit(canvas);
      if (!sheet) return;
      const { g, width: w, height: h } = sheet; clean += ((state.clean ? 1 : 0) - clean) * (1 - Math.exp(-dt * 4));
      line(g, 0, w, 1, (x) => { const u = x - time * 46, rim = Math.sin(x / w * Math.PI); return h / 2 - rim * h * 0.4 * (Math.sin(u / 7) * clean + rough(u / 2.4) * (1 - clean)); }, css(look.colors.focus), 2);
    });
    return canvas;
  }
  return { filter, unfolding, instrument, circle, voice };
})();
