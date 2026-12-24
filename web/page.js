"use strict";
/* The page: six chapters, the bar on top, and the look. The words come from about/story.json and from the 3D rooms (rooms.js); the pictures are taken inside those rooms. */
(() => {
  const { story, theme, el, icon, web, link, figure, tabs, clamp, smooth, still, loop, fit, css, look, signal, desk, photo, dive, icai } = AJ, words = story.page, ROOMS = window.ROOMS, { chip, state, write } = icai;
  const chapters = ["opening", "icai", "thesis", "desk", "tutoring", "next"];
  if (window.IN_APP) document.documentElement.classList.add("in-app");
  const head = (text, long) => el("h2", { class: long ? "long" : null, text });
  const lead = (text) => el("p", { class: "lead muted", text });
  const two = (n, size) => String(n).padStart(size, "0"), through = (hold, held) => { const r = hold.getBoundingClientRect(); return clamp(-r.top / Math.max(1, r.height - held.offsetHeight)); };
  const say = (s, ...controls) => el("div", { class: "say" }, el("h3", { text: s.title }), s.text.map((t) => el("p", { class: "muted", text: t })), s.use ? el("p", { class: "muted small" }, el("b", { text: "Where it’s used: " }), s.use) : null, controls);

  // The health sensor from the opening of the 3D version. It comes apart with the scroll, and each part leads to a chapter.
  const PARTS = [["icai", "The sensor: electronics and control"], ["thesis", "The chip: machine learning"], ["desk", "The screen: software"], ["tutoring", "The case: who I am"]];
  function device() {
    const D = photo.LIST.device, canvas = el("canvas", { role: "img", "aria-label": "A health sensor the size of a watch comes apart into its layers: sensor, chip, screen and case" }), kind = () => (innerWidth > innerHeight * 1.12 ? "wide" : "tall"); let shape = kind();
    const labels = PARTS.map(([name, part]) => el("button", { type: "button", onclick: () => AJ.go(chapters.indexOf(name)) }, el("b", { text: story[name].rail }), el("span", { text: part }))), held = el("div", { class: "held" }, canvas, labels), hold = el("div", { class: "hold device" }, held), fold = () => hold.classList.toggle("tall", shape === "tall"); fold();
    const film = photo.reel(D.wide.n, (i) => `photos/device/${shape}-${two(i, 2)}-${look.scheme}.avif`, () => wake());
    const wake = loop(canvas, () => {
      const f = fit(canvas); if (!f) return; const now = kind(); if (now !== shape) { shape = now; fold(); film.load(); } const p = still.matches ? 1 : clamp(through(hold, held) / 0.78); hold.classList.toggle("open", p > 0.93);
      if (shape === "tall") { film.draw(f, p * (D.wide.n - 1)); labels.forEach((b) => { b.style.transform = b.style.maxWidth = ""; }); return; }
      // The picture fills the window. It moves aside as far as it can when the words would not fit, and the words keep clear of the bar and the chat.
      const low = f.height < 560, lead = low ? 44 : 84, gap = low ? 40 : 64, k = Math.max(f.width / 1600, f.height / 1000), spare = 1600 * k - f.width, right = Math.max(...D.wide.at.map((a) => a[0])) * 1600 * k + lead + 250, fx = spare > 1 ? clamp((right - f.width) / spare, 0.5, 1) : 0.5, n = labels.length; film.draw(f, p * (D.wide.n - 1), fx); let last = -1e9;
      labels.forEach((b, i) => { const [x, y] = D.wide.at[i], X = x * 1600 * k - spare * fx + 8, Y = Math.max(last + gap, Math.min(Math.max(y * 1000 * k + (f.height - 1000 * k) / 2, low ? 84 : 0), f.height - (low ? 96 : 60) - gap * (n - 1 - i))); last = Y; b.style.transform = `translate(${X}px,${Y}px)`; b.style.maxWidth = f.width - X - 14 + "px"; });
    });
    photo.near(hold, () => look.onChange(() => film.load())); addEventListener("scroll", () => { if (still.matches) wake(); }, { passive: true }); return hold;
  }

  // The thesis as one long dive, turned by the scroll. It rests a little on each scene.
  function zoom() {
    const Z = ROOMS.zoom, count = photo.LIST.film, canvas = el("canvas", { "aria-hidden": "true" }), caps = Z.map(([, title, text, note]) => el("div", { class: "cap" }, el("h3", { text: title }), el("p", { text }), note ? el("p", { class: "small", text: note }) : null)), held = el("div", { class: "held" }, canvas, el("div", { class: "caps" }, caps)), hold = el("div", { class: "hold zoom" }, held);
    const film = photo.reel(count, (i) => `photos/film/${two(i, 3)}.avif`, () => wake()); let at = 0, first = true;
    const wake = loop(canvas, (t, dt) => {
      const f = fit(canvas); if (!f) return; const u = through(hold, held) * (Z.length - 0.62), i = Math.floor(u), part = u - i, goal = still.matches ? Math.round(u) : i + part * 0.45 + smooth(part, 0.12, 0.88) * 0.55; at = first || still.matches ? goal : at + (goal - at) * (1 - Math.exp(-dt * 12)); first = false;
      film.draw(f, clamp(at * 12, 0, count - 1)); caps.forEach((c, n) => c.classList.toggle("on", Math.abs(at - n) < 0.46));
    });
    photo.near(hold, film.load); addEventListener("scroll", () => { if (still.matches) wake(); }, { passive: true }); return hold;
  }

  const build = {
    opening() {
      const o = story.opening, cut = story.name.lastIndexOf(" "), pairs = (list) => list.flatMap(([a, b]) => [el("dt", { text: a }), el("dd", { text: b })]);
      return [el("div", { class: "cover" },
        el("h1", null, el("span", { text: story.name.slice(0, cut) + " " }), el("span", { text: story.name.slice(cut + 1) })),
        signal.filter(words.filter),
        el("div", { class: "first" },
          el("p", { class: "lead", text: o.line }),
          el("dl", null, el("dt", { class: "title", text: o.livedTitle }), pairs(o.lived.map((p) => [p.place, p.unit ? p.value + " " + p.unit : p.caption + ", " + p.value]))),
          el("dl", null, el("dt", { class: "title", text: o.languagesTitle }), pairs(o.languages.map((l) => [l.name, l.level]))))),
        device()];
    },

    thesis() {
      const t = story.thesis, [ecg, wavelet, gan] = t.stations, state = { rhythm: "af", progress: 0 };
      // The trace unfolds as it comes into view.
      const stage = signal.unfolding(state), note = el("p", { class: "small muted" }), beat = el("p", { class: "muted" });
      const tell = () => { beat.textContent = state.rhythm === "af" ? t.strip.afNote : t.strip.normalNote; };
      const flat = el("div", null, el("h3", { text: ecg.title }), el("p", { class: "muted", text: ecg.detail }), beat), deep = el("div", { class: "off" }, el("h3", { text: wavelet.title }), el("p", { class: "muted", text: wavelet.detail }), el("p", { class: "muted", text: t.transform.figures.map((f) => f.value + " " + f.caption.replace(/\n/g, " ").toLowerCase()).join(", ") + "." }));
      const held = el("div", { class: "held" }, stage.nodes, el("div", { class: "say" }, flat, deep),
        el("div", { class: "foot" }, tabs([{ id: "normal", title: t.strip.normal }, { id: "af", title: t.strip.af }], state.rhythm, (id) => { state.rhythm = id; tell(); stage.wake(); }), note));
      const hold = el("div", { class: "unfold" }, held);
      let open = null;
      const unfold = () => {
        const r = hold.getBoundingClientRect(); state.progress = clamp((innerHeight * 0.62 - r.top) / (innerHeight * 0.75)); stage.wake();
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
        head(t.headline, true), lead(t.context), zoom(),
        el("div", { class: "verdict" }, t.figures.map((f) => figure(f, "")), link(t.repoLabel, t.repoUrl)), hold,
        el("div", { class: "pair" }, el("div", null, el("h3", { text: words.fakes }), el("p", { class: "muted", text: gan.detail }), el("p", { class: "muted", text: g.finding })),
          el("div", null, el("div", { class: "epoch" }, shots), el("div", { class: "scrub" }, play, slider, at), el("p", { class: "small muted", text: g.caption }))),
        el("div", { class: "pair" }, el("div", null, el("h3", { text: words.trial }), el("p", { class: "muted", text: t.finding }), el("p", { class: "strong", text: c.baselineTitle }), el("p", { class: "muted", text: c.baseline })),
          el("div", null, el("div", { class: "scores" }, rows), el("div", { class: "legend small" }, [["real", c.real], ["fake", c.synthetic], ["best", words.difference]].map(([k, name]) => el("span", null, el("i", { class: k }), name))), el("p", { class: "small muted", style: "margin-top:12px", text: c.caption }))),
      ];
    },

    icai() {
      const all = ROOMS.lab.finds[0], shelf = icai.shelf("subjects", photo.LIST.subjects, "The shelves in the lab, with one book for each subject of the degree");
      return [head(ROOMS.lab.title, true), lead(story.icai.note), icai.bench(), icai.course(),
        el("div", { class: "row" }, el("div", { class: "c8" }, shelf.box), el("div", { class: "c4" }, say(all, shelf.row, shelf.say)))];
    },

    desk() {
      const d = story.desk, [trick, night, tests, roles] = ROOMS.study.stops, told = state(), pic = photo.picture("trick", "A machine on a desk by the sea: emails travel along a belt through three gates"), mails = window.AGENTS.emails;
      const clips = mails.map((_, i) => photo.clip(pic.box, "trick" + i, (t) => write(told, t))), buttons = mails.map((m, i) => chip(m.name, () => run(i), false)), yes = chip("Yes, add it", () => { yes.hidden = true; clips[3].play(null); }); yes.hidden = true; yes.classList.add("main"); write(told, "Pick an email.");
      const run = (i) => { buttons.forEach((b, k) => b.setAttribute("aria-pressed", String(k === i))); yes.hidden = true; const c = clips[i]; c.marks.ask ? c.play(0, c.marks.ask, () => { yes.hidden = false; }) : c.play(0); };
      const film = (name, alt, label) => { const p = photo.picture(name, alt, "(max-width: 820px) 100vw, 60vw"), c = photo.clip(p.box, name); return [p.box, chip(label, () => c.play(0))]; }, [nightBox, nightRun] = film("night", "The screen in the study, with the brief for the morning", "Run the night"), [testBox, testRun] = film("tests", "Eleven envelopes in a rack, one for each invented email", "Run the test");
      return [head(ROOMS.study.title, true), el("div", { class: "wide play" }, pic.box),
        el("article", { class: "stop" }, el("div", null, el("h3", { text: trick.title }), trick.text.map((t) => el("p", { text: t }))), el("div", null, el("div", { class: "tabs" }, buttons), told, yes), el("div", null, window.AGENTS.talk.slice(1).map(([, t]) => el("p", { class: "muted", text: t })), dive.button(trick.dive))),
        el("div", { class: "row" }, el("div", { class: "c7" }, nightBox), el("div", { class: "c5" }, say(night, nightRun))), desk.build(),
        el("div", { class: "row turn" }, el("div", { class: "c5" }, say(tests, testRun)), el("div", { class: "c7" }, testBox)),
        el("div", { class: "row" }, el("div", { class: "c7" }, photo.picture("roles", "An armchair, a notebook and a pen in the study", "(max-width: 820px) 100vw, 60vw").box), el("div", { class: "c5" }, say(roles))),
        el("details", { class: "more" }, el("summary", { text: "What I learned building it" }), el("div", { class: "cols learned" }, d.learned.map((l) => el("div", null, el("h4", { text: l.title }), el("p", { class: "muted", text: l.detail })))))];
    },

    tutoring() {
      const R = ROOMS.room, [rowing, medals, sports, pi, chess, board, globe, giving] = R.stops, half = "(max-width: 820px) 100vw, 60vw", tile = (size, box, s, ...controls) => el("figure", { class: size }, box, el("figcaption", null, say(s, controls)));
      const pic = (name, alt) => photo.picture(name, alt, half), row = (...b) => el("div", { class: "tabs" }, b);
      // Medals: a ring around the ones for each sport.
      const M = photo.LIST.medals, wall = pic("medals", "Medals hang from a rail on the bedroom wall"), rings = M.at.map(([k, x, y]) => el("i", { class: "ring", "data-k": k, style: `left:${x * 100}%;top:${y * 100}%` })), sport = state(), pick = (k) => { sorts.forEach((b, n) => b.setAttribute("aria-pressed", String(n === k))); wall.show(k === M.chips.length - 1 ? "trophies" : "medals"); rings.forEach((r) => r.classList.toggle("on", +r.dataset.k === k && k < M.chips.length - 1)); write(sport, M.chips[k][1]); }, sorts = M.chips.map(([name], k) => chip(name, () => pick(k), false)); wall.box.append(...rings); write(sport, "Pick a sport to see which are which.");
      const corner = pic("sports", "Skis, golf clubs, a skateboard and a football in the corner of the bedroom"), moves = [["Kickflip", "kickflip"], ["Ski 360", "ski"], ["Putt", "putt"], ["Football", "football"]].map(([label, name]) => { const c = photo.clip(corner.box, name); return chip(label, () => c.play(0)); });
      const desk2 = pic("pi", "A laptop and a Raspberry Pi on the desk"), piSay = state(), hi = photo.clip(desk2.box, "hi", (t) => write(piSay, t));
      // Chess: one press, one move.
      const table = pic("chess", "A chess board in the middle of a game"), chessSay = state(), game = photo.clip(table.box, "chess"); let n = 0; const told = () => write(chessSay, n > 32 ? "Checkmate." : n ? `Move ${Math.ceil(n / 2)} of 17` : ""), move = () => { const was = n ? game.marks[n] : game.marks.start; if (n > 32) return again(); n++; game.play(was, game.marks[n], n > 32 ? told : null); if (n < 33) told(); }, again = () => { n = 0; game.play(0, game.marks.start); told(); };
      const white = pic("board", "A whiteboard: why is the area under a curve an integral?"), boardSay = state(), bars = photo.clip(white.box, "board", (t) => write(boardSay, t)); let step = 0; const thin = chip("Make them thinner", () => { step = step > 3 ? 0 : step + 1; bars.play(step ? bars.marks[step - 1] : 0, bars.marks[step]); write(thin, step > 3 ? "Start again" : "Make them thinner"); }); write(boardSay, photo.LIST.clips.board.says[0][1]);
      // The globe turns one way round: Madrid, Basel, Brussels, Madrid.
      const ball = pic("globe", "A globe on the desk, with pins in Madrid, Basel and Brussels"), turn = photo.clip(ball.box, "globe"); let at = 0; const cities = ["Madrid", "Basel", "Brussels"].map((c, k) => chip(c, () => { cities.forEach((b, i) => b.setAttribute("aria-pressed", String(i === k))); const to = turn.marks[c]; if (to === at || (!at && c === "Madrid")) return; if (to > at) turn.play(at, to); else turn.play(at, turn.end, () => turn.play(0, to, null, 1.5), 1.5); at = to === turn.end ? 0 : to; }, c === "Madrid"));
      const old = R.finds[0], shelf = icai.shelf("stories", photo.LIST.stories, "A bookshelf with old stories, history and novels", "Press a book to take it out.");
      const room = photo.picture("bedroom", "A bedroom with medals, skis, golf clubs, a chess board and a window onto a forest"), light = tabs([{ id: "light", title: "Day" }, { id: "dark", title: "Night" }], look.scheme, (scheme) => look.set({ scheme }), "Time of day"); look.onChange(() => light.mark(look.scheme)); room.box.append(light);
      return [head(R.title, true), el("div", { class: "wide" }, room.box),
        el("div", { class: "album" }, tile("c5", pic("rowing", "A framed gold medal: Swiss champion, rowing, under 17, 2019").box, rowing), tile("c7", wall.box, medals, row(sorts), sport), tile("c7", corner.box, sports, row(moves)), tile("c5", table.box, chess, row(chip("Next move", move), chip("Start again", again)), chessSay),
          tile("c5", desk2.box, pi, row(chip("Say hi", () => hi.play(0))), piSay), tile("c7", white.box, board, row(thin), boardSay), tile("c4", ball.box, globe, row(cities)), tile("c4", pic("giving", "A cork board with four notes").box, giving), tile("c4", shelf.box, old, shelf.row, shelf.say))];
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
