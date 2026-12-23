"use strict";
/* Spruces, built branch by branch. The forest outside the bedroom is drawn with them, once, by forest.html. */
window.Trees = (() => {
  const { Shape, V, mat, clamp, mix, smooth } = W3, TAU = Math.PI * 2, dice = (q) => () => (q = (q * 16807) % 2147483647) / 2147483647;
  // One branch from above: a stem, twigs on both sides, and needles on every one of them.
  function needles(w = 1024, seed = 7) {
    const c = document.createElement("canvas"); c.width = w; c.height = w / 2; const g = c.getContext("2d"), r = dice(seed), k = w / 1024; g.scale(k, k); g.lineCap = "round";
    const line = (x, y, a, long, thick, young) => { // a twig: where, which way, how long
      const n = Math.max(3, Math.round(long / 2.1)); let px = x, py = y, b = a; g.strokeStyle = "#4a3524"; g.lineWidth = thick; g.beginPath(); g.moveTo(px, py); const at = []; for (let i = 0; i < n; i++) { b += (r() - 0.5) * 0.05; px += Math.cos(b) * long / n; py += Math.sin(b) * long / n; at.push([px, py, b]); g.lineTo(px, py); } g.stroke();
      at.forEach(([X, Y, B], i) => { const u = i / n; for (const s of [-1, 1]) { const l = (10 + r() * 8) * (1 - 0.35 * u), d = B + s * (0.45 + r() * 0.65), tip = u > 0.72 ? young : 0; g.strokeStyle = `hsl(${mix(112, 82, tip) + (r() - 0.5) * 30},${mix(15, 27, tip) + r() * 10}%,${mix(12, 26, tip) + r() * 16}%)`; g.lineWidth = 1.2 + r() * 0.7; g.beginPath(); g.moveTo(X, Y); g.lineTo(X + Math.cos(d) * l, Y + Math.sin(d) * l); g.stroke(); } }); return at; };
    line(6, 256, 0, 985, 7, 0.7); for (let x = 24; x < 985; x += 30 + r() * 14) for (const s of [-1, 1]) { const u = x / 1024, long = (208 * (1 - u ** 1.7) + 18) * (0.7 + r() * 0.36) * smooth(u, -0.04, 0.12), a = s * mix(1.02, 0.6, u) + (r() - 0.5) * 0.2, at = line(x, 256, a, long, 2.6, 0.9); for (let i = 7; i < at.length - 5; i += 11 + Math.floor(r() * 7)) for (const e of [-1, 1]) if (r() < 0.8) line(at[i][0], at[i][1], at[i][2] + e * (0.62 + r() * 0.3), (at.length - i) * 0.95 * (0.55 + r() * 0.4) + 8, 1.6, 0.8); }
    return c;
  }
  /* high: metres. bare: share of the trunk without branches. wide: length of the longest branch. fine: 1 all branches, 0.4 fewer and bigger ones. */
  function spruce({ seed = 1, high = 22, bare = 0.2, wide = 3.4, fine = 1, thick = 0.24 } = {}) {
    const r = dice(seed * 7919 + 11), wood = new Shape(), leaf = new Shape(), bark = mat("#6d5241", 0.95), lean = [(r() - 0.5) * 0.5, (r() - 0.5) * 0.5], trunk = (y) => { const u = y / high; return [lean[0] * u * u + 0.05 * Math.sin(u * 9 + seed), y, lean[1] * u * u + 0.05 * Math.sin(u * 7 + seed * 2)]; };
    const n = fine > 0.6 ? 16 : 7, girth = (u) => thick * (1 - u) ** 0.85 * (1 + 0.9 * Math.exp(-u * high / 0.35)) + 0.008; wood.tube(Array.from({ length: n + 1 }, (_, i) => trunk(high * (i / n) ** 1.25)), (t) => girth(t ** 1.25), bark, null, fine > 0.6 ? 12 : 6);
    // A branch: a strip that leaves the trunk, sinks, and lifts at its tip.
    function branch(y, a, long, rise, sink, roll, dark) {
      const o = trunk(y), d = [Math.cos(a), 0, Math.sin(a)], side = [-Math.sin(a), 0, Math.cos(a)], rows = fine > 0.6 ? 4 : 2, half = long * 0.21, s0 = leaf.n, cr = Math.cos(roll), sr = Math.sin(roll), at = (s) => rise * s - sink * s * s + sink * 0.62 * s ** 4;
      for (let i = 0; i <= rows; i++) { const s = i / rows, slope = (at(s + 0.02) - at(s - 0.02)) / 0.04, up = V.norm([-d[0] * slope, 1, -d[2] * slope]), across = V.add(V.mul(side, cr), V.mul(up, sr)), over = V.add(V.mul(up, cr), V.mul(side, -sr)); for (const e of [-1, 0, 1]) { const p = V.add(V.add(o, V.add(V.mul(d, s * long), [0, at(s) * long, 0])), V.add(V.mul(across, e * half), V.mul(over, -Math.abs(e) * half * 0.42))), t = mix(0.34, 1, smooth(s, 0, 0.75)) * dark; leaf.put(p, V.norm(V.add(V.add(over, V.mul(across, e * 0.55)), V.mul(d, 0.35))), { c: [t, t, t], k: [0.62, 0, 0] }, [s, 0.5 + e * 0.5]); } }
      leaf.grid(rows, 2, s0, false);
    }
    const from = bare * high; for (let y = from; y < high - 0.25;) { const u = (y - from) / (high - from), count = Math.round((6 + r() * 3) * (fine > 0.6 ? 1 : 0.8)), a0 = r() * TAU, long = wide * (1 - u) ** 0.82 * smooth(u, -0.12, 0.1) + 0.18; for (let i = 0; i < count; i++) { const l = long * (0.5 + r() * 0.62), a = a0 + (i + (r() - 0.5) * 0.5) / count * TAU, y1 = y + (r() - 0.5) * 0.3, dark = 0.72 + r() * 0.36; branch(y1, a, l, mix(-0.05, 0.75, u ** 1.6) + (r() - 0.5) * 0.16, mix(0.62, 0.15, u), (r() - 0.5) * 0.5, dark); if (fine > 0.8 && l > 0.7) branch(y1 - 0.05, a + (r() - 0.5) * 0.3, l * 0.82, mix(-0.2, 0.5, u), mix(0.7, 0.2, u), r() < 0.5 ? 1.05 : -1.05, dark * 0.8); } y += mix(0.44, 0.26, u) / fine ** 0.8 * (0.7 + r() * 0.6); }
    if (fine > 0.6) for (let i = 0; i < 16; i++) { const y = (0.08 + 0.9 * r()) * from + 0.4, a = r() * TAU, l = 0.35 + r() * 1.1, o = trunk(y); wood.tube([o, V.add(o, [Math.cos(a) * l * 0.6, -0.05 * l, Math.sin(a) * l * 0.6]), V.add(o, [Math.cos(a) * l, -0.22 * l, Math.sin(a) * l])], (t) => 0.014 * (1 - t) + 0.003, bark, null, 4); }
    return { wood, leaf };
  }
  void clamp; return { needles, spruce, dice };
})();
