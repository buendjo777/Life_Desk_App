// The photographs of the page version. They are taken inside the 3D rooms, once, on this computer:
//   node scripts/photos.mjs <bench|course|lab|study|room|film|device|words> <light|dark> [part …]
// It opens the 3D in Google Chrome without a window, puts the camera where a photographer would, and leaves out what the page
// draws itself: screens, letters, the vehicle. Lossless pictures go to previews/photos/; scripts/photos.py makes web/photos/ of them.
import { mkdirSync, readFileSync, writeFileSync, mkdtempSync, rmSync } from "node:fs"; import { execFileSync, spawn } from "node:child_process"; import { tmpdir } from "node:os"; import { fileURLToPath } from "node:url"; import path from "node:path"; import { chrome, sleep } from "./chrome.mjs";
const root = path.join(path.dirname(fileURLToPath(import.meta.url)), ".."), [set, scheme = "light", ...only] = process.argv.slice(2), out = path.join(root, "previews/photos"), wanted = (n) => !only.length || only.includes(n); mkdirSync(out, { recursive: true });
const site = mkdtempSync(path.join(tmpdir(), "rooms-")); process.once("exit", () => rmSync(site, { recursive: true, force: true })); execFileSync("python3", [path.join(root, "scripts/worlds.py"), site]);

/* Inside a room. CAM is the camera, HIDE says what stays out, LIT changes the light, and time only moves when advance() says so. */
const HOOK = `(() => { const w = PLACE.world, d = w.draw, f = PLACE.scene.frame, view = document.getElementById("view"); Object.assign(window, { CAM: null, SEEN: null, HIDE: () => false, LIT: (l) => l, FRAMES: 0, KEY: "", QUEUE: [], CLOCK: 10, SHOOT: null });
  PLACE.scene.frame = (t, dt, day) => { const q = QUEUE.length ? QUEUE.shift() : 0; if (q) FRAMES = 0; CLOCK += q; return f(CLOCK, q, day); };
  w.draw = (items, cam, light, o) => { window.ITEMS = items; if (CAM) cam = { ...cam, sx: 0, sy: 0, near: 0.05, ...CAM }; const key = [...cam.eye, ...cam.to, cam.fov].map((v) => v.toFixed(4)).join(); if (key !== KEY) { KEY = key; FRAMES = 0; } if (!FRAMES && window.CLEAN) W3.steady = false; const s = d(items.filter((i) => !HIDE(i)), cam, LIT({ ...light, mist: (light.mist || 0) * 0.35 }), { ...o, time: CLOCK }); W3.steady = true; if (s) SEEN = s; FRAMES++; if (SHOOT) { const go = SHOOT; SHOOT = null; go(); } return s; };
  window.shoot = (crop, type = "image/png", q) => new Promise((ok) => { SHOOT = () => { let c = view; if (crop) { const [x, y, w, h, k = 1] = crop; c = document.createElement("canvas"); c.width = Math.round(w * k); c.height = Math.round(h * k); const g = c.getContext("2d"); g.imageSmoothingQuality = "high"; g.drawImage(view, x, y, w, h, 0, 0, c.width, c.height); } c.toBlob((b) => { const r = new FileReader(); r.onload = () => ok(r.result.slice(r.result.indexOf(",") + 1)); r.readAsDataURL(b); }, type, q); }; });
  window.advance = (seconds, dt = 1 / 60) => { QUEUE.push(...Array(Math.max(1, Math.round(seconds / dt))).fill(dt)); };
  window.settle = (test, dt, most = 1500) => new Promise((ok, no) => { let n = 0; const go = () => { if (test()) return ok(); if (++n > most) return no(new Error("never " + test)); QUEUE.push(dt); wait(); }, wait = () => requestAnimationFrame(() => (QUEUE.length ? wait() : go())); go(); }); // small steps until something is so
  window.camera = (eye, to, fov, more = {}) => { CAM = { eye, to, fov, ...more }; FRAMES = 0; };
  window.spots = (list) => { const k = view.width / view.clientWidth; return Object.fromEntries(Object.entries(list).map(([n, ps]) => [n, ps.map((p) => { const s = SEEN.spot(p); return [s.x * k, s.y * k]; })])); };
  window.corners = (T, w, h, z = 0) => [[-1, 1], [1, 1], [1, -1], [-1, -1]].map(([a, b]) => { const x = a * w / 2, y = b * h / 2; return [0, 1, 2].map((i) => T[i] * x + T[4 + i] * y + T[8 + i] * z + T[12 + i]); });
  w.fix(1); })()`;
