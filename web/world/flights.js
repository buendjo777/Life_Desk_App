"use strict";
/* The flight search engine: an old terminal goes through the file line by line, and a departures board flips over what it found. Every flight here is invented. */
window.Flights = (() => {
  const CITY = { MAD: "Madrid", BSL: "Basel", BRU: "Brussels", LIS: "Lisbon", LON: "London", PAR: "Paris", BER: "Berlin", ROM: "Rome" }, KM = { MAD: [0, 0], BSL: [900, 780], BRU: [660, 1140], LIS: [-500, -190], LON: [290, 1230], PAR: [500, 930], BER: [1450, 1160], ROM: [1360, 160] }, codes = Object.keys(CITY);
  let q = 20261; const r = () => (q = (q * 16807) % 2147483647) / 2147483647, two = (n) => String(n).padStart(2, "0"), file = [];
  for (const a of codes) for (const b of codes) if (a !== b) for (let i = 0, n = 3 + Math.floor(r() * 3); i < n; i++) { const far = Math.hypot(KM[a][0] - KM[b][0], KM[a][1] - KM[b][1]), long = Math.round((38 + far / 12.5 + r() * 12) / 5) * 5, dep = Math.round((360 + r() * 930) / 5) * 5; file.push({ a, b, dep, long, code: "JB" + (100 + Math.floor(r() * 899)), price: Math.round(22 + far * 0.055 + r() * r() * 130) }); }
  for (let i = file.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [file[i], file[j]] = [file[j], file[i]]; }
  const clock = (m) => two(Math.floor(m / 60) % 24) + ":" + two(m % 60), took = (m) => Math.floor(m / 60) + "H" + two(m % 60), raw = (f) => `${f.a};${f.b};${clock(f.dep)};${took(f.long)};${f.code};${f.price}`;
  const search = (a, b, by) => file.filter((f) => f.a === a && f.b === b).sort((x, y) => (by === "price" ? x.price - y.price || x.dep - y.dep : x.dep - y.dep));

  // ---------- What the two screens show, without any 3D: the terminal goes through the file, and the board flips over what it found.
  function show(crt) { // crt: { g, w, h }, where the terminal is drawn
    const clamp = (v) => Math.min(1, Math.max(0, v)), S = { a: "MAD", b: "BSL", by: "price", t: 9, found: [], sent: 0, idle: 0 };
    // Every letter of the board is a flap that turns until it is the right one.
    const COLS = 21, ROWS = 6, CW = 56, CH = 96, PAD = 42, flap = document.createElement("canvas"); flap.width = COLS * CW + PAD * 2; flap.height = ROWS * CH + PAD * 2; const g = flap.getContext("2d"), SET = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:€>", now = Array.from({ length: ROWS * COLS }, () => ({ c: 0, go: 0, wait: 0 })); g.fillStyle = "#0d0e10"; g.fillRect(0, 0, flap.width, flap.height);
    const cell = (i, half) => { const x = PAD + (i % COLS) * CW, y = PAD + Math.floor(i / COLS) * CH, h = CH - 12, w = CW - 5; g.fillStyle = "#0d0e10"; g.fillRect(x, y, CW, CH); const s = g.createLinearGradient(0, y, 0, y + h); s.addColorStop(0, "#2b2e33"); s.addColorStop(0.49, "#202327"); s.addColorStop(0.51, "#2a2d32"); s.addColorStop(1, "#1b1d21"); g.fillStyle = s; g.save(); g.beginPath(); g.roundRect(x, y, w, h, 7); g.fill(); g.clip(); g.font = "600 66px 'Helvetica Neue',Arial,sans-serif"; g.textAlign = "center"; g.textBaseline = "middle"; g.fillStyle = i < COLS ? "#ff8a4c" : "#f1efe8"; g.fillText(SET[now[i].c], x + w / 2, y + h / 2 + 5); if (half) { g.fillStyle = "rgba(0,0,0,.5)"; g.fillRect(x, y, w, h * 0.3); } g.fillStyle = "#08090a"; g.fillRect(x, y + h / 2 - 1.5, w, 3); g.restore(); }; now.forEach((_, i) => cell(i));
    const write = (line, text, wait) => { for (let i = 0; i < COLS; i++) { const n = now[line * COLS + i], to = Math.max(0, SET.indexOf(text[i] || " ")); if (n.c === to && !n.go) continue; n.to = to; n.go = 4 + (i * 5 + line * 3) % 8; n.wait = wait + i * 0.012; } };
    const ask = (o = {}) => { Object.assign(S, o); if (S.a === S.b) S.b = codes.find((c) => c !== S.a); S.found = search(S.a, S.b, S.by); S.t = 0; S.sent = 0; S.idle = 0; write(0, `${CITY[S.a]} > ${CITY[S.b]}`.toUpperCase(), 0); for (let l = 1; l < ROWS; l++) write(l, "", l * 0.04); };
    const SCAN = 1.9; let drawn = -1;
    function tube() { // The terminal's screen.
      const { g: c, w, h } = crt, p = clamp(S.t / SCAN), n = Math.floor((p < 0.5 ? 2 * p * p : 1 - 2 * (1 - p) ** 2) * file.length); if (n === drawn && S.t > SCAN + 0.2) return false; drawn = n; c.fillStyle = "#0b0602"; c.fillRect(0, 0, w, h); c.font = "600 27px ui-monospace,Menlo,monospace"; const amber = (a) => `rgba(255,176,72,${a})`; c.fillStyle = amber(1); c.fillText(`$ ./flights ${S.a} ${S.b}`, 30, 52);
      if (p < 1) for (let k = 0; k < 11; k++) { const f = file[n - 8 + k]; if (!f) continue; const y = 96 + k * 33, yes = f.a === S.a && f.b === S.b; if (k === 8) { c.fillStyle = amber(0.9); c.fillRect(22, y - 25, w - 44, 33); c.fillStyle = "#140a02"; } else c.fillStyle = amber(yes ? 1 : k > 8 ? 0.22 : 0.42); c.fillText((yes ? "> " : "  ") + raw(f), 30, y); } else { S.found.slice(0, 6).forEach((f, i) => { c.fillStyle = amber(0.92); c.fillText("  " + raw(f), 30, 108 + i * 38); }); c.fillStyle = amber(0.6); c.fillText(`${file.length} lines read`, 30, 372); c.fillText(`${S.found.length} flights found`, 30, 408); c.fillStyle = amber(1); c.fillText("$ _", 30, 448); }
      c.fillStyle = "rgba(0,0,0,.16)"; for (let y = 0; y < h; y += 4) c.fillRect(0, y, w, 1.6); return true;
    }
    let beat = 0; const step = (dt, busy) => {
      S.t += dt; S.idle += dt; if (!busy && S.idle > 11) { const o = codes.filter((c) => c !== S.a); ask(S.b === "ROM" ? { a: codes[Math.floor(Math.random() * 5)], b: "BER" } : { b: o[(o.indexOf(S.b) + 1) % o.length] }); }
      // Each flight goes to the board as soon as it is found and sorted.
      if (S.t > SCAN && !S.sent) { S.sent = 1; for (let l = 1; l < ROWS; l++) { const f = S.found[l - 1]; if (f) write(l, `${clock(f.dep)} ${f.code} ${took(f.long)} ${("€" + f.price).padStart(4)}`, (l - 1) * 0.16); } }
    };
    // Draws what changed since last time: the terminal, the board.
    const draw = (dt) => { const read = tube(); beat += dt; if (beat < 0.034) return [read, false]; let any = false; now.forEach((n, i) => { if (!n.go) return; if ((n.wait -= beat) > 0) return; n.go--; n.c = n.go ? (n.to + SET.length - n.go) % SET.length : n.to; cell(i, n.go); any = true; }); beat = 0; return [read, any]; };
    const say = () => S.t < 1.9 ? "Reading the file, one line at a time…" : `${file.length} lines read, ${S.found.length} flights found. The timetable is invented.`;
    ask(); return { S, ask, step, draw, say, flap, lines: file.length, next: () => { const o = codes.filter((c) => c !== S.a); ask({ b: o[(o.indexOf(S.b) + 1) % o.length] }); } };
  }

  function build(world, add, M, X, paint, screen) {
    const { at, mul, mat, Shape } = W3, beige = mat("#cbc3af", 0.55), dim = mat("#a69f8d", 0.6);
    // ---------- The terminal, its keyboard and the disks the files came on.
    const crt = new Shape(), C = at(X - 0.31, 0, -0.2, 0, 0.16); crt.box(0.42, 0.36, 0.07, 0.022, beige, mul(C, at(0, 0.235, 0.02))).box(0.385, 0.325, 0.16, 0.03, beige, mul(C, at(0, 0.24, -0.08))).box(0.29, 0.24, 0.12, 0.035, beige, mul(C, at(0, 0.25, -0.2))).box(0.355, 0.275, 0.012, 0.016, M.black, mul(C, at(0, 0.25, 0.0525))).box(0.3, 0.035, 0.24, 0.012, dim, mul(C, at(0, 0.0175, -0.05))).box(0.16, 0.04, 0.14, 0.012, dim, mul(C, at(0, 0.045, -0.05)));
    for (let i = 0; i < 9; i++) crt.box(0.2, 0.004, 0.006, 0, M.dark, mul(C, at(0, 0.4035, -0.03 - i * 0.012))); crt.box(0.05, 0.012, 0.004, 0.002, M.dark, mul(C, at(0.15, 0.078, 0.056))).can(0.005, 0.006, 0.001, mat("#ff9b2e", 0.3, 0, 2.5), mul(C, at(-0.17, 0.08, 0.056, Math.PI / 2)), 10); add(crt);
    const K = mul(C, at(0, 0.012, 0.215, 0.07)), keys = new Shape(); keys.box(0.44, 0.022, 0.155, 0.007, beige, K); for (let y = 0; y < 5; y++) for (let x = 0; x < 15; x++) { if (y === 4 && x > 2 && x < 11) continue; keys.box(0.0225, 0.011, 0.0215, 0.003, y === 2 && x === 14 ? M.orange : x === 0 || x === 14 || y === 4 ? dim : mat("#e4ddcb", 0.5), mul(K, at((x - 7) * 0.0275, 0.0155 - y * 0.0004, (y - 2) * 0.0275)), 1); } keys.box(0.215, 0.011, 0.0215, 0.003, mat("#e4ddcb", 0.5), mul(K, at(-0.0135, 0.0138, 0.055)), 1); add(keys);
    const disks = new Shape(); [["#23262c", 0, 0.12], ["#31548c", 0.0045, -0.2], ["#23262c", 0.009, 0.35]].forEach(([c, y, a]) => { const T = at(X + 0.02, 0.0025 + y, 0.27, 0, a); disks.box(0.09, 0.0034, 0.094, 0.0012, mat(c, 0.45), T).box(0.05, 0.0038, 0.03, 0.0006, M.steel, mul(T, at(0.004, 0, -0.032))).box(0.07, 0.0037, 0.044, 0.0006, M.paper, mul(T, at(0, 0, 0.023))); }); add(disks);
    const crtS = screen(world, 640, 480); add(new Shape().quad(0.325, 0.244, M.black, mul(C, at(0, 0.25, 0.0592))), { map: crtS.pic, cast: false, glow: 1.7, screen: true }); const timetable = show(crtS), { flap } = timetable;
    const pic = world.picture(flap, true), B = at(X + 0.3, 0.222, -0.22, -0.05, -0.1), board = new Shape(); board.box(0.68, 0.378, 0.05, 0.012, M.dark, B); for (const s of [-1, 1]) board.box(0.03, 0.05, 0.13, 0.006, M.steel, at(X + 0.3 + s * 0.24, 0.022, -0.225 + s * 0.024, 0, -0.1)); add(board); add(new Shape().quad(0.65, 0.65 * flap.height / flap.width, mat("#ffffff", 0.42), mul(B, at(0, 0, 0.0256))), { map: pic, mapKind: 3, cast: false, screen: true });
    const frame = (dt, seen, busy) => { timetable.step(dt, busy); if (!seen) return; const [read, any] = timetable.draw(dt); if (read) crtS.pic.update(); if (any) pic.update(); };
    return { ...timetable, frame, CITY, codes };
  }
  return { build, show, search, file, codes, CITY };
})();
