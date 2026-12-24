// One Google Chrome without a window, driven from here. Used by the scripts that take pictures of the 3D rooms.
import { spawn } from "node:child_process"; import { mkdtempSync, rmSync } from "node:fs"; import { tmpdir } from "node:os"; import path from "node:path"; import { createServer } from "node:net";
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export async function chrome(job) {
  const port = await new Promise((ok) => { const s = createServer(); s.listen(0, "127.0.0.1", () => { const p = s.address().port; s.close(() => ok(p)); }); }), home = mkdtempSync(path.join(tmpdir(), "photos-"));
  const p = spawn("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${home}`, "--no-first-run", "--hide-scrollbars", "--disable-frame-rate-limit", "--disable-gpu-vsync", "--allow-file-access-from-files", "about:blank"], { stdio: "ignore" });
  const stop = () => p.kill("SIGKILL"); process.once("exit", stop); for (const q of ["SIGTERM", "SIGINT", "SIGALRM"]) process.once(q, () => process.exit(1));
  try {
    let page; for (let i = 0; i < 80 && !page; i++) { await sleep(250); page = await fetch(`http://127.0.0.1:${port}/json`).then((r) => r.json()).then((l) => l.find((t) => t.type === "page")).catch(() => null); }
    const ws = new WebSocket(page.webSocketDebuggerUrl); await new Promise((r) => { ws.onopen = r; }); let n = 0; const wait = new Map(); ws.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id) { wait.get(m.id)?.(m); wait.delete(m.id); } };
    const send = (method, params = {}) => new Promise((r) => { wait.set(++n, r); ws.send(JSON.stringify({ id: n, method, params })); });
    const js = async (expression) => { const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }), e = r.result?.exceptionDetails; if (e) throw new Error((e.exception?.description || e.text).slice(0, 600)); return r.result.result.value; };
    const until = async (test, ms = 30000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await js(`(()=>{try{return !!(${test})}catch(e){return false}})()`)) return; await sleep(30); } throw new Error("Waited in vain for " + test); };
    const open = async (url, w, h, dpr = 1, scheme = "light") => { await send("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: dpr, mobile: false }); await send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: scheme }] }); await send("Page.navigate", { url }); await sleep(300); };
    await send("Page.enable"); await send("Runtime.enable"); await job({ send, js, until, open }); ws.close();
  } finally { stop(); process.removeListener("exit", stop); await sleep(300); try { rmSync(home, { recursive: true, force: true, maxRetries: 4 }); } catch {} }
}
