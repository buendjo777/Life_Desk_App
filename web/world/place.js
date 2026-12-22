"use strict";
/* A place you can look around in: the camera, the stops, the panel beside each stop, and the deeper layer. */
window.Place = (opts) => {
  const { V, clamp, mix, smooth } = W3, root = document.documentElement, body = document.body, canvas = document.getElementById("view"), still = matchMedia("(prefers-reduced-motion: reduce)");
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); for (const [k, v] of Object.entries(props)) if (v != null) k === "text" ? n.textContent = v : k === "class" ? n.className = v : k.startsWith("on") ? n.addEventListener(k.slice(2), v) : n.setAttribute(k, v); n.append(...kids.filter(Boolean)); return n; };
  const world = W3.make(canvas, opts.engine); if (!world) { body.append(el("p", { text: "This page needs WebGL 2." })); return null; }
  let day = matchMedia("(prefers-color-scheme: light)").matches; const params = new URLSearchParams(location.search); if (params.has("light")) day = true; if (params.has("dark")) day = false;
  const place = { world, el, still, stop: 0, get day() { return day; }, time: 0 };
  const scene = opts.build(place), stops = scene.stops;
  const head = el("header", { id: "head" }, el("h1", { text: opts.title }), el("p", { text: opts.lead })), spots = el("div", { id: "spots" }), pane = el("section", { id: "pane", "aria-live": "polite" }), nav = el("nav", { id: "nav", "aria-label": opts.title }), dive = el("section", { id: "dive", role: "dialog", "aria-modal": "true" });
  const lamp = el("button", { id: "lamp", type: "button", "aria-label": "Turn the lights on or off", onclick: () => { day = !day; lights(); } }); lamp.innerHTML = '<svg viewBox="0 0 24 24"><path d="M9 18h6M10 21h4M12 3a6 6 0 0 1 3.6 10.800c-.5.400-.8 1-.8 1.700H9.200c0-.700-.3-1.300-.8-1.700A6 6 0 0 1 12 3z"/></svg>';
  body.append(head, spots, pane, nav, lamp, dive);
  const lights = () => root.toggleAttribute("data-light", day); lights(); let dayness = day ? 1 : 0;
  const labels = stops.map((s, i) => { const b = el("button", { type: "button", text: s.label, onclick: () => go(i + 1) }); spots.append(b); return b; });
  const tabs = [opts.home.label, ...stops.map((s) => s.label)].map((t, i) => { const b = el("button", { type: "button", text: t, onclick: () => go(i) }); nav.append(b); return b; });
  function go(i) {
    place.stop = i = (i + stops.length + 1) % (stops.length + 1); surface(); const s = stops[i - 1]; tabs.forEach((b, j) => b.setAttribute("aria-current", String(i === j))); if (nav.scrollWidth > nav.clientWidth) nav.scrollTo({ left: tabs[i].offsetLeft - nav.clientWidth / 2 + tabs[i].offsetWidth / 2, behavior: "smooth" });
    body.classList.toggle("at", i > 0); yaw = pitch = 0; if (!s) return;
    pane.replaceChildren(el("div", { class: "words" }, el("h2", { text: s.title }), ...s.text.map((t) => el("p", { text: t })), ...(s.controls ? s.controls(el) : []), ...(s.use ? [el("p", { class: "use" }, el("b", { text: "Where it's used: " }), s.use)] : [])), ...(s.dive ? [el("div", { class: "row" }, el("button", { class: "chip main", type: "button", text: "Dive into " + s.dive.name, onclick: () => deep(s) }))] : []));
  }
  // The deeper layer: the whole subject, as small things to play with.
  let minis = [];
  function deep(s) {
    const d = s.dive; minis = d.ideas.map((x) => { const c = el("canvas", { role: "img", "aria-label": x.title }), one = { c, x, v: 0.5, seen: false }; c.addEventListener("pointermove", (e) => { const b = c.getBoundingClientRect(); one.v = clamp((e.clientX - b.left) / b.width); }); return one; });
    dive.replaceChildren(el("button", { class: "chip up", type: "button", text: "Back to the " + opts.word, onclick: surface }), el("h2", { text: d.title }), el("p", { class: "lead", text: d.lead }), el("div", { class: "ideas" }, ...minis.map((m) => el("div", {}, m.c, el("h3", { text: m.x.title }), el("p", { text: m.x.text })))), el("div", { class: "also" }, el("h3", { text: d.also.title }), el("dl", {}, ...d.also.items.map(([a, b]) => el("div", {}, el("dt", { text: a }), el("dd", { text: b }))))));
    dive.setAttribute("aria-label", d.title); dive.scrollTop = 0; body.classList.add("deep"); [spots, pane, nav, head, lamp].forEach((n) => { n.inert = true; }); dive.firstChild.focus({ preventScroll: true });
  }
  function surface() { if (!body.classList.contains("deep")) return; body.classList.remove("deep"); [spots, pane, nav, head, lamp].forEach((n) => { n.inert = false; }); minis = []; pane.querySelector(".chip.main:last-child")?.focus({ preventScroll: true }); }
  // ---------- Moving: scroll or the arrows go from stop to stop, dragging looks around.
  let yaw = 0, pitch = 0, slide = 0, held = false, mx = 0, my = 0, down = null, sum = 0, wait = 0; const wide = () => innerWidth > 700;
  addEventListener("wheel", (e) => { if (body.classList.contains("deep") || e.target.closest?.("#pane") && pane.firstChild.scrollHeight > pane.firstChild.clientHeight + 2) return; e.preventDefault(); const now = performance.now(); if (now < wait) { sum = 0; return; } sum += e.deltaY * (e.deltaMode ? 16 : 1); if (Math.abs(sum) > 50) { const n = place.stop + Math.sign(sum); if (n >= 0 && n <= stops.length) go(n); sum = 0; wait = now + 850; } }, { passive: false });
  addEventListener("keydown", (e) => { if (e.key === "Escape") return body.classList.contains("deep") ? surface() : go(0); if (body.classList.contains("deep") || e.target.matches?.("input")) return; const d = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (d) { e.preventDefault(); go(place.stop + d); } });
  canvas.addEventListener("pointerdown", (e) => { canvas.setPointerCapture(e.pointerId); down = { x: e.clientX, y: e.clientY, sx: e.clientX, sy: e.clientY, grab: touch(e, "grab") }; });
  canvas.addEventListener("pointermove", (e) => { mx = e.clientX / innerWidth * 2 - 1; my = e.clientY / innerHeight * 2 - 1; if (!down) { canvas.style.cursor = touch(e) ? "pointer" : "grab"; return; } const dx = e.clientX - down.x, dy = e.clientY - down.y; down.x = e.clientX; down.y = e.clientY; if (down.grab) return down.grab.drag(dx / innerWidth, dy / innerHeight); if (!place.stop) held = true; if (!place.stop) slide = clamp(slide - dx / innerWidth * 1.7, -1, 1); else yaw = clamp(yaw - dx * 0.004, -0.7, 0.7); pitch = clamp(pitch + dy * 0.003, -0.12, 0.4); });
  const up = (e) => { if (!down) return; const moved = Math.hypot(e.clientX - down.sx, e.clientY - down.sy); if (moved < 6 && e.type === "pointerup") { const t = touch(e); if (t) t.tap(); } else if (!down.grab && place.stop && !wide() && Math.abs(e.clientX - down.sx) > innerWidth * 0.4) go(place.stop - Math.sign(e.clientX - down.sx)); down = null; }; canvas.addEventListener("pointerup", up); canvas.addEventListener("pointercancel", up);
  let cam = null, seen = null;
  function touch(e, kind = "tap") { if (!cam) return null; const d = world.ray(cam, e.clientX, e.clientY); let best = null, near = 1e9; const all = place.stop ? (stops[place.stop - 1].touch || []) : stops.map((s, i) => ({ box: s.box, tap: () => go(i + 1) })); for (const t of all) { const b = typeof t.box === "function" ? t.box() : t.box, h = W3.hit(cam.eye, d, b[0], b[1]); if (h !== null && h < near && (kind === "tap" ? t.tap : t.drag)) { near = h; best = t; } } return best; }
  // ---------- One frame.
  let now = { eye: [...opts.home.eye], to: [...opts.home.to], sx: 0, sy: 0 }, last = performance.now(), start = last;
  function aim(dt) {
    const s = stops[place.stop - 1], view = s ? s.view : opts.home, tall = innerHeight / innerWidth, px = still.matches ? 0 : mx, py = still.matches ? 0 : my; let eye = [...view.eye], to = [...view.to];
    if (!s && tall > 1 && !held && !still.matches) slide = -Math.cos(place.time * 0.22) * 0.92; if (!s) { const reach = tall > 1 ? opts.home.reach : opts.home.reach * 0.3; eye[0] += slide * reach; to[0] += slide * reach; if (tall > 1) eye = V.add(to, V.mul(V.sub(eye, to), 1.05)); } else if (tall > 1) { const [back, side] = s.phone || [1, 0], over = V.mul(V.norm(V.cross(V.sub(to, eye), [0, 1, 0])), side); to = V.add(to, over); eye = V.add(to, V.mul(V.sub(V.add(eye, over), to), Math.min(1.75, 0.95 + tall * 0.36) * back)); } // phone: [how much further back, how far to the right]
    let d = V.sub(eye, to); const r = V.len(d), a = Math.atan2(d[0], d[2]) + yaw + px * (s ? 0.07 : 0.05), h = clamp(Math.asin(d[1] / r) + pitch - py * 0.025, 0.02, 1.3); d = [Math.sin(a) * Math.cos(h) * r, Math.sin(h) * r, Math.cos(a) * Math.cos(h) * r]; if (body.classList.contains("deep")) d = V.mul(d, 0.8);
    const goal = { eye: V.add(to, d), to, sx: s && tall <= 1 ? 0.27 : 0, sy: s ? (tall > 1 ? 0.42 : 0.04) : tall > 1 ? -0.05 : opts.home.sy || 0 }, k = still.matches ? 1 : 1 - Math.exp(-dt * 3.6);
    now = { eye: V.mix(now.eye, goal.eye, k), to: V.mix(now.to, goal.to, k), sx: mix(now.sx, goal.sx, k), sy: mix(now.sy, goal.sy, k) }; cam = { ...now, fov: opts.fov || 0.72, far: opts.far || 30, near: 0.06 };
  }
  function frame(t) {
    const dt = Math.min(0.05, (t - last) / 1000); last = t; place.time += dt; if (!document.hidden) {
      dayness += ((day ? 1 : 0) - dayness) * (still.matches ? 1 : 1 - Math.exp(-dt * 5)); aim(dt); world.pace(t);
      const deepNow = body.classList.contains("deep"); if (!deepNow || t % 4 < 1) seen = world.draw(scene.frame(place.time, dt, dayness), cam, scene.light(dayness, place.time), { time: place.time });
      if (!place.stop) stops.forEach((s, i) => { const p = seen.spot(s.pin), b = labels[i], half = (b.half ||= b.offsetWidth / 2) + 8; b.style.transform = `translate(${clamp(p.x, half, innerWidth - half)}px,${p.y}px) translate(-50%,-50%)`; const off = p.x < 4 || p.x > innerWidth - 4; b.style.opacity = off ? 0 : 1; b.style.pointerEvents = off ? "none" : ""; });
      else labels.forEach((b) => { b.style.opacity = ""; b.style.pointerEvents = ""; });
      if (deepNow) for (const m of minis) { const w = m.c.clientWidth, h = m.c.clientHeight, r = m.c.getBoundingClientRect(); if (r.bottom < 0 || r.top > innerHeight) continue; const q = Math.min(devicePixelRatio || 1, 2); if (m.c.width !== Math.round(w * q)) { m.c.width = Math.round(w * q); m.c.height = Math.round(h * q); } const g = m.c.getContext("2d"); g.setTransform(q, 0, 0, q, 0, 0); g.clearRect(0, 0, w, h); g.lineCap = g.lineJoin = "round"; const st = getComputedStyle(root); m.x.draw(g, w, h, still.matches ? 2 : place.time, m.v, { ink: st.getPropertyValue("--ink"), muted: st.getPropertyValue("--muted"), focus: st.getPropertyValue("--focus"), line: st.getPropertyValue("--line") }); }
    }
    requestAnimationFrame(frame);
  }
  place.go = go; window.PLACE = place; go(0); if (params.has("stop")) { go(+params.get("stop")); now = { ...now, eye: stops[place.stop - 1].view.eye, to: stops[place.stop - 1].view.to }; } if (params.has("deep")) deep(stops[place.stop - 1]);
  requestAnimationFrame(frame); return place;
};
