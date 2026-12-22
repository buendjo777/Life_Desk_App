"use strict";
/* Desk: a film over its real screens that plays by itself, the night it shows step by step, and a way in. */
AJ.desk = (() => {
  const { story, el, shape, icon, link, still, look, smooth, loop } = AJ;
  // One moment is worked out from the time alone, with the same sums as the app (DemoShot in DeskDemo.swift).
  const STEP = 4.6, WIDE_AT = 0.16, WIDE = [0, 0, 1];
  const towards = (a, b, share) => a.map((v, i) => v + (b[i] - v) * share);
  const pushed = ([x, y, w], amount) => { const less = w * 0.03 * amount; return [x + less / 2, y + less / 2, w - less]; };
  const film = ([x, y, w]) => "scale(" + 1 / w + ") translate(" + -100 * x + "%, " + -100 * y + "%)";
  function shotAt(steps, time) {
    const turns = Math.max(time, 0) / STEP, step = Math.floor(turns) % steps.length, part = turns - Math.floor(turns);
    const now = steps[step], last = steps[(step + steps.length - 1) % steps.length];
    const from = pushed(last.look, 1), to = pushed(now.look, part);
    const shot = { step, part, screen: now.screen, before: last.screen, dissolve: 1, tick: null, tickSize: 0, pointer: null, pointerShows: 0, click: 0 };
    if (now.screen === last.screen) shot.camera = towards(from, to, smooth(part, 0, 0.26));
    else {
      // Pull back to the whole screen, dissolve into the new one, move in.
      shot.camera = part < WIDE_AT ? towards(from, WIDE, smooth(part, 0, WIDE_AT)) : towards(WIDE, to, smooth(part, WIDE_AT, 0.42));
      shot.dissolve = smooth(part, 0.05, 0.15);
    }
    if (last.tick && shot.dissolve < 1) { shot.tick = last.tap; shot.tickSize = 1; }
    if (now.tap) {
      const way = smooth(part, 0.36, 0.58) - 0.14 * smooth(part, 0.72, 0.84), [x, y, w] = shot.camera;
      shot.pointer = towards([x + w * 0.9, y + w * 0.92], now.tap, way);
      shot.pointerShows = smooth(part, 0.34, 0.42) * (1 - smooth(part, 0.93, 1));
      shot.click = Math.min(Math.max((part - 0.62) / 0.18, 0), 1);
      if (now.tick && part > 0.63) { shot.tick = now.tap; shot.tickSize = smooth(part, 0.63, 0.67); }
    }
    return shot;
  }
  const picture = (file, other) => "screens/" + file + "-" + ((look.scheme === "dark") !== !!other ? "dark" : "light") + ".avif";
  const svg = (points, name) => { const s = shape("svg", { viewBox: "0 0 1 1", preserveAspectRatio: "none", class: name, "aria-hidden": "true" }, shape("polygon", { points })); return s; };
  let inDesk = false, enterDesk = () => {}, leaveDesk = () => {}, turnDesk = () => {}, drawDesk = () => {};

  function build() {
    const d = story.desk, steps = d.demo.steps, files = [...new Set(steps.map((s) => s.screen))];
    let clock = (still.matches ? 0.9 : WIDE_AT) * STEP, hovering = false, near = false;
    const reel = () => files.map(() => el("img", { class: "film", alt: "", decoding: "async" }));
    const front = reel(), far = reel(), lens = el("div", { class: "lens" }, far), rim = el("div", { class: "rim" }), tick = el("span", { class: "tick", text: "✓" }), ring = el("span", { class: "ring" }), hand = svg("0,0 0,.88 .31,.69 .52,1 .75,.93 .56,.62 1,.62", "hand");
    const stage = el("div", { class: "stage", onclick: () => enterDesk() }, front, lens, rim, tick, ring, hand, el("button", { class: "btn enter", type: "button", text: d.demo.open }));
    // The screens are fetched when the chapter comes near, and the lens's when a mouse first arrives.
    const load = (images, other) => images.forEach((img, i) => { const src = picture(files[i], other); if (img.getAttribute("src") !== src) { img.src = src; img.decode().catch(() => {}); } });
    new IntersectionObserver((seen, watch) => { if (seen.some((s) => s.isIntersecting)) { watch.disconnect(); near = true; load(front); } }, { rootMargin: "120%" }).observe(stage);
    stage.addEventListener("pointermove", (e) => {
      if (e.pointerType === "touch") return;
      const r = stage.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top;
      lens.style.clipPath = "circle(85px at " + x + "px " + y + "px)"; rim.style.transform = "translate(" + x + "px, " + y + "px)"; rim.style.opacity = 1;
      if (!hovering) { hovering = true; load(far, true); drawDesk(); }
    });
    stage.addEventListener("pointerleave", () => { hovering = false; lens.style.clipPath = ""; rim.style.opacity = 0; });

    // The night: each step names who acts, and the line runs from one to the next in time with the film.
    const fills = steps.map(() => el("i"));
    const marks = steps.map((s, i) => el("button", { type: "button", onclick: () => { clock = (i + (still.matches ? 0.9 : 0.02)) * STEP; stage.classList.remove("cut"); void stage.offsetWidth; stage.classList.add("cut"); drawDesk(); } },
      fills[i], el("span", { class: "strong", text: d.architecture[i % d.architecture.length].title }), el("span", { class: "small", text: s.text })));
    let spoken = -1;
    const show = () => {
      const s = shotAt(steps, clock), [x, y, w] = s.camera, wide = stage.clientWidth, high = stage.clientHeight, camera = film(s.camera), down = window.innerWidth <= 820 ? "scaleY(" : "scaleX(";
      const place = (at) => "translate(" + (at[0] - x) / w * wide + "px, " + (at[1] - y) / w * high + "px)";
      for (const layer of hovering ? [front, far] : [front]) layer.forEach((img, i) => {
        const now = files[i] === s.screen, shows = now ? s.dissolve : files[i] === s.before && s.dissolve < 1 ? 1 : 0;
        img.style.visibility = shows ? "" : "hidden"; img.style.opacity = shows; img.style.zIndex = now ? 1 : 0; img.style.transform = camera;
      });
      stage.style.setProperty("--screen", wide / w + "px");
      tick.style.display = s.tick ? "" : "none"; if (s.tick) tick.style.transform = place(s.tick) + " scale(" + s.tickSize + ")";
      hand.style.opacity = s.pointerShows; ring.style.opacity = s.click > 0 ? 1 - s.click : 0;
      if (s.pointer) { hand.style.transform = place(s.pointer) + (s.click > 0 && s.click < 0.4 ? " scale(.86)" : ""); ring.style.transform = place(steps[s.step].tap) + " scale(" + s.click + ")"; }
      fills.forEach((fill, i) => { fill.style.transform = down + (i < s.step ? 1 : i === s.step ? s.part : 0) + ")"; });
      if (spoken !== s.step) { spoken = s.step; marks.forEach((m, i) => { m.classList.toggle("past", i <= s.step); i === s.step ? m.setAttribute("aria-current", "step") : m.removeAttribute("aria-current"); }); }
    };
    drawDesk = loop(stage, (_, dt) => { if (!hovering && !inDesk && !still.matches) clock += dt; show(); });

    const refresh = inside(d, stage, () => shotAt(steps, clock));
    look.onChange(() => { if (near) load(front); refresh(); });
    return [
      el("div", { class: "window-frame" }, stage), el("ol", { class: "night" }, marks.map((m) => el("li", null, m))),
      el("div", { class: "close-row" }, el("div", { class: "tabs" }, Object.assign(link(d.repoLabel, d.repoUrl), { className: "btn plain" })), el("p", { class: "small muted", text: d.loop + ". " + d.architectureNote + ". " + d.screensNote })),
    ];
  }

  // Inside: Desk grows from its place on the page until it fills the window. Its own sidebar changes the screen; the glowing dots say what happens there.
  function inside(d, stage, shot) {
    let at = 0, from = null, growing = null, leaving = false;
    // A closed tab has no picture of its own: the first screen stands behind its frosted pane.
    const files = d.screens.map((s) => s.file).filter(Boolean), veil = el("div", { class: "veil" }, icon("lock.fill"));
    const image = el("img", { class: "film", alt: "" }), dots = el("div"), name = el("span"), text = document.createTextNode("");
    const tabs = d.screens.map((s, i) => el("button", { class: "place", type: "button", "aria-label": s.label, style: "left:" + s.tab[0] * 100 + "%;top:" + s.tab[1] * 100 + "%", onclick: () => choose(i) }));
    const sheet = el("div", { class: "sheet" }, image, veil, dots, tabs), pane = el("div", { class: "window" }, sheet);
    const close = el("button", { class: "btn plain", type: "button", text: d.demo.close, onclick: () => leaveDesk() });
    const dim = el("div", { class: "dim", onclick: () => leaveDesk() });
    const words = el("div", { class: "words" }, el("div", { class: "grow" }, el("div", { class: "strong" }, name, text), el("div", { class: "small muted", text: d.demo.hint + " " + d.screensNote })), close);
    const root = el("div", { id: "inside", role: "dialog", "aria-modal": "true", "aria-label": d.rail, hidden: "" }, dim, pane, words);
    document.body.append(root);

    function choose(i) {
      at = (i + d.screens.length) % d.screens.length;
      const s = d.screens[at], file = picture(s.file || files[0]);
      image.src = file; image.alt = s.file ? s.label : "";
      sheet.classList.toggle("closed", !s.file);
      // The dots wait for the picture they belong to.
      sheet.classList.add("loading");
      const ready = () => { if (image.getAttribute("src") === file) sheet.classList.remove("loading"); };
      image.decode().then(ready, ready);
      name.textContent = s.label; text.data = s.text;
      tabs.forEach((tab, j) => tab.setAttribute("aria-pressed", String(j === at)));
      let note = null;
      dots.replaceChildren(...(s.spots || []).map((spot) => {
        const [x, y] = spot.at;
        const dot = el("button", { class: "spot", type: "button", "aria-label": spot.text, style: "left:" + x * 100 + "%;top:" + y * 100 + "%", onclick: () => {
          const again = note && note.dataset.of === spot.text;
          if (note) note.remove();
          note = null;
          if (spot.tick) dot.classList.add("ticked");
          if (again) return;
          note = el("div", { class: "note", text: spot.text, "data-of": spot.text, style: "left:clamp(12px, calc(" + x * 100 + "% - 118px), calc(100% - 248px));top:calc(" + y * 100 + "% + 24px)" });
          dots.append(note);
        } }, el("span", { class: "tick", text: "✓" }));
        return dot;
      }));
    }
    // From the stage's place on the page, with what its camera shows, to the whole screen in the whole window; and back.
    function grow(away) {
      // Closed while it was still opening: back the way it came.
      if (growing) { growing.forEach((part) => part.reverse()); return Promise.all(growing.map((part) => part.finished)); }
      const a = stage.getBoundingClientRect(), b = pane.getBoundingClientRect();
      const small = "translate(" + (a.left - b.left) + "px, " + (a.top - b.top) + "px) scale(" + a.width / b.width + ", " + a.height / b.height + ")";
      const timing = { duration: still.matches ? 0 : away ? 380 : 620, easing: away ? "cubic-bezier(.5, 0, .3, 1)" : "cubic-bezier(.25, 1.1, .4, 1)", direction: away ? "reverse" : "normal", fill: "both" };
      const parts = [pane.animate([{ transform: small }, { transform: "none" }], timing), image.animate([{ transform: film(from) }, { transform: "none" }], timing)];
      for (const part of [dim, words]) parts.push(part.animate([{ opacity: 0 }, {}], { ...timing, easing: "ease-out" }));
      growing = parts;
      root.classList.add("moving");
      return Promise.all(parts.map((part) => part.finished)).then(() => { growing = null; parts.forEach((part) => part.cancel()); root.classList.remove("moving"); });
    }
    const rest = () => [document.getElementById("story"), document.getElementById("bar")];
    enterDesk = () => {
      if (inDesk) return;
      const s = shot();
      inDesk = true; from = s.camera;
      root.hidden = false; document.body.classList.add("inside"); document.documentElement.style.overflow = "hidden";
      choose(Math.max(0, d.screens.findIndex((screen) => screen.file === s.screen)));
      rest().forEach((part) => { part.inert = true; });
      drawDesk(); close.focus({ preventScroll: true });
      grow(false).then(() => { files.forEach((file) => { new Image().src = picture(file); }); }, () => {});
    };
    leaveDesk = () => {
      if (!inDesk || leaving) return;
      leaving = true;
      dots.replaceChildren();
      const end = () => { leaving = false; root.hidden = true; document.body.classList.remove("inside"); document.documentElement.style.overflow = ""; rest().forEach((part) => { part.inert = false; }); inDesk = false; stage.querySelector(".enter").focus({ preventScroll: true }); drawDesk(); };
      grow(true).then(end, end);
    };
    turnDesk = (by) => choose(at + by);
    return () => { if (inDesk) choose(at); };
  }
  document.addEventListener("keydown", (event) => {
    if (!inDesk) return;
    const by = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key];
    if (by) { event.preventDefault(); turnDesk(by); }
    if (event.key === "Escape") { event.preventDefault(); leaveDesk(); }
  });
  return { build };
})();
