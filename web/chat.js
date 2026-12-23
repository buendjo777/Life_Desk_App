"use strict";
/* "Ask my AI": one field at the bottom of the page. chat/ holds the part that answers; the page only shows it, as plain text.
   CHAT is that part's address. It works on the live address only; on this Mac, scripts/preview.sh shows it at /?chat. */
(() => {
  const CHAT = "https://about-jose-chat.buendjo777.workers.dev";
  const { story, el, shape, icon, still, signal, chapters, go, live } = AJ;
  const trying = /^(localhost|127\.0\.0\.1)$/.test(location.hostname) && new URLSearchParams(location.search).has("chat"), at = trying ? location.origin : live ? CHAT : "";
  if (!at) return;
  const OFF = "I can't answer right now. My email is in the last chapter.", MOST = 500;
  const LINK = /(https?:\/\/[^\s)]+|[\w.+-]+@[\w-]+(?:\.[\w-]+)+|\b(?:[\w-]+\.)+(?:com|org|io)\/[^\s)]+)/;
  // The conversation lasts as long as the tab does, also over a reload.
  const kept = (() => { try { return JSON.parse(sessionStorage.getItem("chat")) || {}; } catch { return {}; } })();
  const id = kept.id || Array.from(crypto.getRandomValues(new Uint8Array(8)), (b) => b.toString(16).padStart(2, "0")).join(""), told = kept.told || [];
  const keep = () => { try { sessionStorage.setItem("chat", JSON.stringify({ id, told })); } catch {} };
  let hello = null, asked = null, busy = false;

  // ---------- The robot. Its eyes follow the pointer, look down while the visitor types, and read from side to side while it thinks.
  const head = shape("g", { class: "head" },
    shape("path", { class: "stem", d: "M20 10V5.5" }), shape("circle", { class: "body", cx: 20, cy: 4.5, r: 2.8 }), shape("rect", { class: "body", x: 2, y: 18, width: 5, height: 9, rx: 2.5 }), shape("rect", { class: "body", x: 33, y: 18, width: 5, height: 9, rx: 2.5 }),
    shape("rect", { class: "body", x: 5.5, y: 9.5, width: 29, height: 25, rx: 9 }), shape("rect", { class: "face", x: 9.5, y: 13.5, width: 21, height: 17, rx: 6 }));
  const eyes = shape("g", { class: "look" }, shape("g", { class: "eyes" }, shape("circle", { cx: 15.6, cy: 20.3, r: 2.4 }), shape("circle", { cx: 24.4, cy: 20.3, r: 2.4 })), shape("path", { class: "smile", d: "M16.4 25.3q3.6 2.6 7.2 0" }));
  head.append(eyes);
  const robot = shape("svg", { class: "robot", viewBox: "0 0 40 40", "aria-hidden": "true" }, head);
  const nod = () => { robot.classList.remove("nod"); void robot.getBoundingClientRect(); robot.classList.add("nod"); };
  if (!still.matches) addEventListener("pointermove", (e) => {
    const r = robot.getBoundingClientRect(), x = e.clientX - r.left - 20, y = e.clientY - r.top - 22, far = Math.hypot(x, y) || 1, reach = Math.min(1, far / 60) * 1.9;
    eyes.style.transform = "translate(" + (x / far * reach).toFixed(2) + "px," + (y / far * reach).toFixed(2) + "px)";
  }, { passive: true });

  // ---------- The dock.
  const notice = el("p", { class: "small muted" }), more = el("div", { class: "more" }), left = el("div", { class: "left small muted", "aria-live": "polite" });
  const talk = el("div", { class: "talk", role: "log", "aria-live": "polite", tabindex: "0", "aria-label": "Conversation" });
  const box = el("input", { type: "text", maxlength: MOST, autocomplete: "off", enterkeyhint: "send", placeholder: "Ask my AI", "aria-label": "Ask my AI a question", onfocus: () => show(true), onclick: () => show(true) });
  const send = el("button", { class: "send", "aria-label": "Send", "aria-disabled": "true" }, icon("send"));
  const type = () => { const room = MOST - box.value.length; send.setAttribute("aria-disabled", String(!box.value.trim() || busy)); left.classList.toggle("on", room < 80); left.textContent = room < 80 ? room + " characters left" : ""; if (box.value && !still.matches) eyes.style.transform = "translate(1.2px, 1.8px)"; };
  box.addEventListener("input", type);
  const form = el("form", { onsubmit: (e) => { e.preventDefault(); const text = box.value.trim(); if (!text) { box.placeholder = "Write a question first"; show(true); box.focus(); } else ask(text); } }, robot, box, send);
  const dock = el("div", { id: "dock", role: "region", "aria-label": "Ask my AI", onkeydown: (e) => { if (e.key === "Escape" && dock.classList.contains("open")) { e.stopPropagation(); show(false); } } },
    el("div", { class: "sheet" }, el("div", { class: "inner" }, el("div", { class: "top" }, notice, el("button", { class: "shut", type: "button", "aria-label": "Close", onclick: () => show(false) }, icon("close"))), talk, left)), form);
  document.body.append(dock);
  // A click on the page puts it away; the conversation stays.
  addEventListener("pointerdown", (e) => { if (!dock.contains(e.target)) show(false); });

  // Links in an answer are made here, from its plain text. A new answer arrives word by word.
  function pieces(text, fresh) {
    let count = 0;
    const word = (part) => fresh && !still.matches ? part.split(/(?<=\s)/).map((w) => el("span", { class: "w", style: "animation-delay:" + Math.min(count++ * 24, 1800) + "ms", text: w })) : [part];
    return text.split(LINK).flatMap((part, i) => {
      if (i % 2 === 0) return part ? word(part) : [];
      const bare = part.replace(/[.,;:!?]+$/, ""), mail = bare.includes("@");
      return [el("a", { href: mail ? "mailto:" + bare : bare.replace(/^(?!https?:)/, "https://"), target: mail ? null : "_blank", rel: "noopener", text: bare }), part.slice(bare.length)];
    });
  }
  const down = (node) => talk.scrollTo({ top: node ? Math.max(0, node.offsetTop - talk.offsetTop - 60) : talk.scrollHeight, behavior: still.matches ? "auto" : "smooth" });
  function say(text, { mine, fresh, extra } = {}) {
    const line = el("div", { class: "said" + (mine ? " mine" : "") }, mine ? text : pieces(text, fresh));
    talk.append(line);
    // An answer that names a chapter gets a button that goes there.
    const chapter = mine || !/chapter|chapitre|cap[ií]tulo|kapitel/i.test(text) ? -1 : chapters.findIndex((name) => new RegExp("\\b" + story[name].rail + "\\b").test(text));
    const buttons = [chapter >= 0 ? el("button", { class: "tab", type: "button", text: "Go to " + story[chapters[chapter]].rail, onclick: () => { show(false); go(chapter); } }) : null, extra].filter(Boolean);
    if (buttons.length) talk.append(el("div", { class: "act" }, buttons));
    if (!mine && more.childElementCount) talk.append(more);
    // A long answer is read from its top.
    down(mine ? null : line);
    return line;
  }

  // The answer comes as lines of JSON, first what it is doing, then the text; or, from an older version, as one piece of JSON.
  async function fetchAnswer(tell) {
    const response = await fetch(at + "/ask", { method: "POST", headers: { "Content-Type": "application/json", Accept: "application/x-ndjson" }, body: JSON.stringify({ id, messages: told.slice(-40) }), signal: AbortSignal.timeout(60000) });
    if (!/ndjson/.test(response.headers.get("Content-Type") || "")) return (await response.json()).text;
    const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
    let rest = "", text = "";
    for (;;) {
      const { value, done } = await reader.read();
      const lines = (rest + (value || "")).split("\n"); rest = done ? "" : lines.pop();
      for (const line of lines) if (line.trim()) { const said = JSON.parse(line); if (said.doing) tell(said.doing); if (said.text) text = said.text; }
      if (done) return text;
    }
  }
  const DOING = { writing: "Writing…", checking: "Checking it against my notes…", again: "Writing it again…" };
  async function ask(text, ready) {
    if (!text || busy) return;
    busy = true; asked = text; box.value = ""; box.placeholder = "Ask something else"; more.remove(); show(true);
    const mine = say(text, { mine: true }); told.push({ role: "user", content: text });
    let answer = ready;
    // A suggestion is answered by the page itself; the click is only written down with the other questions.
    if (ready) fetch(at + "/chip", { method: "POST", keepalive: true, body: JSON.stringify({ id, messages: [{ role: "user", content: text }] }) }).catch(() => {});
    else {
      const state = { clean: false }, doing = el("span", { text: DOING.writing }), wait = el("div", { class: "wait", role: "status" }, signal.voice(state), doing);
      talk.append(wait); down(); robot.classList.add("thinking"); type();
      try { answer = await fetchAnswer((what) => { doing.textContent = DOING[what] || DOING.writing; state.clean = what === "checking"; }); } catch {}
      wait.remove(); robot.classList.remove("thinking");
    }
    busy = false; type();
    if (answer) { told.push({ role: "assistant", content: answer }); say(answer, { fresh: true }); nod(); }
    else { told.pop(); const off = say(OFF, { extra: el("button", { class: "tab", type: "button", text: "Try again", onclick: (e) => { if (busy) return; e.currentTarget.parentNode.remove(); off.remove(); mine.remove(); ask(asked); } }) }); }
    keep();
  }
  let sorry = null;
  async function show(open) {
    if (dock.classList.contains("open") === open) return;
    dock.classList.toggle("open", open);
    if (!open) { box.blur(); return; }
    if (hello) return;
    hello = {}; nod();
    try { hello = await (await fetch(at + "/hello")).json(); } catch { hello = null; if (!told.length) sorry ??= say(OFF); return; }
    sorry?.remove(); sorry = null;
    notice.textContent = hello.notice;
    const spoken = new Set(told.map((m) => m.content));
    more.append(...hello.chips.filter((chip) => !spoken.has(chip.q)).map((chip) => el("button", { type: "button", text: chip.q, onclick: (e) => { if (!busy) { e.currentTarget.remove(); ask(chip.q, chip.a); } } })));
    // A question asked before this arrived needs no greeting any more.
    if (!told.length) { told.push({ role: "assistant", content: hello.greeting }); say(hello.greeting, { fresh: true }); }
  }
  told.forEach((m) => say(m.content, { mine: m.role === "user" }));   // the conversation so far, after a reload
  if (location.hash === "#ask") show(true);   // from the map of the 3D portfolio
  // On a phone the dock fills what the keyboard leaves free.
  const seen = window.visualViewport, measure = () => dock.style.setProperty("--seen", seen.height + "px");
  seen?.addEventListener("resize", measure); if (seen) measure();
})();
