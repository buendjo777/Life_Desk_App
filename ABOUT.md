# AboutJose

José's portfolio. **On the web** it is a place in 3D you walk through ([BUILD.md](BUILD.md) has every step), with the same story as a plain page beside it. **On the Mac** it is an app that shows that page, built on the same platform as Desk (`Sources/DeskKit`).

The page version has six chapters: Opening, ICAI projects, Thesis, AI literacy, About me, Next. Scroll, or pick one in the bar at the top. Light or dark is at the top right, and it also turns every room from day to night. The three colourways are at the end of the page.

## Change the words
The opening, the thesis results, the Desk demo and Next are in **`about/story.json`**. Edit it, then build again. No code needed.

The projects, the zoom, the gates and the bedroom have the same words in both versions. They are written once, in the 3D chapters (`web/world/`). After changing them there, take them to the page:
```bash
node scripts/photos.mjs words && python3 scripts/photos.py words     # writes web/rooms.js
```

- A contact row with an empty `"value"` shows a **Placeholder** chip. Fill `"value"` (what is shown) and `"url"` (an `https://` link, a `mailto:` address, or leave it empty).
- `"symbol"` is an SF Symbol name.
- Desk screens: `"file"` is a name from `design/screenshots/` without `-light.png`. A screen with no `"file"` stays closed.
- The Desk demo: one step per box of the diagram, and one for the way back. Places (`"look"`, `"tap"`, `"tab"`, `"at"`) are fractions of the screen, across then down.
- ICAI projects: `"kind"` picks the bench (`ultrasound`, `biosignal` or `balance`); a new kind needs code in `Chapters/Benches.swift`.
- If the file has a mistake, the app opens with a sentence saying which key is wrong.

## Build
```bash
./scripts/build-about.sh
```
Installs `~/Applications/AboutJose.app`. The app shows the website's page version from a copy inside it (`Shell/SitePage.swift`), so both are always the same story and it works offline; if the words changed, the script builds the page first. "Ask the story" exists only in the app. To run from source instead:
```bash
swift run AboutJose
```

## The website
```bash
./scripts/build-web.sh             # everything
python3 scripts/worlds.py docs     # only the 3D part, after a change in web/world/
```
Writes `docs/`: the 3D portfolio, and in `docs/page/` the page version, which is also what the Mac app shows. Its colours are read from the app. Static files, no server; both work on a phone. Open `docs/index.html` to see it.

**Live at https://buendjo777.github.io/Life_Desk_App/** (GitHub Pages, branch `main`, folder `/docs`, switched on 14 Nov 2026; in 3D since 23 Dec 2026). To update it: change it, run the script, commit and push to `main`. A test fails if `docs/` is older than the story or than `web/world/`.

- **The page version** is at `/page/`, and holds the chat. The map in 3D leads there, and "See it in 3D" leads back. A browser without 3D graphics, or one that closes the page while a chapter opens, goes there by itself.
- **Its pictures** are photographs taken inside the 3D rooms, by day and by night, in `web/photos/`. What moves on top is live: the screens on the bench, the box, the hand, the oven door, the vehicle. BUILD.md says how they are taken.
- **The page before the 3D one** is in the history at commit `1794ed8`.
- **Shared links** show his name, the first line and a picture (`web/world/share.jpg`). Without JavaScript the whole story shows as plain text. `scripts/web-words.py` writes both from `about/story.json` and `web/rooms.js`.
- **One line, one colour:** the accent is the signal and nothing else. It starts as noise that the reader filters by hand, is the ECG that unfolds into the thesis' real scalogram in 3D, the ring round a medal, the night's run, and the months ahead.
- **To see changes to the page version without building:** `node scripts/preview.mjs`, then http://localhost:8790/ (add `?chat` for a pretend chat).
- **The 3D scalogram** comes from `web/terrain.js`, which `scripts/terrain.py` makes from the two pictures in `about/thesis/`.
- Words only the page uses are under `"page"` in `about/story.json`.

### Visitor counter (off)
Cloudflare Web Analytics: free, no card. To turn it on, Jose does this once:
1. In the Cloudflare dashboard open **Web Analytics**, choose **Add a site**, type `buendjo777.github.io`, then **Done**.
2. Under **Manage site**, copy the number after `token` in the snippet. It is public: every page that counts shows it.
3. Put it between the quotes of `const COUNT = ""` in `web/page.js`, run the script and publish.

