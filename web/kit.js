"use strict";
/* What every part of the page uses: making elements, safe links, icons, the colours, and one drawing loop. */
window.AJ = (() => {
  const story = window.STORY, theme = window.THEME;
  if (!story || !theme) { document.getElementById("story").textContent = "data.js is missing. Run scripts/build-web.sh."; throw new Error("data.js is missing"); }

  // Text always goes in as text, never as HTML.
  function el(tag, props, ...children) {
    const node = document.createElement(tag);
    for (const [key, value] of Object.entries(props || {})) {
      if (value == null || value === false) continue;
      if (key === "class") node.className = value;
      else if (key === "text") node.textContent = value;
      else if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
      else node.setAttribute(key, value);
    }
    for (const child of children.flat(Infinity)) if (child) node.append(child);
    return node;
  }
  const NS = "http://www.w3.org/2000/svg";
  function shape(tag, attrs, ...inside) {
    const node = document.createElementNS(NS, tag);
    for (const [key, value] of Object.entries(attrs)) node.setAttribute(key, value);
    node.append(...inside);
    return node;
  }
  const svg = (shapes) => shape("svg", { viewBox: "0 0 24 24", "aria-hidden": "true", class: "icon" }, ...shapes.map(([tag, attrs]) => shape(tag, attrs)));
  const ICONS = {
    "lock.fill": [["rect", { x: 5, y: 11, width: 14, height: 9.5, rx: 2.5 }], ["path", { d: "M8 11V8a4 4 0 0 1 8 0v3" }]],
    "sun": [["circle", { cx: 12, cy: 12, r: 4 }], ["path", { d: "M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.3 5.3l1.5 1.5M17.2 17.2l1.5 1.5M5.3 18.7l1.5-1.5M17.2 6.8l1.5-1.5" }]],
    "moon": [["path", { d: "M20 14.2A8.3 8.3 0 0 1 9.8 4 8.3 8.3 0 1 0 20 14.2z" }]],
    "close": [["path", { d: "M6 6l12 12M18 6L6 18" }]],
    "send": [["path", { d: "M12 19V5M6 11l6-6 6 6" }]],
    "tick": [["path", { d: "M5 12.5l4.500 4.500L19 7.500" }]],
  };
  const icon = (name) => svg(ICONS[name] || []);

  // https, or mailto with one plain address: the story cannot make the page open anything else.
  const web = (text) => { try { const url = new URL(text); return url.protocol === "https:" || (url.protocol === "mailto:" && !url.search && !url.hash && /^[\w.%+-]+@[\w.-]+\.[a-z]{2,}$/i.test(url.pathname)) ? url.href : null; } catch { return null; } };
  const link = (label, url) => web(url) ? el("a", { class: "btn", href: web(url), target: "_blank", rel: "noopener", text: label }) : null;
  const spaced = (unit) => unit ? (/^\p{L}/u.test(unit) ? " " + unit : unit) : null;
  const figure = (f, kind = "fact") => el("div", { class: kind }, el("div", { class: "value" }, f.value, f.unit ? el("span", { class: "unit", text: spaced(f.unit) }) : null), el("p", { class: "small muted", text: f.caption.replace(/\n/g, " ") }));
  const fact = (title, detail) => el("div", { class: "fact" }, el("div", { class: "strong", text: title }), detail ? el("p", { class: "muted", text: detail }) : null);
  // One of several, or on and off.
  function tabs(items, selected, choose, label) {
    const buttons = items.map((item) => el("button", { class: "tab", type: "button", text: item.title, onclick: () => { mark(item.id); choose(item.id); } }));
    const mark = (id) => buttons.forEach((b, i) => b.setAttribute("aria-pressed", String(items[i].id === id)));
    mark(selected);
    return Object.assign(el("div", { class: "tabs", role: "group", "aria-label": label }, buttons), { mark });
  }

  const clamp = (v, low = 0, high = 1) => Math.min(Math.max(v, low), high);
  const smooth = (v, from = 0, to = 1) => { const s = clamp((v - from) / (to - from)); return s * s * (3 - 2 * s); };
  const still = window.matchMedia("(prefers-reduced-motion: reduce)");

  // ---------- The look: light or dark, three colourways, all from the app's own theme.
  const store = { get(key) { try { return localStorage.getItem(key); } catch { return null; } }, set(key, value) { try { localStorage.setItem(key, value); } catch {} } };
  const system = window.matchMedia("(prefers-color-scheme: dark)"), changed = [];
  const css = (c, alpha) => "rgba(" + c[0] + "," + c[1] + "," + c[2] + "," + (alpha == null ? c[3] : alpha) + ")";
  const look = {
    palette: theme.order.includes(store.get("palette")) ? store.get("palette") : theme.order[0],
    chosen: ["light", "dark"].includes(store.get("scheme")) ? store.get("scheme") : null,
    get scheme() { return this.chosen || (system.matches ? "dark" : "light"); },
    get colors() { return theme.palettes[this.palette].schemes[this.scheme]; },
    onChange(run) { changed.push(run); run(); },
    set(what) {
      if (what.palette) { this.palette = what.palette; store.set("palette", what.palette); }
      if (what.scheme) { this.chosen = what.scheme; store.set("scheme", what.scheme); }
      apply(); changed.forEach((run) => run());
    },
  };
  function apply() {
    const c = look.colors, root = document.documentElement.style;
    for (const [name, key] of Object.entries({ canvas: "canvas", line: "line", edge: "edge", ink: "ink", muted: "muted", focus: "focus", "on-focus": "onFocus", primary: "primary", "on-primary": "onPrimary", floating: "floating", deep: "deep", good: "good", tint: "tint" })) root.setProperty("--" + name, css(c[key]));
    root.setProperty("--line-soft", css(c.line, c.line[3] * 0.6));
    root.colorScheme = look.scheme; document.documentElement.dataset.look = look.scheme;
  }
  apply();
  system.addEventListener("change", () => { if (!look.chosen) look.set({}); });

  // ---------- One loop for every canvas. It runs only while the canvas is on screen and the tab is in front;
  // with Reduce Motion it draws once, and again when something changed (`touch`).
  const running = new Set();
  let frame = 0, last = 0;
  function turn(now) {
    const dt = Math.min(0.05, (now - last) / 1000); last = now;
    for (const one of running) one.draw(now / 1000 % 3600, dt);
    frame = running.size && !still.matches && !document.hidden ? requestAnimationFrame(turn) : 0;
  }
  const wake = () => { if (!frame && running.size) { last = performance.now(); frame = requestAnimationFrame(turn); } };
  function loop(node, draw, margin = "0px") {
    const one = { draw };
    new IntersectionObserver((seen) => { if (seen.at(-1).isIntersecting) running.add(one); else running.delete(one); wake(); }, { rootMargin: margin }).observe(node);
    new ResizeObserver(wake).observe(node);
    look.onChange(wake);
    return wake;
  }
  document.addEventListener("visibilitychange", wake); still.addEventListener("change", wake);

  // A canvas ready to draw on, at the screen's own sharpness (two at most: more is not seen and costs a lot).
  function fit(canvas) {
    const ratio = Math.min(window.devicePixelRatio || 1, 2), width = canvas.clientWidth, height = canvas.clientHeight;
    if (!width || !height) return null;
    if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) { canvas.width = Math.round(width * ratio); canvas.height = Math.round(height * ratio); }
    const g = canvas.getContext("2d");
    g.setTransform(ratio, 0, 0, ratio, 0, 0); g.clearRect(0, 0, width, height); g.lineJoin = g.lineCap = "round";
    return { g, width, height };
  }

  return { story, theme, el, shape, icon, web, link, figure, fact, tabs, clamp, smooth, still, css, look, loop, fit };
})();
