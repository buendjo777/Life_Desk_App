"use strict";
/* The pictures of the page: photographs taken inside the 3D rooms, by day and by night (scripts/photos.mjs). Some play on a press, some turn with the scroll,
   and drawings can be laid over the screens in them. */
AJ.photo = (() => {
  const { el, look, still, clamp } = AJ, LIST = window.PHOTOS, away = (node, ms = 700) => setTimeout(() => node.remove(), ms);
  // Runs once, a little before something comes into view.
  const near = (node, run, margin = "110% 0px") => { const o = new IntersectionObserver((seen) => { if (seen.some((s) => s.isIntersecting)) { o.disconnect(); run(); } }, { rootMargin: margin }); o.observe(node); };

  // One layer for the day and one for the night. When the look changes, the other one loads first and then fades in.
  function layers(parent, make, cut) {
    let now = null, name = "";
    const turn = async () => { if (name === look.scheme) return; const mine = name = look.scheme, next = make(mine), old = now; parent.prepend(next); if (old) { parent.insertBefore(next, old.nextSibling); next.classList.add("late"); } now = next; await Promise.all([...next.querySelectorAll("img"), next].filter((n) => n.tagName === "IMG").map((im) => im.decode().catch(() => {}))); await cut?.(mine); if (name !== mine) return; next.classList.remove("late"); if (old) { if (cut) old.remove(); else away(old); } };
    near(parent, () => { let first = true; look.onChange(() => { turn(); first = false; }); });
    return { get now() { return now; }, again() { name = ""; turn(); } };
  }
  function picture(name, alt, sizes = "100vw") {
    const box = el("div", { class: "photo" }); let which = name;
    const l = layers(box, (s) => el("img", { alt, decoding: "async", sizes, srcset: `photos/${which}-s-${s}.avif 1000w, photos/${which}-${s}.avif 2000w`, src: `photos/${which}-${s}.avif` }));
    return { box, get image() { return l.now; }, show(other) { if (other === which) return; which = other; if (l.now) l.again(); } };
  }

  // A short film that lies over a photograph and stops where it should. marks: the moments it can stop at; told gets what the room says meanwhile.
  function clip(box, name, told) {
    const info = LIST.clips[name], marks = Object.fromEntries(info.marks), end = info.marks.at(-1)[1]; let v = null, key = "", stop = end, after = null, turn = 0;
    const say = (t) => { if (!told) return; let s = ""; for (const [a, b] of info.says) if (!a || t - 0.01 > a) s = b; told(s); };
    async function get() {
      const want = `photos/${name}-${look.scheme}.mp4`; if (v && key === want) { if (!v.isConnected) box.append(v); return v; }
      v?.remove(); key = want; const made = v = el("video", { playsinline: "", preload: "auto", tabindex: -1, "aria-hidden": "true" }); made.muted = true; box.classList.add("loading");
      const whole = async () => { made.src = URL.createObjectURL(await (await fetch(want)).blob()); }, ready = () => new Promise((ok) => { for (const e of ["loadeddata", "error"]) made.addEventListener(e, ok, { once: true }); setTimeout(ok, 1500); made.load(); }); // a phone may only load it once it plays
      if (window.IN_APP) await whole(); else made.src = want; await ready();
      if (!window.IN_APP && made.readyState > 1 && !(made.seekable.length && made.seekable.end(0) > end - 0.5)) { await whole().catch(() => {}); await ready(); } // a host that cannot send part of a file: take all of it
      box.classList.remove("loading"); if (v === made) box.append(made); return made;
    }
    const watch = () => { if (!v) return; say(v.currentTime); if (v.currentTime >= stop - 0.02 || v.ended) { v.pause(); const f = after; after = null; f?.(); } else turn = requestAnimationFrame(watch); };
    async function play(from, to = end, then = null, rate = 1) {
      cancelAnimationFrame(turn); const m = await get(); for (const o of box.querySelectorAll("video")) if (o !== m) o.remove(); stop = to; after = then;
      if (still.matches) { m.currentTime = to; say(to); then?.(); return; }
      if (from != null && Math.abs(m.currentTime - from) > 0.08) m.currentTime = from; m.playbackRate = rate; try { await m.play(); } catch {} watch();
    }
    look.onChange(() => { if (!v) return; cancelAnimationFrame(turn); v.remove(); v = null; });
    return { play, marks, end };
  }

  // A picture for a canvas, unpacked away from the page's own thread, so that drawing it the first time does not hold up the scroll.
  const picked = (src) => new Promise((ok, no) => { const im = new Image(); im.onload = () => ok(im); im.onerror = no; im.src = src; });
  const fetched = (url) => location.protocol === "file:" ? picked(url) : fetch(url).then((r) => r.ok ? r.blob() : Promise.reject()), unpack = (b) => createImageBitmap(b).catch(() => b instanceof Blob ? picked(URL.createObjectURL(b)) : b), bitmap = (url) => fetched(url).then(unpack);

  // A film the page turns with the scroll. The pictures come in from coarse to fine, and only those around the current one stay unpacked.
  function reel(count, source, changed) {
    const order = [], blobs = [], pics = new Map(), busy = new Set(); for (const step of [12, 4, 2, 1]) for (let i = 0; i < count; i += step) if (!order.includes(i)) order.push(i);
    let at = 0, dir = 1, run = 0;
    function load() { const mine = ++run; for (const b of pics.values()) b.close?.(); pics.clear(); busy.clear(); blobs.length = 0; let n = 0; const next = async () => { while (n < order.length && mine === run) { const i = order[n++]; try { const b = await fetched(source(i)); if (mine !== run) return; blobs[i] = b; want(); } catch {} } }; for (let k = 0; k < 6; k++) next(); }
    function want() {
      const mine = run, list = []; for (let k = 0; k <= 9; k++) for (const s of k && k < 4 ? [1, -1] : [1]) { const i = Math.round(at) + k * dir * s; if (blobs[i]) list.push(i); }
      if (!pics.size) { const i = blobs.findIndex(Boolean); if (i >= 0) list.push(i); }
      for (const i of list) if (!pics.has(i) && !busy.has(i) && busy.size < 5) { busy.add(i); unpack(blobs[i]).then((b) => { if (mine !== run) return b.close?.(); pics.set(i, b); changed(); }).catch(() => { blobs[i] = null; }).finally(() => { if (mine === run) { busy.delete(i); want(); } }); }
      if (pics.size > 30) for (const [i, b] of pics) if (Math.abs(i - at) > 13) { b.close?.(); pics.delete(i); }
    }
    // Fills the canvas with the picture for this moment, and with a little of the next one.
    function draw({ g, width, height }, p, fx = 0.5, fy = 0.5) {
      if (p !== at) dir = p > at ? 1 : -1; at = p; want(); const put = (b, a) => { const k = Math.max(width / b.width, height / b.height), w = b.width * k, h = b.height * k; g.globalAlpha = a; g.drawImage(b, (width - w) * fx, (height - h) * fy, w, h); g.globalAlpha = 1; }, a = Math.floor(p), f = p - a;
      if (pics.has(a)) { put(pics.get(a), 1); if (f > 0.02 && pics.has(a + 1)) put(pics.get(a + 1), f); return; }
      let best = -1; for (const i of pics.keys()) if (best < 0 || Math.abs(i - p) < Math.abs(best - p)) best = i; if (best >= 0) put(pics.get(best), 1);
    }
    return { load, draw };
  }

  // Small pictures of the same spot, side by side on one sheet: what moves in a photograph.
  function sprite(name, { n, row }) {
    const node = el("div", { class: "sprite" }), rows = Math.ceil(n / row); let last = -1; node.style.backgroundSize = row * 100 + "% " + rows * 100 + "%";
    // Loads the sheet for this light first; the function it gives back puts it on.
    const light = async (scheme) => { const im = new Image(); im.src = `photos/${name}-${scheme}.avif`; await im.decode().catch(() => {}); return () => { node.style.backgroundImage = `url(${im.src})`; }; };
    return { node, light, show(i) { i = clamp(Math.round(i), 0, n - 1); if (i === last) return; last = i; node.style.backgroundPosition = `${row > 1 ? i % row / (row - 1) * 100 : 0}% ${rows > 1 ? Math.floor(i / row) / (rows - 1) * 100 : 0}%`; } };
  }

  // Lays a drawing over four corners in a photograph: top left, top right, bottom right, bottom left, in pixels.
  function onto(node, w, h, [a, b, c, d]) {
    const x1 = b[0] - c[0], x2 = d[0] - c[0], x3 = a[0] - b[0] + c[0] - d[0], y1 = b[1] - c[1], y2 = d[1] - c[1], y3 = a[1] - b[1] + c[1] - d[1], q = x1 * y2 - x2 * y1, g = (x3 * y2 - x2 * y3) / q, k = (x1 * y3 - x3 * y1) / q;
    node.style.transform = "matrix3d(" + [(b[0] - a[0] + g * b[0]) / w, (b[1] - a[1] + g * b[1]) / w, 0, g / w, (d[0] - a[0] + k * d[0]) / h, (d[1] - a[1] + k * d[1]) / h, 0, k / h, 0, 0, 1, 0, a[0], a[1], 0, 1] + ")";
  }
  const glass = (w, h, canvas = el("canvas")) => { if (!canvas.isConnected && canvas.width !== w) { canvas.width = w; canvas.height = h; } canvas.className = "glass"; canvas.style.width = w + "px"; canvas.style.height = h + "px"; canvas.setAttribute("aria-hidden", "true"); return { node: canvas, g: canvas.getContext("2d"), w, h, lay: (corners) => onto(canvas, w, h, corners) }; };
  return { LIST, near, layers, picture, clip, reel, bitmap, sprite, glass };
})();