It counts only on the live address, never in the Mac app, and for now only the page version: the 3D portfolio would need the same line in `web/world/shell.js`. Ad blockers stop it, so the real number of visits is higher.

### The chat: known issues
- **One free allowance a day.** Visitors and `scripts/chat.sh try` share Cloudflare's 10,000 neurons, about 60 answers. A long test switches the chat off for everyone until the next day: check the page with `try no-ai`, and the live chat with a handful of questions.
- **The allowance can come back late.** Cloudflare says it resets at 00:00 UTC. On 15 Dec it still refused at 01:25 UTC (error 4006 in `wrangler tail`) and answered again at 07:55 UTC. If the chat says it is full after midnight, wait: the code is not the cause.
- **Spelling and details.** The model is now told to write British English and to keep what makes a story that story. Not tried yet with the live model.
- **One reply never arrived** (15 Dec, question 46). Likely cause: the tries for one answer could add up to 120 seconds and the page stops listening at 60. They now share 45 seconds (`LIMITS.total`).

## Ask the story
The button at the top right takes a job ad or a question, in English, Spanish or German. For each thing it asks, the answer shows the line of the story that has it, the closest line, or "Not in the story".

- It uses the AI built into macOS 26 (Apple Intelligence). It runs on the Mac: nothing is sent, and there is no key. Without it the button is not there.
- The AI only points. It cannot write about Jose, and the code checks every pick (`Sources/AboutJose/Ask/Answer.swift`).
- On Jose's Mac each question and its answer are added to a note a day in the vault, `Career/Portfolio feedback/`. Where there is no vault nothing is kept.
- To try it without the window, and without saving: `AboutJose --ask "Does José speak German?"`

## Snapshots
```bash
swift run AboutJose --render-snapshots design/about
```
Every chapter, light and dark, at 1440 × 900.

## Where things are
| What | Where |
|---|---|
| The words | `about/story.json` |
| The app | `Sources/AboutJose/` (`Chapters/` has one file per chapter) |
| Sizes and type only this app uses | `Sources/AboutJose/StoryTheme.swift` |
| Colours, glass, motion, backdrop (shared with Desk) | `Sources/DeskKit/` |
| The page version | `web/`: `style.css`, `kit.js` (helpers, colours, one drawing loop), `signal.js` (everything the line does), `photo.js` (photographs, clips, films that turn with the scroll, and the deeper layer), `icai.js` (the bench, the vehicle, the shelves), `desk.js` (the demo and the way in), `page.js` (the chapters), `chat.js`. `photos/`, `photos.js` and `rooms.js` are made by scripts. Built into `docs/page/` |
| What both versions use | `web/world/`: `bench.js`, `vehicle.js`, `flights.js`, `agents.js`, `dives.js` |
| The website's chat, "Ask my AI" | `chat/` (the part that answers, on Cloudflare's free plan), run with `scripts/chat.sh`. On since 14 Dec 2026, only at the live address. After changing the answers: `scripts/chat.sh live`. It keeps every question for 90 days, and `scripts/chat-questions.py` copies them to the vault each morning, to `Career/Website questions.md` |
| The 3D portfolio | `web/world/`, built by `scripts/worlds.py` into `docs/`. See [BUILD.md](BUILD.md) |
| Tests | `Tests/AboutJoseTests/` |

## Rules it keeps
- Nothing invented: every fact comes from Jose's own notes. The ECG trace is drawn by the app and says so.
- No grade average, no student names, no earnings. Invented ones look real, so Desk's Tutoring and History tabs stay closed in the demo.
- No third-party packages, no network calls: links open in the browser, https only.
- One exception, on the website only: "Ask my AI" sends what a visitor types to `chat/` (DECISIONS 146 and 158). The visitor counter would be the second one, also only on the website. The Mac app stays offline.

## Left to do
- **Answers waiting on Jose:** the vault's `Chat answers.md` and `Chat strategy.md` list them. After changing any answer: `scripts/chat.sh live`.
- **Visitor counter:** step 1 above needs Jose signed in to Cloudflare in a browser. Wrangler's sign-in on this Mac does not cover Web Analytics.
- **Content polish, left for later (Jose, 4 Dec):** the thesis note says about 86%, its chart 0.854 for real data only, and the chart's caption an earlier run at 0.866.
- **Not for now (Jose, 4 Dec):** a downloadable About Jose app.