const W = 1600, H = 1000, DPR = 1.39;
await chrome(async ({ js, until, open, send }) => {
  const save = (name, data, ext = "png") => { writeFileSync(path.join(out, `${name}.${ext}`), Buffer.from(data, "base64")); }, note = {}, enter = async (page, stop, w = W, h = H, dpr = DPR) => { await open(`file://${site}/${page}.html?${scheme}&stop=${stop}`, w, h, dpr, scheme); await until("PLACE.done"); await js(HOOK); await until("FRAMES > 3"); };
  const calm = (n = 44) => until(`!QUEUE.length && FRAMES > ${n}`), still = async (name, n) => { await calm(n); save(name + "-" + scheme, await js("shoot()")); }, tell = (name) => writeFileSync(path.join(out, name + ".json"), JSON.stringify(note[name]));
  const jobs = {
    // The whole bench as one long photograph. The camera stands far back and looks straight ahead; the lens is shifted, never turned, so every part fits the next.
    // Parts: whole, hand, box, door (each can run on its own).
    async bench() {
      await enter("lab", 2); const M = 1200, D = 7.2, tw = Math.round(W * DPR), th = Math.round(H * DPR), fov = 2 * Math.atan(th / 2 / M / D), EYE = [0, 1.75, D], N = {}, cam = (x, y) => js(`camera([${EYE}],[0,${EYE[1]},0],${fov},{near:5.3,sx:${-x * M / (tw / 2)},sy:${(EYE[1] - y) * M / (th / 2)}})`); // x, y: the middle of this part, in metres at the back of the bench
      const pass = async (seconds, dt = 1 / 30) => { await js(`advance(${seconds},${dt})`); await until("!QUEUE.length"); }, settle = (test, dt) => js(`settle(()=>${test},${dt})`);
      const near = (x, y, z) => `ITEMS.filter((i)=>i.m&&!i.map).sort((a,b)=>Math.hypot(a.m[12]-(${x}),a.m[13]-(${y}),a.m[14]-(${z}))-Math.hypot(b.m[12]-(${x}),b.m[13]-(${y}),b.m[14]-(${z})))[0]`, chip = (t) => js(`[...document.querySelectorAll("#pane .chip")].find((b)=>b.textContent.startsWith("${t}")).click()`), range = (v) => js(`(()=>{const s=document.querySelector("#pane input[type=range]");s.value=${v};s.dispatchEvent(new Event("input"))})()`);
      // Left out: what the screens show, the pulses of sound, and the box, which can be moved on the page.
      await pass(0.3); await js("window.BOX=ITEMS.find((i)=>i.m&&!i.map&&Math.abs(i.m[13]-.096)<1e-3&&Math.abs(i.m[14]-.02)<1e-3);PLACE.go(1)"); for (const t of ["movement", "mains hum", "interference"]) await chip("Remove " + t); await js(`LIT=(l)=>({...l,mist:0,vig:0}); window.WITHBOX=(i)=>!!(i.map&&(i.glow===1.5||i.glow===2.4||i.glow===2.2)||i.add); window.PLAIN=(i)=>WITHBOX(i)||i===BOX; HIDE=PLAIN; window.HAND=${near(-1.68, 0.115, 0.15875)}; window.grip=()=>(Math.asin(Math.min(1,-HAND.m[1]/Math.hypot(HAND.m[0],HAND.m[1],HAND.m[2])))-.08)/1.35`); await pass(3);
      await settle("grip()<.02", 1 / 60); // a hand at rest
      const strip = async (name, [x, y, w, h, k = 1], n, set) => { await cam(x, y); const f = [Math.round(tw / 2 - w * M / 2), Math.round(th / 2 - h * M / 2), Math.round(w * M), Math.round(h * M), k]; for (let i = 0; i < n; i++) { await set(i); await calm(34); save(`${name}-${String(i).padStart(2, "0")}-${scheme}`, await js(`shoot([${f}])`)); } N[name] = { at: [x, y], w, h, n }; }; // [middle x, y, width, height in metres, sharpness]
      if (wanted("whole")) {
        const xs = [-2.36, -0.79, 0.79, 2.36], ys = [0.88, -0.02]; for (let r = 0; r < 2; r++) for (let c = 0; c < 4; c++) { await cam(xs[c], ys[r]); await still(`bench-${r}${c}`); }
        await cam(0, 0.45); await calm(3); Object.assign(N, { M, tw, th, xs, ys, at: [0, 0.45] }, { spots: await js(`(()=>{const {at,mul}=W3,X1=-1.95,X2=-.66,X5=.66,X4=1.98,C=at(X5-.31,0,-.2,0,.16),B=at(X5+.3,.222,-.22,-.05,-.1),bx=X4-.3,bz=.2,ox=X4+.12;return spots({scope:corners(at(X1-.085,.245,-.0915),.42,.303),mini:corners(at(X2-.02,.2,-.27,-.12,.05),.335,.157,.0128),tube:corners(mul(C,at(0,.25,.0592)),.325,.244),board:corners(B,.65,.65*660/1260,.0256),digits:corners(mul(at(bx-.03,.036,bz-.085,.25),at(0,.0156,0,-Math.PI/2)),.19,.054),oled:corners(at(ox+.225,.315,.0056),.115,.034),path:[[X2-.1,.1,.02],[X2+.62,.1,.02]]})})()`) });
      }
      if (wanted("hand")) await strip("hand", [-1.68, 0.09, 0.44, 0.3], 12, (i) => settle(`grip()>=${i / 11 - 0.02}`, 1 / 240));
      if (wanted("box")) { await js("HIDE=WITHBOX;PLACE.go(2)"); N.box = []; for (let i = 0; i < 34; i++) { await range(Math.round(i * 100 / 33)); await pass(1.2, 1 / 10); const x = Math.round((await js("BOX.m[12]")) * M) / M; await cam(x, 0.09); await calm(34); save(`box-${String(i).padStart(2, "0")}-${scheme}`, await js(`shoot([${tw / 2 - 204},${th / 2 - 180},408,360,1])`)); N.box.push(x); } }
      if (wanted("door")) {
        await js(`PLACE.go(4);window.DOOR=${near(1.808, 0.195, 0.014)};window.swing=()=>Math.abs(Math.atan2(DOOR.m[2],DOOR.m[0]))`); await pass(0.2); await chip("Open the door"); await strip("door", [1.98, 0.17, 0.7, 0.56, 0.75], 12, (i) => settle(`swing()>=${i * 1.72 / 11 - 0.002}`, 1 / 240)); await chip("Close the door"); await pass(3);
        await chip("Start"); await pass(1.2); const turn = Math.PI * 2 / 0.9 / 36; await strip("spin", [2.03, 0.2, 0.44, 0.34, 0.7], 36, (i) => (i ? pass(turn, turn / 8) : 0));
      }
      const name = `bench-${only[0] || "all"}-${scheme}`; note[name] = N; tell(name);
    },
  };
  // ---------- What the other sets share.
  const TW = Math.round(W * DPR), TH = Math.round(H * DPR), press = (t) => js(`[...document.querySelectorAll("#pane button")].find((b)=>b.textContent.startsWith(${JSON.stringify(t)})).click()`);
  // Go to a stop of the room and wait for the camera: the stop's own view, with the lens straight.
  const go = async (n) => { await js(`CAM=null;PLACE.go(${n})`); await sleep(500); await until(`PLACE.stop===${n}&&FRAMES>12`); await js("CAM={}"); await until("FRAMES>6"); };
  // A short film with stops in it. steps: [what to do, seconds, a name for the moment it ends]. What the room says goes along, with its time.
  const clip = async (name, steps, { fps = 24, look = 7 } = {}) => {
    const file = path.join(out, `${name}-${scheme}.mp4`), ff = spawn("ffmpeg", ["-y", "-loglevel", "error", "-f", "image2pipe", "-c:v", "mjpeg", "-framerate", String(fps), "-i", "-", "-vf", "scale=in_range=full:in_color_matrix=bt601:out_range=tv:out_color_matrix=bt709,format=yuv420p", "-c:v", "libx264", "-preset", "veryfast", "-crf", "12", "-color_primaries", "bt709", "-color_trc", "iec61966-2-1", "-colorspace", "bt709", file], { stdio: ["pipe", "ignore", "inherit"] }), says = [], marks = []; let was = null, n = 0;
    for (const [act, seconds, mark] of steps) { if (act) await act(); for (let i = 0; i < Math.round(seconds * fps); i++) { await js(`advance(${1 / fps},${1 / fps / 2})`); await calm(look); const [pic, text] = await js(`shoot([0,0,${TW},${TH},${1600 / TW}],"image/jpeg",.96).then((p)=>[p,document.querySelector("#pane .state")?.textContent||""])`); if (!ff.stdin.write(Buffer.from(pic, "base64"))) await new Promise((r) => ff.stdin.once("drain", r)); if (text !== was) { says.push([+(n / fps).toFixed(2), text]); was = text; } n++; } marks.push([mark || "", +(n / fps).toFixed(3)]); }
    ff.stdin.end(); await new Promise((r) => ff.once("close", r)); return { seconds: +(n / fps).toFixed(3), marks, says };
  };
  const close = (N) => { const name = `${set}-${only.join("_") || "all"}-${scheme}`; note[name] = N; tell(name); };

  // The course without its vehicle, and the vehicle from all sides: upright, leaning, fallen. The page puts them together.
  jobs.course = async () => {
    const eye = [0.5, 1.5, 5.26], to = [0.5, 0, 3.62], N = { eye, to, fov: 1, tw: TW, th: TH }, floor = wanted("floor"), w0 = floor ? TW : 900, h0 = floor ? TH : 562; await enter("lab", 3, floor ? W : w0, floor ? H : h0, floor ? DPR : 1);
    // Where a point falls in the whole picture.
    const minus = (a, b) => a.map((v, i) => v - b[i]), dot = (a, b) => a.reduce((n, v, i) => n + v * b[i], 0), unit = (a) => a.map((v) => v / Math.hypot(...a)), F = unit(minus(to, eye)), R = unit([-F[2], 0, F[0]]), U = [R[1] * F[2] - R[2] * F[1], R[2] * F[0] - R[0] * F[2], R[0] * F[1] - R[1] * F[0]], spot = (p) => { const d = minus(p, eye), q = dot(d, F) * Math.tan(0.5) * TH / 2; return [0, 0].map((_, i) => (i ? TH / 2 * 1 - dot(d, U) / q * (TH / 2) ** 2 : TW / 2 + dot(d, R) / q * (TH / 2) ** 2)); };
    await js(`window.CLEAN=true;window.P=PLACE.car;P.step=()=>P;window.put=(th,a)=>{Object.assign(P,{x:0,z:0,th,a,v:0,turn:0});FRAMES=0};put(0,0);window.ISCAR=(i)=>!i.add&&(i.s!==undefined||!!(i.m&&Math.hypot(i.m[12]-.5,i.m[14]-3.62)<.004));window.EMPTY=(i)=>ISCAR(i)||!!i.add||!!i.screen;window.BACK=null;LIT=(l)=>BACK===null?{...l,mist:(l.mist||0)*.2,vig:0}:{...l,mist:0,vig:0,bloom:0,vol:null,fogC:[BACK,BACK,BACK]};window.BARE=(i)=>!!i.add||!!i.screen||!!i.wall;HIDE=EMPTY`);
    if (floor) { await js(`camera(${JSON.stringify(eye)},${JSON.stringify(to)},1)`); await still("course"); N.tv = await js(`(()=>{const T=W3.at(.5+.86,.17,3.62-.68,-.1,-.16);return corners(T,.476,.2777,.0116)})()`); N.tv = (await js(`spots({tv:${JSON.stringify(N.tv)}})`)).tv; }
    // The vehicle stands in the middle of the course. A small window looks at just that part of the whole picture, at the same size.
    const at = spot([0.5, 0.0541, 3.62]), sheets = { up: [[-0.2, 0, 0.2], 48, 230, 260, 178], down: [[-1.3, -0.65, 0.65, 1.3], 16, 380, 330, 190] }; // leans, headings, cell width and height, how far down the wheels' middle sits
    N.wheel = at; for (const [kind, [leans, n, w, h, foot]] of Object.entries(sheets)) if (!floor && wanted(kind)) {
      const cx = at[0], cy = at[1] - foot + h / 2, box = [w0 / 2 - w / 2, h0 / 2 - h / 2, w, h], shoot = async (name, frames = 26) => { await calm(frames); save(name, await js(`shoot([${box}])`)); };
      await js(`HIDE=(i)=>BARE(i)||ISCAR(i);BACK=null;camera(${JSON.stringify(eye)},${JSON.stringify(to)},${2 * Math.atan(Math.tan(0.5) * h0 / TH)},{sx:${-(cx - TW / 2) / (w0 / 2)},sy:${-(TH / 2 - cy) / (h0 / 2)}})`); await shoot(`car-${kind}-floor-${scheme}`, 60);
      for (let l = 0; l < leans.length; l++) for (let i = 0; i < n; i++) { const name = `car-${kind}-${String(l * n + i).padStart(3, "0")}`; await js(`put(${i / n * Math.PI * 2},${leans[l]});HIDE=BARE;BACK=null`); await shoot(`${name}-on-${scheme}`); if (scheme !== "dark") continue; /* its outline is the same by day */ await js("HIDE=(i)=>!ISCAR(i);BACK=0;FRAMES=0"); await shoot(`${name}-black-${scheme}`); await js("BACK=.18;FRAMES=0"); await shoot(`${name}-grey-${scheme}`); }
      N[kind] = { leans, n, w, h, foot };
    }
    close(N);
  };
  // The shelves in the lab: where each subject stands.
  const shelf = (from) => js(`(()=>{const l=PLACE.scene.finds[${from}].touch.filter((t)=>t.b).map((t)=>{const [a,b]=t.box,c=[];for(const x of [a[0],b[0]])for(const y of [a[1],b[1]])for(const z of [a[2],b[2]])c.push([x,y,z]);const q=spots({c}).c;return {title:t.b.title,by:t.b.by||"",year:t.b.year||"",about:t.b.about||"",link:t.b.link||"",x0:Math.min(...q.map((p)=>p[0])),y0:Math.min(...q.map((p)=>p[1])),x1:Math.max(...q.map((p)=>p[0])),y1:Math.max(...q.map((p)=>p[1]))}});return l})()`);
  jobs.lab = async () => { await enter("lab", 1); const N = {}; await go(6); await js("CAM={sx:.1};FRAMES=0"); await until("FRAMES>6"); /* so the first books are not cut off */ await still("subjects"); N.subjects = await shelf(0); close(N); };

  jobs.study = async () => {
    await enter("study", 1); await js("CAM={}"); const N = {}, names = await js("AGENTS.emails.map((e)=>e.name)"), rest = async () => { await js("advance(48,.25)"); await until("!QUEUE.length"); };
    if (wanted("stills")) { await rest(); await still("trick"); for (const [n, name] of [[2, "night"], [3, "tests"], [4, "roles"]]) { await go(n); await still(name); } }
    for (let i = 0; i < 4; i++) if (wanted("trick" + i)) { await rest(); N["trick" + i] = await clip("trick" + i, i < 3 ? [[() => press(names[i]), [4.2, 6.2, 8.4][i], "end"]] : [[() => press(names[3]), 6.7, "ask"], [() => press("Yes"), 2.6, "end"]]); }
    if (wanted("tests")) { await go(3); N.tests = await clip("tests", [[() => press("Run the test"), 4.8, "end"]]); }
    if (wanted("night")) { await go(2); N.night = await clip("night", [[() => press("Run the night"), 7.4, "end"]]); }
    close(N);
  };

  jobs.room = async () => {
    await enter("room", 1); await js("CAM={}"); const N = {};
    if (wanted("stills")) {
      await still("rowing"); await go(2); await still("medals"); N.medals = await js(`(()=>{const l=PLACE.scene.stops[1].touch,out=[];for(const t of l){t.tap();const s=document.querySelector("#pane .state").textContent,[a,b]=t.box;const q=spots({c:[[(a[0]+b[0])/2,a[1]+.045,(a[2]+b[2])/2],[(a[0]+b[0])/2,b[1],(a[2]+b[2])/2],[b[0],a[1],(a[2]+b[2])/2]]}).c;out.push([s,...q])}return out})()`);
      await js("[...document.querySelectorAll('#pane .chip')].find((b)=>/roph/.test(b.textContent)).click()"); await sleep(400); await until("FRAMES>12"); await js("advance(30,.1)"); await still("trophies"); N.chips = await js(`[...document.querySelectorAll("#pane .chip")].map((b)=>{b.click();return [b.textContent,document.querySelector("#pane .state").textContent]})`);
      for (const [n, name] of [[3, "sports"], [4, "pi"], [8, "giving"]]) { await go(n); await still(name); } await go(9); await still("stories"); N.stories = await shelf(0);
      await js("camera([2.28,1.62,2.5],[-0.85,.86,-1.25],1.06)"); await still("bedroom");
    }
    for (const [name, chip, s] of [["kickflip", "Kickflip", 1.5], ["ski", "Ski 360", 1.8], ["putt", "Putt", 3.3], ["football", "Football", 2.2]]) if (wanted(name)) { await go(3); await js("advance(4,.1)"); await until("!QUEUE.length"); N[name] = await clip(name, [[() => press(chip), s, "end"]]); }
    if (wanted("hi")) { await go(4); N.hi = await clip("hi", [[() => press("Say hi"), 4.6, "end"]]); }
    if (wanted("chess")) { await go(5); await press("Start again"); await js("advance(.5,.1)"); await until("!QUEUE.length"); await still("chess"); N.chess = await clip("chess", [[null, 0.25, "start"], ...Array.from({ length: 33 }, (_, i) => [() => press("Next move"), 0.75, String(i + 1)])], { look: 6 }); }
    if (wanted("board")) { await go(6); await js("advance(2,.1)"); await until("!QUEUE.length"); await still("board"); N.board = await clip("board", [[null, 0.2, "0"], ...[1, 2, 3, 4].map((i) => [() => js(`document.querySelector("#pane .chip").click()`), 1.5, String(i)])]); }
    if (wanted("globe")) { await go(7); await press("Madrid"); await js("advance(6,.1)"); await until("!QUEUE.length"); await still("globe"); N.globe = await clip("globe", [[null, 0.1, "Madrid"], ...["Basel", "Brussels", "Madrid"].map((c) => [() => press(c), 1.6, c])]); }
    close(N);
  };

  // The thesis as a film the page turns with the scroll: twelve pictures for each of the nine scenes.
  jobs.film = async () => {
    const from = +(only[0] || 0), to = +(only[1] || 108); await open(`file://${site}/thesis.html?${scheme}`, 1600, 900, 1, scheme); await until("window.ZOOM&&ZOOM.ready"); await js(`document.head.append(Object.assign(document.createElement("style"),{textContent:"body>*:not(#view){visibility:hidden!important}"}));ZOOM.world.fix(1)`);
    for (let i = from; i < to; i++) { await js(`ZOOM.set(${i / 12},${(4 + i / 12 * 2.6).toFixed(3)})`); await sleep(i === from ? 2500 : 330); const r = await send("Page.captureScreenshot", { format: "png" }); save(`film-${String(i).padStart(3, "0")}`, r.result.data); }
  };
  // The device comes apart. Turned a little on the way, as by hand.
  jobs.device = async () => {
    const N = {}; for (const [kind, w, h, dpr] of [["wide", 1440, 900, 1.12], ["tall", 390, 620, 2]]) if (wanted(kind)) {
      await open(`file://${site}/index.html?${scheme}&e=0`, w, h, dpr, scheme); const inner = await js("[...document.querySelectorAll('iframe')].map((f)=>f.src)"); if (inner.length || !(await js("!!document.querySelector('canvas')"))) await open(`file://${site}/opening.html?${scheme}&e=0`, w, h, dpr, scheme);
      await until("document.body.classList.contains('ready')", 60000); await send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: scheme }, { name: "prefers-reduced-motion", value: "reduce" }] }); await js(`document.head.append(Object.assign(document.createElement("style"),{textContent:"body>*:not(canvas){visibility:hidden!important}body *:not(canvas){transition:none!important}"}))`); await sleep(1500);
      const mouse = (type, x) => send("Input.dispatchMouseEvent", { type, x, y: h * 0.2, button: "left", buttons: 1, clickCount: 1, pointerType: "mouse" }), n = 36; let x = w * 0.62; await mouse("mousePressed", x);
      for (let i = 0; i < n; i++) { const e = i / (n - 1); await js(`postMessage({apart:${e}},"*")`); if (i) { x -= 3.4; await mouse("mouseMoved", x); } await sleep(i ? 620 : 1600); const r = await send("Page.captureScreenshot", { format: "png" }); save(`device-${kind}-${String(i).padStart(2, "0")}-${scheme}`, r.result.data); }
      N[kind] = { w, h, n, tags: await js(`[...document.querySelectorAll("body *")].filter((b)=>/translate\\(/.test(b.style?.transform||"")).map((b)=>[b.textContent,b.style.transform])`), lines: await js(`[...document.querySelectorAll("path[d]")].map((q)=>q.getAttribute("d"))`) };
    }
    close(N);
  };
  // The words of the rooms, so that both versions say the same.
  jobs.words = async () => {
    const rooms = {}; for (const [page, key] of [["lab", "LAB"], ["study", "STUDY"], ["room", "ROOM"]]) { await enter(page, 1); rooms[page] = await js(`(()=>{const say=(s)=>({label:s.label,title:s.title,text:s.text,use:s.use,dive:s.dive&&(window.DIVES&&Object.keys(DIVES).find((k)=>DIVES[k]===s.dive)||"agents")});return {title:${key}.title,stops:PLACE.scene.stops.map(say),finds:(PLACE.scene.finds||[]).map(say)}})()`); }
    const zoom = readFileSync(path.join(root, "web/world/zoom.js"), "utf8"), from = zoom.indexOf("const TEXT = ") + 13; rooms.zoom = Function("return " + zoom.slice(from, zoom.indexOf("]];", from) + 2))();
    writeFileSync(path.join(out, "words.json"), JSON.stringify(rooms, null, 1));
  };
  await jobs[set]();
});
