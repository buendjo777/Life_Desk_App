"use strict";
/* The page: six chapters, the bar on top, and the look. Every word comes from about/story.json. */
(() => {
  const { story, theme, el, icon, web, link, figure, fact, tabs, clamp, css, look, signal, desk } = AJ, words = story.page;
  const chapters = ["opening", "thesis", "icai", "desk", "tutoring", "next"];
  if (window.IN_APP) document.documentElement.classList.add("in-app");
  const head = (text, long) => el("h2", { class: long ? "long" : null, text });
  const lead = (text) => el("p", { class: "lead muted", text });

  const build = {
    opening() {
      const o = story.opening, cut = story.name.lastIndexOf(" "), pairs = (list) => list.flatMap(([a, b]) => [el("dt", { text: a }), el("dd", { text: b })]);
      return [
        el("h1", null, el("span", { text: story.name.slice(0, cut) + " " }), el("span", { text: story.name.slice(cut + 1) })),
        signal.filter(words.filter),
        el("div", { class: "first" },
          el("p", { class: "lead", text: o.line }),
          el("dl", null, el("dt", { class: "title", text: o.livedTitle }), pairs(o.lived.map((p) => [p.place, p.unit ? p.value + " " + p.unit : p.caption + ", " + p.value]))),
          el("dl", null, el("dt", { class: "title", text: o.languagesTitle }), pairs(o.languages.map((l) => [l.name, l.level])))),
      ];
    },

    thesis() {
      const t = story.thesis, [ecg, wavelet, gan] = t.stations, state = { rhythm: "af", progress: 0 };
      // Held while the trace unfolds.
      const stage = signal.unfolding(state), note = el("p", { class: "small muted" }), beat = el("p", { class: "muted" });
      const tell = () => { beat.textContent = state.rhythm === "af" ? t.strip.afNote : t.strip.normalNote; };
      const flat = el("div", null, el("h3", { text: ecg.title }), el("p", { class: "muted", text: ecg.detail }), beat), deep = el("div", { class: "off" }, el("h3", { text: wavelet.title }), el("p", { class: "muted", text: wavelet.detail }), el("p", { class: "muted", text: t.transform.figures.map((f) => f.value + " " + f.caption.replace(/\n/g, " ").toLowerCase()).join(", ") + "." }));
      const held = el("div", { class: "held" }, stage.nodes, el("div", { class: "say" }, flat, deep),
        el("div", { class: "foot" }, tabs([{ id: "normal", title: t.strip.normal }, { id: "af", title: t.strip.af }], state.rhythm, (id) => { state.rhythm = id; tell(); stage.wake(); }), note));
      const hold = el("div", { class: "hold" }, held);
      let open = null;
      const unfold = () => {
        const r = hold.getBoundingClientRect(); state.progress = clamp(-r.top / Math.max(1, r.height - held.offsetHeight)); stage.wake();
        const now = state.progress > 0.4;
        if (now !== open) { open = now; flat.classList.toggle("off", now); deep.classList.toggle("off", !now); note.textContent = now ? words.terrain : t.strip.disclaimer + " " + words.unfold; }
      };
      addEventListener("scroll", unfold, { passive: true }); addEventListener("resize", unfold); tell(); requestAnimationFrame(unfold);

      // The generator's own output, through training.
      const g = t.generator, last = g.epochs.length - 1, at = el("span", { class: "at small strong" }), shots = g.epochs.map((e) => el("img", { src: "thesis/" + e.file + ".jpg", alt: gan.title + ", " + e.label, loading: "lazy", decoding: "async" }));
      const slider = el("input", { type: "range", min: 0, max: last, step: 1, value: last, "aria-label": g.hint });
      const epoch = (k) => { shots.forEach((s, i) => { s.classList.toggle("on", i === k); s.setAttribute("aria-hidden", String(i !== k)); }); at.textContent = g.epochs[k].label.replace(/^(?=\d)/, g.epochs[0].label.replace(/\d+$/, "")); slider.value = k; };
      let playing = 0;
      slider.addEventListener("input", () => { clearInterval(playing); epoch(+slider.value); });
      const play = el("button", { class: "tab", type: "button", text: g.play, onclick: () => { let k = 0; clearInterval(playing); epoch(k); playing = setInterval(() => { k < last ? epoch(++k) : clearInterval(playing); }, 900); } });
      epoch(last);

      // Real data only, and with the invented heartbeats added: five scores on one scale.
      const c = t.classifier, low = 0.7, x = (v) => (v - low) / (1 - low) * 100 + "%", best = Number(c.baseline.match(/AUC of (0\.\d+)/)?.[1]);
      const rows = c.metrics.map((m) => el("div", { class: "score", title: m.name },
        el("span", { text: m.name }),
        el("span", { class: "axis", "aria-hidden": "true" }, el("i", { class: "bridge", style: "left:" + x(Math.min(m.real, m.synthetic)) + ";right:calc(100% - " + x(Math.max(m.real, m.synthetic)) + ")" }), m.name === "AUC" && best ? el("i", { class: "best", style: "left:" + x(best) }) : null, el("i", { class: "fake", style: "left:" + x(m.synthetic) }), el("i", { class: "real", style: "left:" + x(m.real) })),
        el("b", { text: m.real.toFixed(3) }), el("b", { text: m.synthetic.toFixed(3) })));
      return [
        head(t.headline, true), lead(t.context), hold,
        el("div", { class: "pair" }, el("div", null, el("h3", { text: words.fakes }), el("p", { class: "muted", text: gan.detail }), el("p", { class: "muted", text: g.finding })),
          el("div", null, el("div", { class: "epoch" }, shots), el("div", { class: "scrub" }, play, slider, at), el("p", { class: "small muted", text: g.caption }))),
        el("div", { class: "pair" }, el("div", null, el("h3", { text: words.trial }), el("p", { class: "muted", text: t.finding }), el("p", { class: "strong", text: c.baselineTitle }), el("p", { class: "muted", text: c.baseline })),
          el("div", null, el("div", { class: "scores" }, rows), el("div", { class: "legend small" }, [["real", c.real], ["fake", c.synthetic], ["best", words.difference]].map(([k, name]) => el("span", null, el("i", { class: k }), name))), el("p", { class: "small muted", style: "margin-top:12px", text: c.caption }))),
        el("div", { class: "verdict" }, t.figures.map((f) => figure(f, "")), link(t.repoLabel, t.repoUrl)),
      ];
    },

    icai() {
      const c = story.icai, scope = signal.instrument(), controls = el("div"), say = el("p", { class: "muted" }), notes = el("div", { class: "cols notes" });
      const buttons = c.projects.map((p, i) => el("button", { type: "button", onclick: () => choose(i) }, el("h3", { text: p.title })));
      function choose(i) {
        const p = c.projects[i], b = p.bench, now = scope.now, line = (k) => b.captions[k] || "";
        buttons.forEach((button, k) => button.setAttribute("aria-pressed", String(k === i)));
        const toggle = (title, on, flip) => el("button", { class: "tab", type: "button", text: title, "aria-pressed": String(on), onclick: (e) => { e.currentTarget.setAttribute("aria-pressed", String(flip())); } });
        if (p.kind === "ultrasound") {
          const stage = (id) => { scope.show({ kind: p.kind, stage: id }); say.textContent = line(id); };
          controls.replaceChildren(tabs(b.labels.map((title, id) => ({ id, title })), 2, stage, p.title)); stage(2);
        } else if (p.kind === "biosignal") {
          now.filters = new Set();
          const tell = () => { scope.show({ kind: p.kind }); say.textContent = now.filters.size ? [...now.filters].sort().map(line).join(" ") : b.idle; };
          controls.replaceChildren(el("div", { class: "tabs" }, b.labels.map((title, id) => toggle(title, false, () => { now.filters.has(id) ? now.filters.delete(id) : now.filters.add(id); tell(); return now.filters.has(id); })))); tell();
        } else {
          now.controller = true; scope.show({ kind: p.kind }); say.textContent = line(0);
          controls.replaceChildren(el("div", { class: "tabs" }, toggle(b.labels[0], true, () => { now.controller = !now.controller; if (now.controller) scope.stand(); say.textContent = line(now.controller ? 0 : 1); return now.controller; }), el("button", { class: "tab", type: "button", text: b.labels[1], onclick: scope.push })));
        }
        notes.replaceChildren(el("div", { class: "fact" }, p.figure ? el("div", { class: "strong", text: p.figure.value }) : el("div", { class: "strong", text: p.tools.join(", ") }), el("p", { class: "small muted", text: p.figure ? p.figure.caption + ". " + p.tools.join(", ") + "." : p.course }), p.figure ? el("p", { class: "small muted", text: p.course }) : null),
          p.facts.map((f) => el("div", { class: "fact" }, el("div", { class: "strong", text: f.title }), el("p", { class: "small muted", text: f.detail }))));
        small.textContent = b.note;
      }
      const small = el("p", { class: "small muted" });
      choose(Math.max(0, c.projects.findIndex((p) => p.kind === "ultrasound")));
      return [head(c.headline, true), lead(c.note), el("div", { class: "channels" }, buttons), el("div", { class: "desk-row" }, controls, say), el("div", { class: "scope" }, scope.canvas), small, notes];
    },

    desk() {
      const d = story.desk;
      return [head(d.headline, true), lead(d.summary), desk.build(), el("div", { class: "cols learned" }, d.learned.map((l) => el("div", null, el("h3", { text: l.title }), el("p", { class: "muted", text: l.detail }))))];
    },

    tutoring() {
      const t = story.tutoring, lesson = el("div", { class: "lesson" });
      signal.circle(lesson, words.circle);
      return [head(t.headline, true), lesson, el("div", { class: "cols who" }, t.facts.map((f) => fact(f.title, f.detail)))];
    },

    next() {
      const n = story.next, tl = n.timeline, month = (text) => { const [y, m] = text.split("-").map(Number); return y * 12 + m - 1; };
      const start = month(tl.from), end = Math.max(month(tl.to), start + 1), pct = (v) => (v - start) / (end - start) * 100 + "%", d = new Date(), now = d.getFullYear() * 12 + d.getMonth() + (d.getDate() - 1) / 30;
      const mail = n.contact.find((c) => web(c.url)?.startsWith("mailto:")), others = n.contact.filter((c) => c !== mail && web(c.url));
      const copy = mail && navigator.clipboard ? el("button", { class: "btn plain", type: "button", text: words.copy, onclick: async () => { try { await navigator.clipboard.writeText(mail.value); } catch { return; } copy.replaceChildren(icon("tick"), words.copied); setTimeout(() => copy.replaceChildren(words.copy), 1800); } }) : null;
      return [
        head(n.headline, true),
        el("div", { class: "months", role: "img", "aria-label": tl.spans.map((s) => s.label).join(", ") }, el("span", { class: "wire" }),
          tl.spans.map((s) => el("span", { class: "span" + (s.open ? " open" : ""), style: "left:" + pct(month(s.from)) + ";width:calc(" + (month(s.to) - month(s.from)) / (end - start) * 100 + "% - 10px)" }, el("b", { text: s.label }))),
          now >= start && now <= end ? el("span", { class: "today", style: "left:" + pct(now) }, el("span", { text: tl.today })) : null),
        el("div", { class: "cols goals" }, n.goals.map((g) => el("div", { class: "fact" }, el("h3", { text: g.value }), el("p", { class: "muted", text: g.detail })))),
        el("div", { class: "contact" }, el("p", { class: "lead muted", text: n.contactTitle }),
          mail ? el("a", { class: "mail", href: web(mail.url), text: mail.value }) : null,
          el("div", { class: "tabs" }, copy, others.map((c) => Object.assign(link(c.label, c.url), { className: "btn plain" })))),
      ];
    },
  };

  const main = document.getElementById("story");
  const scenes = chapters.map((name) => { const scene = el("section", { id: name, "aria-label": story[name].rail }, build[name]()); main.append(scene); return scene; });

  // ---------- The bar: where the reader is, and the way to every chapter.
  const bar = document.getElementById("bar"), rail = document.getElementById("rail"), menu = document.getElementById("menu"), home = document.getElementById("home");
  home.textContent = story.name;
  const fold = (open) => { bar.classList.toggle("menu", open); menu.setAttribute("aria-expanded", String(open)); };
  const go = AJ.go = (i) => { fold(false); scenes[i].scrollIntoView(); };
  const now = el("span", { class: "now", "aria-hidden": "true" });
  const buttons = chapters.map((name, i) => el("button", { type: "button", text: story[name].rail, onclick: () => go(i) }));
  rail.append(now, ...buttons);
  menu.addEventListener("click", () => fold(!bar.classList.contains("menu")));
  addEventListener("pointerdown", (e) => { if (!bar.contains(e.target)) fold(false); });
  addEventListener("keydown", (e) => { if (e.key === "Escape") fold(false); });
  AJ.chapters = chapters;
  let current = -1;
  function arrive() {
    const line = innerHeight * 0.45, i = Math.max(0, scenes.findLastIndex((s) => s.getBoundingClientRect().top <= line));
    bar.classList.toggle("on", scrollY > innerHeight * 0.12);
    if (i === current) return;
    current = i; menu.textContent = story[chapters[i]].rail;
    buttons.forEach((b, k) => b.setAttribute("aria-current", String(k === i)));
    now.style.transform = "translateX(" + (buttons[i].offsetLeft + 12) + "px) scaleX(" + Math.max(1, buttons[i].offsetWidth - 24) + ")";
  }
  let queued = false;
  addEventListener("scroll", () => { if (!queued) { queued = true; requestAnimationFrame(() => { queued = false; arrive(); }); } }, { passive: true });
  addEventListener("resize", () => { current = -1; arrive(); });
  arrive();

  // ---------- The look: light or dark on top, the three colourways at the end of the page.
  const mode = el("button", { class: "mode", type: "button", onclick: () => look.set({ scheme: look.scheme === "dark" ? "light" : "dark" }) });
  // The page version sits beside the 3D portfolio, on the web only.
  const world = !window.IN_APP && document.createElement("canvas").getContext("webgl2") ? el("a", { class: "tab world", href: location.protocol === "file:" ? "../index.html" : "../", text: words.world }) : null;
  document.getElementById("look").append(...[world, mode].filter(Boolean));
  const swatches = theme.order.map((id) => el("button", { type: "button", title: theme.palettes[id].title, "aria-label": words.colours + ": " + theme.palettes[id].title, onclick: () => look.set({ palette: id }) }, el("i")));
  main.after(el("footer", null, el("p", { class: "small muted", text: story.desk.platformNote }), el("div", { class: "swatches", role: "group", "aria-label": words.colours }, swatches)));
  look.onChange(() => {
    const dark = look.scheme === "dark", face = icon(dark ? "sun" : "moon");
    if (mode.firstChild) face.classList.add("in");
    mode.replaceChildren(face); mode.setAttribute("aria-label", dark ? "Switch to light" : "Switch to dark");
    theme.order.forEach((id, i) => { const c = theme.palettes[id].schemes[look.scheme]; swatches[i].firstChild.style.background = "linear-gradient(135deg, " + css(c.deep) + " 50%, " + css(c.focus) + " 50%)"; swatches[i].setAttribute("aria-pressed", String(id === look.palette)); });
  });

  // ---------- Visitor counter: Cloudflare Web Analytics, free, no cookies. Off while COUNT is empty, and only ever on the live address.
  // COUNT takes the site's number from the snippet Cloudflare shows (it is public). ABOUT.md has the steps.
  const COUNT = "";
  AJ.live = location.hostname === "buendjo777.github.io" && !window.IN_APP;
  if (COUNT && AJ.live) document.body.append(el("script", { type: "module", src: "https://static.cloudflareinsights.com/beacon.min.js?token=" + encodeURIComponent(COUNT) }));
})();
