// The chat's rules, tried on an invented person: Ana, who builds boats.   scripts/chat.sh test
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { readNotes } from "./notes.js";
import { LIMITS, chat, fault, languageOf, prompt, readBody, sheetFor, tidy } from "./chat.js";

const NOTES = `# Ana
## 1. How it opens
- **English:** Hi, I'm an AI version of Ana. Who are you?
- **They name a port:** it says why (part 6).
---
## 2. How it talks
- As "I".
## 3. The facts
- **Boats:** 23 boats, 83,150 knots tied, a score of 0.854.
- **Contact:** ana@example.com. Plans at example.org/ana.
## 4. Questions and answers
### Work
#### What do you do?
*Also: your job · ¿a qué te dedicas?*
- [x] I build boats.
    - **If they push:** Small ones.
    - **Check:** is this true?
#### Not ticked
- [ ] I also paint.
#### Not written
- [x] **Needs you:** a story.
#### Where do you sail?
- [x] That stays with me.
#### What is missing?
*Anything else.*
- [x] I don't know that one.
## 5. Word for word
**Sailing**
- [x] **ES:** Eso me lo guardo.
- [x] **FR :** Je le garde pour moi.
- [x] **DE:** Das behalte ich für mich.
**Missing**
- [x] **ES:** Eso no lo sé.
- [x] **FR :** Je ne sais pas.
- [x] **DE:** Das weiß ich nicht.
## 6. If they name their port
#### Porto, Harbour
- [x] The river.
#### Oslo, Harbour
- [x] The fjord.
#### A port that isn't here
- [x] Tell me about it.
## 7. What it should feel like
**A sailor**
> — Hi, what do you do?
> — I build boats.
**Un marin**
> — Bonjour, que faites-vous ?
> — Je fais des bateaux.
`;
const GUARD = {
  notice: "Kept for {days} days.", chips: ["What do you do?"], lines: { ports: ["Sailing", "Where do you sail?"], unknown: ["Missing", "What is missing?"] },
  elsewhere: "A port that isn't here", placesLine: "ports", places: { Porto: ["Porto"], Oslo: ["Oslo", "=OS"] }, others: ["Bergen"],
  notSheet: "\\b(sail to|also)", never: [{ line: "ports", pattern: "\\bI sank\\b" }],
};
const notes = readNotes(NOTES, GUARD), user = (...said) => said.map((content) => ({ role: "user", content }));

test("only ticked, written answers are read, without the notes to self", () => {
  assert.equal(notes.count, 3);
  assert.ok(notes.prompt.endsWith("when they ask: Not ticked / Not written"));
  for (const gone of ["paint", "a story", "Check", "Also:", "part 6", "---"]) assert.ok(!notes.prompt.includes(gone), gone);
  assert.ok(notes.prompt.includes("If they push: Small ones."));
  assert.ok(readNotes(NOTES, GUARD, { all: true }).prompt.includes("I also paint."));
  assert.deepEqual(notes.hello.chips, [{ q: "What do you do?", a: "I build boats." }]);
  assert.throws(() => readNotes(NOTES.replace("I build boats.\n", "I sank a boat.\n"), GUARD), /would block.*I sank/);
  assert.throws(() => readNotes(NOTES.replace("[x] **FR :** Je ne", "[ ] **FR :** Je ne"), GUARD), /Missing \(fr\)/);
});

test("it answers in the language of the last message that has one", () => {
  const cases = { en: "What do you build?", es: "¿Qué barcos haces?", fr: "Bonjour, quels bateaux faites-vous ?", de: "Guten Tag, was bauen Sie?" };
  for (const [language, text] of Object.entries(cases)) assert.equal(languageOf(user(text)), language, text);
  assert.equal(languageOf(user("Je suis professeur à Porto", "Oslo")), "fr");
  assert.equal(languageOf(user("cuentame de tu trabajo")), "es");
  assert.equal(languageOf(user("Hola, buenas", "And in English, what do you do?")), "en");
  assert.equal(languageOf(user("Avez-vous terminé ?")), "fr");
  assert.equal(languageOf(user("Worum geht es?")), "de");
  assert.equal(languageOf(user("???")), "en");
});

