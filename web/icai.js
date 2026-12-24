"use strict";
/* The ICAI projects: one long photograph of the bench that the scroll moves along, the course with its vehicle, and the shelves.
   What moves on top is worked out live, with the same code as in the 3D lab. */
AJ.icai = (() => {
  const { el, look, still, clamp, smooth, loop, fit, tabs, photo, dive } = AJ, { near, layers, picture, sprite, glass, LIST: P } = photo, S = window.ROOMS.lab.stops, mix = (a, b, t) => a + (b - a) * t;
  const stop = (label) => S.find((s) => s.label === label), chip = (text, run, on) => { const b = el("button", { class: "tab", type: "button", text, "aria-pressed": on == null ? null : String(on), onclick: () => run(b) }); return b; }, write = (node, text) => { if (node.textContent !== text) node.textContent = text; };
  const state = () => el("p", { class: "state", "aria-live": "polite" });
  const words = (s, ...controls) => el("article", { class: "stop" }, el("div", null, el("h3", { text: s.title }), controls), el("div", null, s.text.map((t) => el("p", { text: t }))), el("div", null, s.use ? el("p", { class: "muted" }, el("b", { text: "Where it’s used: " }), s.use) : null, dive.button(s.dive)));

  // ---------- The bench. Everything on it is placed in metres; M is how many pixels a metre is laid out with.
  function bench() {
    const B = P.bench, M = 640, strip = el("div", { class: "strip" }), view = el("div", { class: "view" }, strip), lay = (node, x, y, w, h) => { Object.assign(node.style, { left: x * M + "px", top: y * M + "px", width: w * M + "px", height: h * M + "px" }); return node; }, px = (corners) => corners.map(([x, y]) => [x * M, y * M]); lay(strip, 0, 0, B.w, B.h);
    const parts = []; layers(strip, (scheme) => el("div", { class: "plate" }, Array.from({ length: Math.round(B.w / B.cut) }, (_, i) => lay(el("img", { alt: i ? "" : "The bench in the lab: an oscilloscope with a robotic hand, an ultrasound sensor, an old terminal with a departures board, and a microwave wired to a circuit board.", decoding: "async", src: `photos/bench-${i}-${scheme}.avif` }), i * B.cut, 0, B.cut + 0.002, B.h))), async (scheme) => { for (const put of await Promise.all(parts.map((s) => s.light(scheme)))) put(); });
    const live = el("div", { class: "live" }), screen = (w, h, spot, canvas) => { const s = glass(w, h, canvas); s.lay(px(B.spots[spot])); live.append(s.node); return s; }, part = (name, spec = B.moves[name]) => { const s = sprite(name, spec); parts.push(s); live.append(lay(s.node, Array.isArray(spec.x) ? spec.x[0] : spec.x, spec.y, spec.w, spec.h)); return s; };
    const sig = Bench.muscle(), ping = Bench.echo(), oven = Bench.oven(); oven.left = 90;
    const hand = part("hand"), scope = screen(720, 520, "scope"), mini = screen(640, 300, "mini"), box = part("box", B.box), arcs = el("canvas", { class: "arcs", width: 960, height: 400, "aria-hidden": "true" }), crt = screen(640, 480, "tube"), trip = Flights.show(crt), door = part("door"), spin = part("spin"), digits = screen(512, 150, "digits"), oled = screen(512, 150, "oled");
    screen(trip.flap.width, trip.flap.height, "board", trip.flap); live.insertBefore(lay(arcs, B.spots.path[0][0] - 0.04, B.spots.path[0][1] - 0.165, 0.8, 0.3333), box.node); strip.append(live); box.node.classList.add("grab"); door.node.classList.add("press"); spin.node.style.pointerEvents = "none";

    // The words and the buttons of the four projects, in the order they stand on the bench.
    const s1 = state(), s2 = state(), s3 = state(), s4 = state(), tell1 = () => write(s1, sig.say()); tell1();
    const noises = ["movement", "mains hum", "interference"].map((n, i) => chip("Remove " + n, (b) => { sig.clean[i] = !sig.clean[i]; b.setAttribute("aria-pressed", String(sig.clean[i])); tell1(); wake(); }, false));
    const range = el("input", { type: "range", min: 0, max: 100, value: 55, "aria-label": "Move the box", oninput: () => { ping.far = range.value / 100; wake(); } });
    const city = (label, key) => el("label", null, el("span", { text: label }), Object.assign(el("select", { onchange: (e) => { trip.ask({ [key]: e.target.value }); from.value = trip.S.a; to.value = trip.S.b; wake(); } }, Flights.codes.map((c) => el("option", { value: c, text: Flights.CITY[c] }))), { value: trip.S[key] })), fromBox = city("From", "a"), toBox = city("To", "b"), from = fromBox.lastChild, to = toBox.lastChild;
    const start = chip("Start", () => { oven.start(); wake(); }), swing = chip("Open the door", () => { oven.door(); wake(); }); door.node.addEventListener("click", () => { oven.door(); wake(); });
    const LIST = [["Muscle signal", [1.36, 1.2], 0.9, [el("div", { class: "tabs" }, noises), s1]], ["Ultrasound", [2.76, 1.19], 1, [range, s2]], ["Flight search", [3.92, 1.19], 1.24, [el("div", { class: "tabs pick" }, fromBox, toBox, tabs([{ id: "price", title: "Cheapest" }, { id: "time", title: "Earliest" }], "price", (by) => trip.ask({ by }), "Order")), s3]], ["Microwave", [5.16, 1.17], 1.02, [el("div", { class: "tabs" }, chip("+1 min", () => { oven.min(); wake(); }), chip("+10 s", () => { oven.ten(); wake(); }), start, swing), s4]]];
    const arts = LIST.map(([label, , , controls]) => words(stop(label), ...controls)), node = el("div", { class: "bench" }, view, el("div", { class: "stops" }, arts));

    // The camera: the whole bench first, then close to each project as its words arrive.
    let pos = 0, first = true;
    function aim(dt) {
      const vw = view.clientWidth, vh = view.clientHeight, { top, bottom: low } = view.getBoundingClientRect(), room = Math.max(160, innerHeight - low), goal = arts.reduce((n, a, i) => n + (i ? smooth((low + room * 0.92 - a.getBoundingClientRect().top) / (room * 0.8)) : smooth(1 - top / (innerHeight * 0.5))), 0);
      pos = first || still.matches ? (still.matches ? Math.round(goal) : goal) : pos + (goal - pos) * (1 - Math.exp(-dt * 11)); first = false;
      const all = Math.max(vw / B.w, vh / B.h), shot = (i) => (i ? [...LIST[i - 1][1], Math.max(all, Math.min(vh / 0.92, vw / LIST[i - 1][2]))] : [B.w / 2, B.h / 2, all]), i = Math.min(3, Math.floor(pos)), f = pos - i, a = shot(i), b = shot(i + 1), m = mix(a[2], b[2], f) * (i ? 1 - 0.13 * Math.sin(Math.PI * clamp(f)) : 1), hold = (v, half, size) => clamp(v, half, Math.max(half, size - half));
      const k = Math.max(m, all), x = hold(mix(a[0], b[0], f), vw / 2 / k, B.w), y = hold(mix(a[1], b[1], f), vh / 2 / k, B.h); strip.style.transform = `translate3d(${vw / 2 - x * k}px,${vh / 2 - y * k}px,0) scale(${k / M})`;
    }
    const on = (i) => pos < 0.6 || Math.abs(pos - i - 1) < 0.96; let beat = 0, clock = 0, shown = ""; const fill = () => { for (let i = 0; i < 80; i++) sig.step(i / 20, 0.05); }; fill(); // shown: with less motion, the signal only changes when a button changes it
    const wake = loop(view, (t, dt) => {
      aim(dt); clock += dt; beat += dt; const paint = still.matches || beat > 1 / 40; if (paint) beat = 0;
      if (on(0)) { if (!still.matches) sig.step(clock, dt); else if (shown !== (shown = sig.clean.join())) fill(); if (paint) sig.draw(scope.g, scope.w, scope.h); hand.show(sig.grip * 11); }
      if (on(1)) {
        ping.step(clock, still.matches ? 9 : dt); const i = Math.round(ping.now * (B.box.n - 1)); box.show(i); box.node.style.left = B.box.x[i] * M + "px"; write(s2, ping.say()); range.style.setProperty("--at", ping.now * 100 + "%");
        if (paint) { if (still.matches) ping.p = ping.trip * 2 + 0.2; ping.draw(mini.g, mini.w, mini.h); if (still.matches) ping.p = ping.trip * 1.6; const g = arcs.getContext("2d"), k = 1200; g.clearRect(0, 0, 960, 400); g.lineCap = "round"; for (const { back, go } of ping.pulses()) { const x = (0.04 + (back ? ping.gap * (1 - go) : ping.gap * go)) * k, r = 60 + go * 44; for (const [w, a] of [[26, 0.1], [12, 0.26], [4, 0.8]]) { g.strokeStyle = back ? `rgba(255,118,52,${a * (1 - go) ** 0.7})` : `rgba(205,228,255,${a * (1 - go) ** 0.7})`; g.lineWidth = w; g.beginPath(); back ? g.arc(x + r, 198, r, Math.PI - 0.85, Math.PI + 0.85) : g.arc(x - r, 198, r, -0.85, 0.85); g.stroke(); } } }
      }
      if (on(2)) { trip.step(still.matches ? 9 : dt, Math.abs(pos - 3) < 0.6); if (still.matches) for (let i = 0; i < 90; i++) trip.draw(0.1); else trip.draw(dt); from.value = trip.S.a; to.value = trip.S.b; write(s3, trip.say()); }
      if (on(3)) { oven.step(still.matches ? 0.5 : dt); if (oven.draw(digits.g, 512, 150, clock)) { oled.g.drawImage(digits.node, 0, 0); } const shut = oven.swing < 0.05, heat = oven.on && shut; door.show(oven.swing / 1.72 * 11); door.node.style.opacity = 1; spin.node.style.opacity = heat ? 1 : 0; if (heat) spin.show(oven.spin / (Math.PI * 2) * 36 % 36); write(s4, oven.say()); write(start, oven.on ? "Stop" : "Start"); start.disabled = !oven.left || oven.open; write(swing, oven.open ? "Close the door" : "Open the door"); }
    });
    addEventListener("scroll", () => { if (still.matches) wake(); }, { passive: true });
    // The box can be pushed along by hand.
    let held = null; box.node.addEventListener("pointerdown", (e) => { held = { x: e.clientX, far: ping.far }; box.node.setPointerCapture(e.pointerId); e.preventDefault(); }); box.node.addEventListener("pointermove", (e) => { if (!held) return; const m = strip.getBoundingClientRect().width / B.w; ping.far = clamp(held.far + (e.clientX - held.x) / m / 0.62); range.value = ping.far * 100; }); for (const e of ["pointerup", "pointercancel"]) box.node.addEventListener(e, () => { held = null; });
    return node;
  }

  // ---------- The course. The vehicle is worked out live and drawn from pictures of it, one for each heading and lean.
  function course() {
    const K = P.course, s = stop("Self-driving vehicle"), car = Vehicle.model(), meter = Vehicle.meter(car), X = 0.5, Z = 3.62, pic = picture("course", "The race course on a table in the lab, with a screen beside it"), tv = glass(720, 420), over = el("canvas", { class: "over", "aria-hidden": "true" }), pan = el("div", { class: "pan" }, pic.box, tv.node, over), frame = el("div", { class: "course" }, pan), sheets = {};
    near(frame, () => look.onChange(() => { for (const kind of ["up", "down"]) { const mine = look.scheme; photo.bitmap(`photos/car-${kind}-${mine}.avif`).then((b) => { if (mine === look.scheme) { sheets[kind]?.close?.(); sheets[kind] = b; wake(); } }).catch(() => {}); } }));
    const sub = (a, b) => a.map((v, i) => v - b[i]), dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], unit = (a) => a.map((v) => v / Math.hypot(...a)), F = unit(sub(K.to, K.eye)), R = unit([-F[2], 0, F[0]]), U = [R[1] * F[2] - R[2] * F[1], R[2] * F[0] - R[0] * F[2], R[0] * F[1] - R[1] * F[0]], tan = Math.tan(K.fov / 2), up = Math.asin(-F[1]);
    let w = 0, h = 0, walls = [], inside = null, shot = null, from = ""; const { TOP, H, T } = Vehicle.WALL, spot = (x, y, z) => { const d = sub([x, y, z], K.eye), q = dot(d, F); return [(0.5 + dot(d, R) / q / tan / 3.2) * w, (0.5 - dot(d, U) / q / tan / 2) * h, q]; }, mid = spot(X, 0.0541, Z)[2];
    function measure() { w = pan.clientWidth; h = pan.clientHeight; tv.lay(K.tv.map(([x, y]) => [x * w, y * h])); inside = new Path2D(); for (const l of Vehicle.walls) { l.forEach((v, i) => inside[i ? "lineTo" : "moveTo"](...spot(X + v[0], TOP + 0.032, Z + v[1]).slice(0, 2))); inside.closePath(); } walls = Vehicle.walls.flatMap((l) => l.map((p, i) => { const q = l[(i + 1) % l.length], e = [q[0] - p[0], q[1] - p[1]], n = Math.hypot(...e) / T, side = (x, z) => Math.sign(e[0] * (z - p[1]) - e[1] * (x - p[0])), mine = side(K.eye[0] - X, K.eye[2] - Z), at = (u, o, y) => spot(X + p[0] + e[0] * u - e[1] / n * mine * o, y, Z + p[1] + e[1] * u + e[0] / n * mine * o); return { side, mine, line: [at(-0.1, 1, TOP), at(1.1, 1, TOP), at(1.1, -1, TOP + H), at(-0.1, -1, TOP + H)] }; })); }
    // A beam of light, drawn once.
    const beam = el("canvas", { width: 256, height: 64 }), bg = beam.getContext("2d"), dots = bg.createImageData(256, 64); for (let i = 0; i < 256 * 64; i++) dots.data.set([255, 124, 56, 255 * Vehicle.ray((i % 256) / 256, Math.floor(i / 256) / 64)], i * 4); bg.putImageData(dots, 0, 0);
    new ResizeObserver(() => { measure(); wake(); }).observe(pan);

    const say = state(), keys = new Set(), steer = () => { const k = (...n) => (n.some((v) => keys.has(v)) ? 1 : 0); car.gas = k("ArrowUp", "KeyW", "up") - k("ArrowDown", "KeyS", "down"); car.wheel = k("ArrowRight", "KeyD", "right") - k("ArrowLeft", "KeyA", "left"); }; let caught = 9, seen = false;
    const key = (name, label) => { const b = el("button", { type: "button", class: "key " + name, "aria-label": label }); b.addEventListener("pointerdown", (e) => { e.preventDefault(); b.setPointerCapture(e.pointerId); keys.add(name); steer(); }); for (const e of ["pointerup", "pointercancel", "lostpointercapture"]) b.addEventListener(e, () => { keys.delete(name); steer(); }); return b; }, pad = el("div", { class: "pad", hidden: "" }, key("up", "Forward"), key("left", "Left"), key("down", "Back"), key("right", "Right"));
    const who = tabs([{ id: "self", title: "On its own" }, { id: "you", title: "You drive" }], "self", (id) => { car.drive = id === "you"; car.gas = car.wheel = 0; keys.clear(); car.best = 0; pad.hidden = !car.drive; caught = 9; wake(); }, "Who drives"), mode = tabs([{ id: "pid", title: "PID" }, { id: "deadbeat", title: "Dead-beat" }, { id: "off", title: "Off" }], "pid", (id) => { car.mode_(id); caught = 9; wake(); }, "Controller"), push = chip("Push it", () => { car.shove(Math.random() < 0.5 ? -1 : 1); caught = 0; wake(); });
    for (const kind of ["keydown", "keyup"]) addEventListener(kind, (e) => { if (!car.drive || !seen || e.metaKey || e.ctrlKey || /INPUT|SELECT|TEXTAREA/.test(e.target.tagName) || !/^(Arrow|Key[WASD]$)/.test(e.code)) return; e.preventDefault(); kind === "keydown" ? keys.add(e.code) : keys.delete(e.code); steer(); });
    new IntersectionObserver((l) => { seen = l.at(-1).isIntersecting; }, { threshold: 0.4 }).observe(frame);

    let beat = 0, px = 0.5;
    const wake = loop(frame, (t, dt) => {
      if (!w) return; car.step(still.matches ? 0.05 : dt); caught += dt; beat += dt; if (beat > 1 / 32 || still.matches) { meter(beat, tv.g, tv.w, tv.h); beat = 0; }
      const f = fit(over); if (!f) return; const { g } = f, x = X + car.x, z = Z + car.z, p = spot(x, 0.0541, z), k = w / 2224 * mid / p[2], turn = Math.atan2(x - K.eye[0], K.eye[2] - z), th = car.th - turn;
      if (w > frame.clientWidth + 2) { px += (p[0] / w - px) * (1 - Math.exp(-dt * 4)); pan.style.transform = `translate3d(${clamp(frame.clientWidth / 2 - px * w, frame.clientWidth - w, 0)}px,-50%,0)`; } else pan.style.transform = "translate3d(0,-50%,0)";
      const own = pic.image?.currentSrc; if (own && own !== from) { from = own; photo.bitmap(own).then((b) => { if (from === own) { shot?.close?.(); shot = b; } }).catch(() => {}); }
      const edge = [p[0], p[1], p[0], p[1]], reach = (a, b) => { edge[0] = Math.min(edge[0], a); edge[1] = Math.min(edge[1], b); edge[2] = Math.max(edge[2], a); edge[3] = Math.max(edge[3], b); };
      // What its sensors feel: a fan of light from the vehicle to the wall.
      g.save(); g.clip(inside, "evenodd"); if (car.mode !== "off" && Math.abs(car.a) < 0.8) Vehicle.BEAMS.forEach((b, i) => {
        const a = car.th + b, c = Math.cos(a), n = Math.sin(a), d = car.feel[i], half = (0.035 + (d - 0.045) * 0.16) / 2, at = (r, q) => spot(x + c * r - n * half * q, TOP + 0.032, z + n * r + c * half * q); if (d < 0.065) return;
        const A = at(0.045, 0), B = at(d, 0), S = at(d, 1), V = at(d, -1); reach(S[0], S[1]); reach(V[0], V[1]);
        g.save(); g.globalAlpha = car.drive ? 0.3 : 0.85; g.transform((B[0] - A[0]) / 256, (B[1] - A[1]) / 256, (S[0] - V[0]) / 64, (S[1] - V[1]) / 64, A[0] - (S[0] - V[0]) / 2, A[1] - (S[1] - V[1]) / 2); g.drawImage(beam, 0, 0); g.restore(); }); g.restore();
      const kind = Math.abs(car.a) > 0.42 ? "down" : "up", C = K[kind], im = sheets[kind]; if (im && C) {
        const li = C.leans.reduce((n, v, i) => (Math.abs(v - car.a) < Math.abs(C.leans[n] - car.a) ? i : n), 0), da = kind === "up" ? car.a - C.leans[li] : 0, hi = ((Math.round(th / (Math.PI * 2) * C.n) % C.n) + C.n) % C.n, i = li * C.n + hi, r = k / C.scale;
        g.save(); g.transform(1, 0, -da * Math.cos(th) / Math.cos(up), 1 - Math.tan(up) * da * Math.sin(th), p[0], p[1]); g.drawImage(im, i % C.row * C.w, Math.floor(i / C.row) * C.h, C.w, C.h, -C.w / 2 * r, -C.foot * r, C.w * r, C.h * r); g.restore();
        reach(p[0] - C.w / 2 * r, p[1] - C.foot * r); reach(p[0] + C.w / 2 * r, p[1] + (C.h - C.foot) * r);
      }
      // The walls between you and the vehicle go back on top.
      if (shot) { const x0 = Math.max(0, edge[0]), y0 = Math.max(0, edge[1]), dx = Math.min(w, edge[2]) - x0, dy = Math.min(h, edge[3]) - y0, u = shot.width / w; if (dx > 0 && dy > 0) {
        g.save(); g.beginPath(); for (const q of walls) if (q.side(car.x, car.z) !== q.mine) { q.line.forEach((v, n) => (n ? g.lineTo(v[0], v[1]) : g.moveTo(v[0], v[1]))); g.closePath(); } g.clip(); g.drawImage(shot, x0 * u, y0 * u, dx * u, dy * u, x0, y0, dx, dy); g.restore(); }
      }
      write(say, Vehicle.say(car, caught));
    });
    frame.append(pad); return el("div", { class: "ride" }, frame, words(s, el("div", { class: "tabs" }, who, mode, push), say));
  }

  // From a book to the project it belongs to. The numbers are the stops of the 3D lab.
  function onward(link) {
    if (!link) return null; if (link === "thesis") return chip("Go to the thesis", () => AJ.go(AJ.chapters.indexOf("thesis")));
    return chip("See the project", () => { const ride = document.querySelector(".ride"), art = document.querySelectorAll(".stops .stop")[{ 1: 0, 2: 1, 5: 2, 4: 3 }[link]], y = (link === 3 ? ride.getBoundingClientRect().top - 64 : art.getBoundingClientRect().top - document.querySelector(".view").offsetHeight + 8) + scrollY; scrollTo({ top: y, behavior: still.matches ? "auto" : "smooth" }); });
  }

  // ---------- Shelves: press a book to take it out.
  function shelf(name, list, alt, hint) {
    const pic = picture(name, alt), say = el("div", { class: "taken", "aria-live": "polite" }, hint ? el("p", { class: "muted", text: hint }) : null); let out = null;
    const pull = el("div", { class: "pulled", hidden: "" }), take = (i) => { const b = list[i], [x0, y0, x1, y1] = b.at, bw = x1 - x0, bh = y1 - y0; buttons.forEach((o, k) => { o.tabIndex = k === i ? 0 : -1; }); out = i; Object.assign(pull.style, { left: x0 * 100 + "%", top: y0 * 100 + "%", width: bw * 100 + "%", height: bh * 100 + "%", backgroundImage: `url("${pic.image?.currentSrc || pic.image?.src || ""}")`, backgroundSize: 100 / bw + "% " + 100 / bh + "%", backgroundPosition: x0 / (1 - bw) * 100 + "% " + y0 / (1 - bh) * 100 + "%" }); pull.hidden = false; pull.getAnimations().forEach((a) => a.cancel()); if (!still.matches) pull.animate([{ transform: "none", filter: "none" }, {}], { duration: 380, easing: "cubic-bezier(.2,.8,.2,1)" }); say.replaceChildren(...[el("h4", { text: b.title }), el("p", { class: "muted", text: b.by || (b.year ? "Year " + b.year : "") }), b.about ? el("p", { text: b.about }) : null, onward(b.link)].filter((n) => n && n.textContent)); years.forEach((c) => c.setAttribute("aria-pressed", String(c.textContent === "Year " + b.year))); };
    const years = [1, 2, 3, 4].filter((y) => list.some((b) => b.year === y)).map((y) => chip("Year " + y, () => take(list.findIndex((b) => b.year === y)), false));
    look.onChange(() => { pull.hidden = true; });
    const buttons = list.map((b, i) => el("button", { class: "book", type: "button", tabindex: i ? -1 : 0, "aria-label": b.title, style: `left:${b.at[0] * 100}%;top:${b.at[1] * 100}%;width:${(b.at[2] - b.at[0]) * 100}%;height:${(b.at[3] - b.at[1]) * 100}%`, onclick: () => take(i), onkeydown: (e) => { const d = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (!d) return; e.preventDefault(); const n = (i + d + list.length) % list.length; take(n); buttons[n].focus({ preventScroll: true }); } }));
    pic.box.addEventListener("click", (e) => { if (e.target.closest(".book")) return; const r = pic.box.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top; let best = 34, at = -1; list.forEach((b, i) => { const d = Math.hypot(Math.max(b.at[0] * r.width - x, x - b.at[2] * r.width, 0), Math.max(b.at[1] * r.height - y, y - b.at[3] * r.height, 0)); if (d < best) { best = d; at = i; } }); if (at >= 0) take(at); });
    pic.box.classList.add("shelf"); pic.box.append(pull, ...buttons); return { box: pic.box, say, row: el("div", { class: "tabs" }, years, chip("Next book", () => take(out == null ? 0 : (out + 1) % list.length))) };
  }
  return { bench, course, shelf, chip, state, write };
})();
