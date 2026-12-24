// The page straight from web/, with today's words from about/story.json and a pretend chat: nothing is built, nothing leaves this Mac.
//   node scripts/preview.mjs [port]        then http://localhost:8790/  or  /?chat
// The 3D portfolio, as it was last built into docs/, is at http://localhost:8790/site/
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { dirname, extname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), ".."), port = Number(process.argv[2] ?? 8790), pause = (ms) => new Promise((done) => setTimeout(done, ms));
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css", ".jpg": "image/jpeg", ".png": "image/png", ".avif": "image/avif", ".mp4": "video/mp4" };
const hello = {
  greeting: "Hi, this is a pretend chat to try the page. Nothing here comes from the notes.", notice: "Pretend chat, only on this Mac.",
  chips: [{ q: "What does a suggestion look like?", a: "Like this: the page already has the answer. Example addresses such as someone@example.com become links." }, { q: "How long can an answer be?", a: "Two to four short sentences. ".repeat(12).trim() }],
};
// A film is asked for in parts, so a reader can jump inside it. The website's host does the same.
const send = (request, response, name, file) => {
  const head = { "Content-Type": TYPES[extname(name)] ?? "application/octet-stream", "Cache-Control": "no-store", "Accept-Ranges": "bytes" }, ask = /^bytes=(\d+)-(\d*)$/.exec(request.headers.range ?? "");
  if (!ask) return response.writeHead(200, { ...head, "Content-Length": file.length }).end(file);
  const from = Number(ask[1]), to = Math.min(ask[2] ? Number(ask[2]) : Infinity, file.length - 1); if (from > to) return response.writeHead(416, { "Content-Range": `bytes */${file.length}` }).end();
  response.writeHead(206, { ...head, "Content-Range": `bytes ${from}-${to}/${file.length}`, "Content-Length": to - from + 1 }).end(file.subarray(from, to + 1));
};
createServer(async (request, response) => {
  const path = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
  if (path === "/hello") return response.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify(hello));
  if (path === "/chip") return response.end("{}");
  if (path === "/site") return response.writeHead(302, { Location: "/site/" }).end();
  if (path === "/ask") {
    let body = ""; for await (const part of request) body += part;
    if (/fail/.test(JSON.parse(body).messages.at(-1).content)) return response.writeHead(500).end();
    const said = { text: "This is a pretend answer, so you can see how one arrives. The Thesis chapter has the details, and the button below goes there." };
    // Like the real one: lines of JSON for a page that asks for them, one piece for a page that does not.
    if (!/ndjson/.test(request.headers.accept ?? "")) { await pause(2400); return response.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify(said)); }
    response.writeHead(200, { "Content-Type": "application/x-ndjson" });
    response.write('{"doing":"writing"}\n'); await pause(1800); response.write('{"doing":"checking"}\n'); await pause(1600);
    return response.end(JSON.stringify(said) + "\n");
  }
  try {
    if (path === "/data.js") {
      const built = await readFile(join(root, "docs/page/data.js"), "utf8");
      return response.writeHead(200, { "Content-Type": "text/javascript", "Cache-Control": "no-store" }).end("window.STORY = " + await readFile(join(root, "about/story.json"), "utf8") + ";\n" + built.slice(built.indexOf("window.THEME")));
    }
    const name = normalize(path.endsWith("/") ? path + "index.html" : path);
    if (name.startsWith("/site/")) { const file = await readFile(join(root, "docs", name.slice(5))); return send(request, response, name, file); }
    const file = await readFile(join(root, "web", name)).catch(() => readFile(join(root, "web/world", name))).catch(() => readFile(join(root, "docs/page", name)));
    send(request, response, name, file);
  } catch { response.writeHead(404).end(); }
}).listen(port, "127.0.0.1", () => console.log(`http://localhost:${port}/`));