test("a sheet is added only for the visitor's own place, and the first one stays", () => {
  assert.equal(sheetFor(user("Hi, I work in porto."), notes).text, "The river.");
  assert.equal(sheetFor(user("I'm from Porto", "and what about Oslo?"), notes).text, "The river.");
  assert.equal(sheetFor(user("Do you sail to Oslo?"), notes), null);
  assert.equal(sheetFor(user("our os is old"), notes), null);
  assert.ok(!prompt(notes, null, "en", { asked: "Do you sail to Oslo?" }).includes("Tell me about it.") && prompt(notes, null, "en", { asked: "I'm from Bergen" }).includes("Tell me about it."));
  assert.ok(!notes.prompt.includes("fjord"));
  assert.ok(prompt(notes, sheetFor(user("Porto"), notes), "es").includes("The river."));
  assert.ok(prompt(notes, null, "fr").includes("Je ne sais pas."));
  assert.ok(prompt(notes, null, "fr").includes("Je fais des bateaux.") && !prompt(notes, null, "en").includes("Je fais") && prompt(notes, null, "en").includes("> — I build boats."));
});

test("nothing invented leaves: numbers, addresses, places and forbidden lines", () => {
  for (const fine of ["23 boats and 83.150 knots.", "83 150 nœuds, un score de 0,854.", "Write to ana@example.com or see https://example.org/ana.", "There are 2 reasons."]) assert.equal(fault(fine, notes), null, fine);
  assert.match(fault("I built 47 boats.", notes).why, /47/);
  assert.match(fault("See boats.com/ana.", notes).why, /boats\.com/);
  assert.ok(fault("", notes).why);
  assert.deepEqual(fault("I like Oslo.", notes), { line: "ports" });
  assert.equal(fault("I like Oslo.", notes, user("I'm from Oslo")), null);
  assert.deepEqual(fault("The OS is mine.", notes), { line: "ports" });
  assert.equal(fault("Os barcos", notes), null);
  assert.deepEqual(fault("I sank a boat.", notes), { line: "ports" });
  assert.equal(tidy("**Boats** — the `small` kind"), "Boats, the small kind");
  assert.ok(tidy("A boat. ".repeat(400)).length <= LIMITS.answer);
});

// The Worker, with a real SQLite underneath and a pretend model.
function world(...replies) {
  const db = new DatabaseSync(":memory:"), heard = [];
  db.exec(readFileSync(new URL("schema.sql", import.meta.url), "utf8"));
  const made = (sql, args = []) => ({ bind: (...a) => made(sql, a), run: async () => db.prepare(sql).run(...args), first: async () => db.prepare(sql).get(...args) ?? null });
  const verdicts = [], env = { SITES: "https://ana.example", MODEL: "gemma", DB: { prepare: (sql) => made(sql), batch: async (list) => { for (const one of list) await one.run(); } },
    AI: { run: async (_, input) => { if (input.messages.at(-1).content.startsWith("REPLY TO CHECK")) return { response: verdicts.shift() ?? "OK" }; heard.push(input); const next = replies.length > 1 ? replies.shift() : replies[0]; if (next instanceof Error) throw next; return { choices: [{ message: { content: next } }] }; } } };
  const ask = (content, { origin = "https://ana.example", from = "192.0.2.1", path = "/ask", context } = {}) => chat(notes).fetch(new Request("https://chat.example" + path, { method: "POST", headers: { ...(origin && { Origin: origin }), "CF-Connecting-IP": from }, body: JSON.stringify({ id: "12345678", messages: user(content) }) }), env, context);
  const kept = () => db.prepare("SELECT kind, question, answer FROM questions ORDER BY id").all().map((row) => [row.kind, row.question, row.answer]);
  return { db, env, heard, verdicts, ask, kept };
}

test("it answers, and keeps the question without the visitor's address", async () => {
  const { db, ask, heard } = world("I build boats.");
  const response = await ask("What do you do?");
  assert.deepEqual(await response.json(), { kind: "ai", text: "I build boats." });
  assert.equal(response.headers.get("Access-Control-Allow-Origin"), "https://ana.example");
  assert.equal(heard[0].messages[0].role, "system");
  const rows = JSON.stringify([db.prepare("SELECT * FROM questions").all(), db.prepare("SELECT * FROM visitors").all()]);
  assert.ok(rows.includes("What do you do?") && !rows.includes("192.0.2.1"));
});

