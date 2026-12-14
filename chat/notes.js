// Turns the private notes into what the chat reads:  node chat/notes.js <folder> <out.json> [--all]
// Only ticked answers get in. --all is for trying it out: every written answer, ticked or not.
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { LIMITS, fault, languageOf } from "./chat.js";

const TODO = /\*\*(Check|Needs you):\*\*/;
const strip = (text) => text.split("\n").filter((line) => !TODO.test(line) && !/^---\s*$/.test(line)).join("\n").replace(/ \(part \d\)/g, "").replace(/\n{3,}/g, "\n\n").trim();

// "#### Question", an italic line ("Also: ..."), "- [x] Answer", then indented "**If they push:** ..." lines.
export function entries(part, all) {
  return part.split(/^#### /m).slice(1).map((block) => {
    const [title, ...lines] = block.split("\n");
    const italic = lines.find((line) => /^\*[^*].*\*\s*$/.test(line))?.trim().slice(1, -1) ?? "", also = italic.startsWith("Also:");
    const main = lines.map((line) => line.match(/^- \[( |x)\] (.+)$/i)).find(Boolean);
    return {
      title: title.trim(), also: also ? italic.slice(5).split("·").map((s) => s.trim()) : [], about: also ? "" : italic,
      text: main?.[2] ?? "", ready: Boolean(main) && !TODO.test(main[2]) && (all || main[1] !== " "),
      more: lines.filter((line) => /^\s+- \*\*/.test(line) && !TODO.test(line)).map((line) => line.replace(/^\s+- /, "").replaceAll("**", "")),
    };
  });
}

// "**Name**", then one "- [x] **ES:** ..." line per language.
function fixedLines(part, all) {
  const said = {};
  let name = "";
  for (const line of part.split("\n")) {
    name = line.match(/^\*\*(.+)\*\*\s*$/)?.[1] ?? name;
    const found = line.match(/^- \[( |x)\] \*\*(ES|FR|DE)\s?:\*\* (.+)$/i);
    if (found && (all || found[1] !== " ")) (said[name] ??= {})[found[2].toLowerCase()] = found[3];
  }
  return said;
}

export function readNotes(markdown, guard, { all = false } = {}) {
  const part = Object.fromEntries(markdown.split(/^## (?=\d)/m).slice(1).map((p) => [p[0], p.slice(p.indexOf("\n") + 1)]));
  const every = entries(part[4], all), answers = every.filter((a) => a.ready), open = every.filter((a) => !a.ready).map((a) => a.title), places = entries(part[6], all).filter((a) => a.ready), said = fixedLines(part[5], all);
  const missing = [], find = (title, list = answers) => list.find((a) => a.title === title)?.text ?? (missing.push(title), "");
  const lines = Object.fromEntries(Object.entries(guard.lines).map(([key, [name, question]]) => {
    for (const language of ["es", "fr", "de"]) if (!said[name]?.[language]) missing.push(`${name} (${language})`);
    return [key, { en: find(question), ...said[name] }];
  }));
  const notes = {
    hello: { greeting: part[1].match(/\*\*English:\*\* (.+)/)[1], notice: guard.notice.replace("{days}", LIMITS.keepDays), chips: guard.chips.map((q) => ({ q, a: find(q) })) },
    prompt: [
      "# How the conversation opens\n" + strip(part[1]), "# How I talk\n" + strip(part[2]), "# Facts about me\n" + strip(part[3]),
      "# My answers\n" + answers.map((a) => [`Q: ${a.title}${a.about ? ` (${a.about})` : ""}`, `A: ${a.text}`, ...a.more.map((m) => `   ${m}`)].join("\n")).join("\n\n"),
      open.length ? `# Not answered here\nSay that you don't know and give the email, without guessing, when they ask: ${open.join(" / ")}` : "",
    ].filter(Boolean).join("\n\n"),
    // One example chat per language: a model copies the language of any other.
    samples: Object.fromEntries(part[7].split(/^\*\*.+\*\*\s*$/m).slice(1).map((text) => [languageOf([{ role: "user", content: text }]), strip(text)])),
    words: Object.fromEntries(["es", "fr", "de"].map((language) => [language, Object.entries(said).filter(([, by]) => by[language]).map(([name, by]) => [name, by[language]])])),
    lines, elsewhere: find(guard.elsewhere, places), email: part[3].match(/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/)[0],
    sheets: places.flatMap((p) => { const key = Object.keys(guard.places).find((name) => p.title.startsWith(name)); return key ? [{ name: p.title, names: guard.places[key], text: p.text }] : []; }),
    guard: { notSheet: guard.notSheet, never: guard.never, names: [...Object.values(guard.places).map((names) => ({ names, line: guard.placesLine })), ...guard.others.map((name) => ({ names: [name], line: guard.placesLine }))] },
    count: answers.length,
  };
  // The checks must let the person's own words through, also after they edit them.
  const own = [...answers.flatMap((a) => [a.text, ...a.more]), ...Object.values(notes.words).flat().map(([, text]) => text)].filter((text) => fault(text, notes));
  own.push(...notes.sheets.filter((s) => fault(s.text, notes, [{ role: "user", content: s.names[0] }], s)).map((s) => s.text));
  if (own.length) throw new Error("The checks would block these answers: " + own.map((text) => `"${text.slice(0, 70)}..."`).join("; "));
  if (missing.length) throw new Error("Not ready yet. Tick or write these first: " + [...new Set(missing)].join("; "));
  return notes;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [folder, out, flag] = process.argv.slice(2), read = (name) => readFileSync(join(folder, name), "utf8");
  const notes = readNotes(read("Chat answers.md"), JSON.parse(read("Chat guard.json")), { all: flag === "--all" });
  writeFileSync(out, JSON.stringify(notes));
  console.log(`${notes.count} answers, ${notes.sheets.length} sheets, about ${Math.round(notes.prompt.length / 3.9)} tokens to read`);
}