/* The deeper layer: what a project is built on, in four small drawings. The same words and drawings as in the 3D rooms. */
AJ.dive = (() => {
  const { el, icon, look, css, loop, fit, clamp } = AJ, all = { ...window.DIVES, agents: window.AGENTS.dive };
  function show(key) {
    const d = all[key], shut = el("button", { class: "shut", type: "button", "aria-label": "Close", onclick: () => box.close() }, icon("close"));
    const ideas = d.ideas.map((idea) => { const c = el("canvas", { role: "img", "aria-label": idea.title }); let v = 0.5; c.addEventListener("pointermove", (e) => { const b = c.getBoundingClientRect(); v = clamp((e.clientX - b.left) / b.width); });
      loop(c, (t) => { const f = fit(c); if (f) idea.draw(f.g, f.width, f.height, t, v, { ink: "#f1f1ef", muted: "rgba(241,241,239,.62)", line: "rgba(241,241,239,.24)", focus: css(look.colors.focus) }); }); return el("div", null, c, el("h3", { text: idea.title }), el("p", { class: "muted", text: idea.text })); });
    const box = el("dialog", { class: "deep", "aria-label": d.title }, el("div", { class: "in" }, shut, el("h2", { class: "long", text: d.title }), el("p", { class: "lead muted", text: d.lead }), el("div", { class: "ideas" }, ideas), el("h3", { class: "also", text: d.also.title }), el("dl", null, d.also.items.map(([a, b]) => el("div", null, el("dt", { text: a }), el("dd", { text: b }))))));
    box.addEventListener("click", (e) => { if (e.target === box) box.close(); }); box.addEventListener("close", () => { document.documentElement.classList.remove("deep-open"); box.remove(); }); document.body.append(box); document.documentElement.classList.add("deep-open"); box.showModal();
  }
  return { show, has: (key) => !!all[key], button: (key) => (all[key] ? el("button", { class: "tab", type: "button", text: "Dive into " + all[key].name, onclick: () => show(key) }) : null) };
})();