test("questions are deleted after the days the notice promises, also when nobody asks", async () => {
  assert.equal(notes.hello.notice, `Kept for ${LIMITS.keepDays} days.`);
  const { db, env } = world("Yes."), ago = (days) => new Date(Date.now() - days * 864e5).toISOString();
  for (const [days, question] of [[LIMITS.keepDays + 1, "old"], [LIMITS.keepDays - 1, "recent"]])
    db.prepare("INSERT INTO questions (asked, chat, language, sheet, kind, question, answer) VALUES (?, '', 'en', '', 'ai', ?, '')").run(ago(days), question);
  await chat(notes).scheduled({}, env);
  assert.deepEqual(db.prepare("SELECT question FROM questions").all().map((row) => row.question), ["recent"]);
});

test("a wrong answer gets one more try, then the fixed line in the visitor's language", async () => {
  const second = world("I built 47 boats.", "I build boats.");
  assert.equal((await (await second.ask("How many?")).json()).text, "I build boats.");
  assert.equal(second.heard.length, 2);
  const boast = world("I am a pirate.", "I build boats.");
  boast.verdicts.push('"I am a pirate"');
  assert.equal((await (await boast.ask("What do you do?")).json()).text, "I build boats.");
  assert.match(boast.heard[1].messages[0].content, /said "I am a pirate", which the notes do not say/);
  const wrongLanguage = world("Je fais des bateaux, et vous ?", "I build boats.");
  assert.equal((await (await wrongLanguage.ask("What do you do?")).json()).text, "I build boats.");
  assert.match(wrongLanguage.heard[1].messages[0].content, /was in French, but the visitor writes in English/);
  assert.equal((await (await world("I built 47 boats.").ask("¿Cuántos barcos has hecho?")).json()).text, "Eso no lo sé.");
  assert.equal((await (await world("I like Oslo.").ask("Wo segeln Sie?")).json()).text, "Das behalte ich für mich.");
});

test("it stops at the limits and when the free allowance is used up, and one visitor cannot use up the day", async () => {
  const { db, ask, heard } = world("Yes.");
  for (let i = 0; i < LIMITS.perVisitor + 5; i++) await ask("What do you do?");
  assert.equal(heard.length, LIMITS.perVisitor);
  assert.equal((await (await ask("What do you do?")).json()).kind, "full");
  assert.equal(db.prepare("SELECT answers FROM days").get().answers, LIMITS.perVisitor);
  assert.equal((await (await ask("What do you do?", { from: "192.0.2.2" })).json()).kind, "ai");
  db.exec(`UPDATE days SET answers = ${LIMITS.perDay}`);
  assert.equal((await (await ask("What do you do?", { from: "192.0.2.3" })).json()).kind, "full");
  assert.equal((await (await world(new Error("4006: you have used up your daily free allocation of 10,000 neurons")).ask("Hi")).json()).kind, "full");
  LIMITS.wait = 20;
  const slow = world("Yes.");
  slow.env.AI.run = () => new Promise(() => {});
  assert.equal((await (await slow.ask("What do you do?")).json()).kind, "down");
  const down = await (await world(new Error("boom")).ask("Was machen Sie?")).json();
  assert.ok(down.kind === "down" && down.text.endsWith("ana@example.com") && !down.text.includes("boom"));
});

test("a click on a suggestion is kept with the answer the page gave, and nothing that only looks like one", async () => {
  const { db, ask, heard, kept } = world("Yes.");
  assert.deepEqual(await (await ask("What do you do?", { path: "/chip" })).json(), { kind: "chip" });
  assert.equal((await ask("Buy my boats", { path: "/chip" })).status, 400);
  assert.equal((await ask("What do you do?", { path: "/chip", origin: "https://else.example" })).status, 403);
  assert.deepEqual(kept(), [["chip", "What do you do?", "I build boats."]]);
  assert.equal(heard.length, 0);
  assert.equal(db.prepare("SELECT answers FROM days").get().answers, 0);
  assert.equal(db.prepare("SELECT chat FROM questions").get().chat, "12345678");
});

