"use strict";
/* The way through the portfolio: one chapter on stage at a time, a map to jump around, and a two-minute tour. */
(() => {
  const $ = (q) => document.querySelector(q), body = document.body, stage = $("#stage"), veil = $("#veil"), atlas = $("#atlas"), tour = $("#tour"), still = matchMedia("(prefers-reduced-motion: reduce)");
  const PLACES = [
    { id: "opening", name: "Start", line: "One device, four layers", alone: true },
    { id: "lab", name: "ICAI projects", line: "Four machines to play with" },
    { id: "thesis", name: "Thesis", line: "From a hospital bed into a neural network", alone: true },
    { id: "study", name: "AI literacy", line: "Try to trick my AI" },
    { id: "room", name: "Outside the lab", line: "Rowing, medals, teaching" }
  ], index = (id) => PLACES.findIndex((p) => p.id === id);
  if (!document.createElement("canvas").getContext("webgl2")) { location.replace($("#flat").getAttribute("href")); return; }
  // What the tour shows: chapter, stop, seconds.
  const TOUR = [["opening", null, 9], ["lab", 1, 8], ["lab", 2, 8], ["lab", 3, 8], ["thesis", 0, 6], ["thesis", 3, 8], ["thesis", 6, 9], ["thesis", 8, 8], ["study", 1, 11], ["study", 2, 9], ["room", 1, 7], ["room", 2, 7], ["room", 6, 7], ["room", 7, 7]];
  let now = -1, frame = null, day = null, waiting = null, stop = 0, going = 0, slow = 0, lost = 0; const late = veil.querySelector("a"), plain = () => location.replace($("#flat").getAttribute("href")); const post = (m) => frame?.contentWindow?.postMessage(m, "*");

  const dots = PLACES.map((p, i) => { const b = document.createElement("button"); b.type = "button"; b.dataset.name = p.name; b.setAttribute("aria-label", p.name); b.onclick = () => { halt(); go(i); }; $("#way span").append(b); return b; });
  const cards = PLACES.map((p, i) => { const li = document.createElement("li"), b = document.createElement("button"), img = document.createElement("img"), t = document.createElement("b"), s = document.createElement("span"); b.type = "button"; img.src = `shots/${p.id}.jpg`; img.alt = ""; img.loading = "lazy"; t.textContent = p.name; s.textContent = p.line; b.append(img, t, s); b.onclick = () => { halt(); map(false); go(i); }; li.append(b); $("#atlas ol").append(li); return b; });
  function map(on) { atlas.hidden = !on; $("#open").setAttribute("aria-expanded", String(on)); stage.inert = $("#way").inert = on; if (on) cards[Math.max(0, now)].focus({ preventScroll: true }); else frame?.contentWindow?.focus(); }
  $("#open").onclick = () => map(true); $("#shut").onclick = () => map(false); addEventListener("keydown", (e) => { if (e.key === "Escape" && !atlas.hidden) map(false); else if (e.key === "m" && atlas.hidden) map(true); });

  // One chapter leaves behind the curtain, the next one lifts it when it has loaded.
  function go(i, at = 0) {
    if (i < 0 || i >= PLACES.length) return i > 0 ? map(true) : null; if (i === now) { post(i ? { go: at } : { back: 1 }); return; } const p = PLACES[i], my = ++going; now = i; stop = at; dots.forEach((b, j) => b.setAttribute("aria-current", String(j === i))); cards.forEach((b, j) => b.setAttribute("aria-current", String(j === i))); body.classList.toggle("alone", !!p.alone);
    veil.querySelector("h2").textContent = i ? p.name : "José Alberto Buendía"; veil.querySelector("p").textContent = p.line; veil.classList.add("on"); clearTimeout(slow); late.hidden = true; document.title = (i ? p.name + " · " : "") + "José Alberto Buendía"; if (location.hash.slice(1).split("/")[0] !== p.id) history[location.hash ? "pushState" : "replaceState"](null, "", "#" + p.id);
    setTimeout(() => { if (my !== going) return; frame?.remove(); frame = document.createElement("iframe"); frame.title = p.name; frame.allow = "fullscreen"; frame.src = p.id + ".html" + (day === null ? "" : day ? "?light" : "?dark"); waiting = { my, at }; stage.append(frame); slow = setTimeout(() => { late.hidden = !waiting; }, 9000); }, still.matches ? 0 : 320);
  }
  addEventListener("message", (e) => {
    const m = e.data; if (!m || !frame || e.source !== frame.contentWindow) return;
    if (m.failed || (m.lost && ++lost > 3)) return plain(); if (m.lost) { const i = now, at = stop; now = -1; go(i, at); return; } // The browser took the graphics back: open the same place again.
    if (m.ready && waiting) { const { at } = waiting; waiting = null; if (at) post({ go: at, jump: true }); setTimeout(() => veil.classList.remove("on"), at ? 350 : 60); if (atlas.hidden) frame.contentWindow.focus(); ahead(); }
    if (m.stop != null) { stop = m.stop; if (!touring) history.replaceState(null, "", "#" + PLACES[now].id + (stop ? "/" + stop : "")); } if (m.day != null) day = m.day; if (m.open) go(index(m.open)); if (m.opening) halt(); if (m.leave) { halt(); go(now + m.leave, 0); } if (m.map) map(true); if (m.focus && !m.auto) halt();
  });
  // Fetches the next chapter while you look at this one.
  const asked = new Set(); function ahead() { if (location.protocol === "file:") return; setTimeout(async () => { const p = PLACES[now + 1]; if (!p || asked.has(p.id)) return; asked.add(p.id); const t = await (await fetch(p.id + ".html")).text(); for (const [, u] of t.matchAll(/<script src="([^"]+)"/g)) { const l = document.createElement("link"); l.rel = "prefetch"; l.href = u; l.as = "script"; document.head.append(l); } }, 1800); }

  // ---------- The tour.
  let touring = null; function halt() { if (!touring) return; clearInterval(touring); touring = null; tour.hidden = true; }
  $("#two").onclick = () => { map(false); halt(); let k = -1, left = 0, past = 0; const all = TOUR.reduce((s, t) => s + t[2], 0); tour.hidden = false; touring = setInterval(() => { if (waiting || veil.classList.contains("on")) return; left -= 0.1; if (k >= 0) past += 0.1; tour.style.setProperty("--done", (past / all).toFixed(3)); if (left > 0) return; if (++k >= TOUR.length) { halt(); map(true); return; } const [id, at, s] = TOUR[k]; left = s; if (PLACES[now].id !== id) go(index(id), at || 0); else post(at === null ? { back: 1, apart: 1 } : { go: at }); }, 100); };
  tour.querySelector("button").onclick = halt;

  const read = () => { const [id, at] = location.hash.slice(1).split("/"); return [Math.max(0, index(id)), +at || 0]; }; addEventListener("popstate", () => { const [i, at] = read(); go(i, at); }); go(...read()); window.SHELL = { go, map, get now() { return now; }, get stop() { return stop; } };
})();