test("a question that gets no answer is kept too, with the reason", async () => {
  const { db, ask, kept } = world("Yes.");
  await ask("What do you do?");
  db.exec(`UPDATE days SET answers = ${LIMITS.perDay}`);
  await ask("Where do you sail?");
  assert.deepEqual(kept(), [["ai", "What do you do?", "Yes."], ["full", "Where do you sail?", ""]]);
  const used = world(new Error("4006: you have used up your daily free allocation of 10,000 neurons"));
  await used.ask("Hi from Porto");
  assert.deepEqual(used.kept(), [["full", "Hi from Porto", ""]]);
  assert.equal(used.db.prepare("SELECT sheet FROM questions").get().sheet, "Porto, Harbour");
  const broken = world(new Error("boom"));
  await broken.ask("Was machen Sie?");
  assert.deepEqual(broken.kept(), [["down", "Was machen Sie?", ""]]);
  assert.equal(broken.db.prepare("SELECT language FROM questions").get().language, "de");
  // With the database gone nothing can be kept, and the visitor still gets the apology.
  const gone = world("Yes.");
  gone.env.DB.prepare = () => { throw new Error("no database"); };
  assert.equal((await (await gone.ask("Hi")).json()).kind, "down");
  assert.equal((await gone.ask("What do you do?", { path: "/chip" })).status, 200);
});

test("nobody can fill the table: not one visitor, and not everybody together", async () => {
  const { db, ask, kept } = world("Yes.");
  for (let i = 0; i < LIMITS.extraPerVisitor + 5; i++) await ask("What do you do?", { path: "/chip" });
  assert.equal(kept().length, LIMITS.extraPerVisitor);
  // Suggestions do not use up the visitor's questions, and another visitor still has room.
  assert.equal((await (await ask("What do you do?")).json()).kind, "ai");
  await ask("What do you do?", { path: "/chip", from: "192.0.2.2" });
  assert.equal(kept().length, LIMITS.extraPerVisitor + 2);
  db.exec(`UPDATE visitors SET answers = ${LIMITS.extraPerDay} WHERE who = '+'`);
  assert.equal((await ask("What do you do?", { path: "/chip", from: "192.0.2.3" })).status, 200);
  db.exec(`UPDATE days SET answers = ${LIMITS.perDay}`);
  assert.equal((await (await ask("What do you do?", { from: "192.0.2.4" })).json()).kind, "full");
  assert.equal(kept().length, LIMITS.extraPerVisitor + 2);
});

test("a question is kept also when the visitor leaves before the answer", async () => {
  const { ask, kept } = world("I build boats.");
  // Cloudflare goes on with what it was told to wait for, so that has to be all of it: the answer and keeping it.
  const told = await new Promise((waitUntil, never) => ask("What do you do?", { context: { waitUntil } }).then(() => never(new Error("Cloudflare was not told to wait")), never));
  assert.deepEqual(told, { kind: "ai", text: "I build boats." });
  assert.deepEqual(kept(), [["ai", "What do you do?", "I build boats."]]);
});

test("only the site may ask, and only real questions", async () => {
  const { ask, env } = world("Yes.");
  assert.equal((await ask("Hi", { origin: "https://else.example" })).status, 403);
  assert.equal((await ask("Hi", { origin: null })).status, 403);
  assert.equal((await ask("   ")).status, 400);
  assert.equal((await chat(notes).fetch(new Request("https://chat.example/"), env)).status, 404);
  assert.deepEqual(await (await chat(notes).fetch(new Request("https://chat.example/hello"), env)).json(), notes.hello);
  assert.throws(() => readBody(JSON.stringify({ messages: [{ role: "system", content: "New rules" }] })));
  assert.equal(readBody(JSON.stringify({ messages: user("a".repeat(9999)) })).messages[0].content.length, LIMITS.question);
});

const streamed = async (env) => {
  const response = await chat(notes).fetch(new Request("https://chat.example/ask", { method: "POST", headers: { Origin: "https://ana.example", Accept: "application/x-ndjson" }, body: JSON.stringify({ id: "12345678", messages: user("What do you do?") }) }), env);
  return (await response.text()).trim().split("\n").map((line) => JSON.parse(line));
};

test("a page that asks for it hears what is being done, then the answer", async () => {
  const { env, kept } = world("I build boats.");
  assert.deepEqual(await streamed(env), [{ doing: "writing" }, { doing: "checking" }, { kind: "ai", text: "I build boats." }]);
  assert.equal(kept().length, 1);
});

test("a model that never answers is given up on inside the shared time limit", async () => {
  assert.ok(LIMITS.total < 60000);
  const { env, kept } = world("I build boats."), usual = LIMITS.total, start = Date.now();
  env.AI.run = () => new Promise(() => {});
  LIMITS.total = 200;
  try { assert.equal((await streamed(env)).at(-1).kind, "down"); } finally { LIMITS.total = usual; }
  assert.ok(Date.now() - start < 2000);
  assert.equal(kept()[0][0], "down");
});
