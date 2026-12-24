# How the 3D portfolio is built

My portfolio as a place you walk through: a device that comes apart, a lab, a hospital, a study at night and a bedroom. It runs in the browser with no library, no server and nothing to install.

**Live** since 23 December 2026: [open it](https://buendjo777.github.io/Life_Desk_App/). The same story is also [a plain page](https://buendjo777.github.io/Life_Desk_App/page/).

![The five chapters](design/screenshots/portfolio-3d.jpg)

I choose the ideas, the words and what goes live. Claude Code writes the code, and I review it.

## See it from this folder
```bash
open docs/index.html
```
To try a change without touching the website, `python3 scripts/worlds.py` builds a copy into `previews/portfolio/`. `node scripts/preview.mjs` serves both versions on this computer: the page at `http://localhost:8790/`, the 3D one at `/site/`.

## The five chapters
| Chapter | What you do there |
|---|---|
| **Start** | A wearable sensor comes apart into its layers, in the order of the walk. Each layer opens a chapter. It is a drawing, not a product. |
| **ICAI projects** | A lab with five projects that work: a muscle signal, an ultrasound sensor, a vehicle that balances and finds its own way, a microwave and a flight search. Each one opens its whole subject. |
| **Thesis** | One long zoom: hospital, patient, sensor, signal, picture, numbers, a network that invents heartbeats, a network that detects, the answer. It plays by itself. |
| **AI literacy** | A study at night. You send my AI a trick email and see which of three gates stops it. |
| **About me** | A bedroom in the woods with my sports, medals, teaching and the places I have lived. |

A small map jumps between them, and a two-minute tour shows the main points.

## Every step so far
| # | What was done | Why | How it was checked |
|---|---|---|---|
| 1 | A new flat page beside the old one, each on its own branch. | To compare two designs before changing the live page. | Both in light and dark, on a computer and at phone size. |
| 2 | The same fixes on both: chat, speed, keyboard use. | Ideas from both may be joined later. | The chat's tests and the Mac app's tests. |
| 3 | Three 3D trials: lab, bedroom, thesis zoom. | The flat page felt like a website; I wanted people inside it. | Moving pictures at 60 frames a second on a sharp screen. |
| 4 | An own small 3D engine in WebGL 2 instead of a library. | One small file, no code from others, full control of the look. | The same scenes in Chrome and in Safari's engine. |
| 5 | The thesis starts in a hospital at dusk instead of with bare figures. | The figures looked almost scary. | Seen from every scene of the zoom. |
| 6 | The story of the thesis was put right: the pictures exist so a network can invent more heartbeats. | The first version told the purpose wrong. | Read against the thesis itself. |
| 7 | Every object answers a click or a drag. | A room full of things that do nothing is only a picture. | A script clicked each one, with a mouse and with a finger. |
| 8 | Scanned furniture, surfaces and skies from Poly Haven. | Real wear and grain cannot be drawn by hand. | Only free assets with no conditions (CC0), each one listed below. |
| 9 | Reflections, soft shadows, beams of light, glass, colour grading. | The look I want is a modern open-world game. | Side by side with the earlier pictures. |
| 10 | Light that bounces, worked out beforehand by `scripts/bake.mjs`. | It makes a room look lit instead of drawn, and costs the visitor nothing. | Blotches showed up at first; now every point looks in the same directions and the walls are smooth. |
| 11 | Closed rooms, all the way round, that you walk through in first person. | To feel like a game: drag to look, walk with W A S D, or click the floor. | A script walked and clicked its way through each room. |
| 12 | The opening device. | It shows the whole portfolio in one picture. | Closed, apart, and while a layer opens. |
| 13 | The study with the trick emails. | Showing how an AI is kept safe is clearer than claiming it. | Each email was sent and stopped at the right gate. |
| 14 | One page around all chapters, with the map and the tour. | Easy to get around in, whatever you came for. | Going in, back, and straight to a chapter by its address. |
| 15 | Speed: what is hidden or out of view is not drawn, and shadows stay while nothing moves. | The richer rooms had dropped to 15 frames a second. | Time per picture measured part by part, before and after. |
| 16 | Every picture builds on the ones before it, each seen from a hair's breadth away. | Edges and small text are sharp without asking more of the computer. | Close-ups of the same corner, before and after. |
| 17 | Chapters open in about half the time. | Waiting breaks the spell. | From disk on an M1 Mac: lab 3.2 to 1.6 seconds, bedroom 3.1 to 2.0, thesis about 5.9 to 3.4. |
| 18 | Phones, upright and sideways: words below, picture above, bigger buttons. | Many people will open the link on a phone. | Every chapter at 390 and 360 points wide, and at 844 by 390. |
| 19 | Click anywhere on the floor, drag from a label, tap a label while it moves. | Clicks near furniture did nothing and first taps were lost. | A script repeated each case. |
| 20 | Sharpness holds when the browser saves battery. | A laptop in low power mode draws 30 pictures a second, and the page took it for a slow computer. | Seven pretend computers, from fast to hopeless. |
| 21 | A new night view, made by `scripts/night.py`: far-off lights over the same water you see by day. | The first one showed a famous tower in Shanghai, which could suggest something untrue about me. | Seen from all three rooms: no place can be recognised. |
| 22 | Better daylight: brighter bedroom, calmer sun in the study, leather that looks like leather. | The bedroom was brown at noon and the study's window was burnt out. | Each stop seen by day and by night. |
| 23 | If the browser takes the graphics back, the chapter opens again where it was. A slow chapter offers the plain page. | Without this the screen would stay black. | The graphics were taken away on purpose, four times in a row. |
| 24 | Things that move keep smooth edges, and each chapter starts with the sharpness the last one could hold. | The very first second of the opening looked jagged. | The same moment photographed before and after. |
| 25 | A long look for flaws in every chapter. | To judge it as a stranger would. | Fixed: hidden hospital sign, faint menu, labels over the device, a covered word on a screen, striped sound waves, an odd slider in Safari, old map pictures, furniture files that held the same picture twice, medals behind the panel, a blurred label, weak contrast on a phone held sideways. |
| 26 | Every moving thing remembers where it was a moment ago, down to each spark in the network. | While the opening device came apart, its rims still showed small steps, and that is the first thing people see. | The same movement photographed before and after, at twice the size, in Chrome and in Safari's engine. It costs no speed. |
| 27 | Online. The 3D portfolio is the front door, and the page version sits beside it in `page/`, with the chat. Each links to the other. | I tried it and said yes. | On a copy served the way GitHub serves it: every chapter in Chrome, Firefox and Safari's engine, on a wide window and at phone size. Nothing missing, no errors. The first chapter is 2 MB; the next one loads while you look around. |
| 28 | A safe way out. A browser without 3D graphics, a chapter that breaks and a phone that runs out of memory all lead to the page version. | Nobody should be left with an error. | Each one caused on purpose, also by stopping the page halfway into a chapter. |
| 29 | Title, picture and words for shared links, and the whole story as text for whoever has no JavaScript. | The link will travel by email and LinkedIn. | Read from the built page, and seen with JavaScript off. |
| 30 | The drawing programs say how exact every number must be, and each file carries a stamp of its contents. | Some phones use rough numbers unless told otherwise, and after an update a browser could mix two versions. | The same pictures before and after. A test fails if the website is older than its source. |
| 31 | Unpacked pictures are let go once the graphics card has its copy. | A phone closes a page that takes too much memory. | Measured in Safari's engine, page and graphics together: lab 869 to 605 MB, study 844 to 689, bedroom 989 to 787. Going round the chapters twice does not add up. |
| 32 | Books with pages, covers and printed spines, in the bedroom and the study. A forest outside the bedroom, a city outside the lab, both drawn by `scripts/views.mjs`. | The books looked like painted blocks, and both rooms had the same view. | Seen up close, by day and by night. |
| 33 | The pens in the study stand in their cup. | They were floating. | Seen from the desk. |
| 34 | The vehicle drives: PID or dead-beat control, by hand or round a course with only its sensors. A push shows the difference. | Staying upright was only half of the project. | It drove rounds by itself with both controllers, and was pushed on the way. |
| 35 | A flight search on an old terminal, with a board that flips its letters. The timetable is invented and says so. | To show programming in C with files. | Every pair of cities, by price and by time. |
| 36 | A new hospital: a patient with a real body, hair and clothes, made by `scripts/patient.mjs`, in a room with its own bounced light. | It was the weakest part. The figure looked ill made and a little ugly. | Seen at nine points of the zoom, on a computer and at phone size. |
| 37 | The device opens in the order of the walk, and the last chapter is called About me. | The first label people read was the last chapter. | Closed, half open and open. |
| 38 | Smoother, with the same detail. How sharp a chapter can be is measured behind the curtain instead of tried out in front of you. Shadows of things that stand still are kept, far things use light copies, two scenes that fade take turns, and screens are painted only while somebody sees them. | It stuttered now and then. | A visit with a moving camera on an M1 Mac, counting late pictures: opening 12% to 0.2%, lab 21% to 0.5%, study 9% to 0%, bedroom 13% to 0.4%, thesis 28% to 1.2%. Close-ups before and after look the same. |
| 39 | This second round, online. | I said yes. | Every button in every chapter pressed, on a computer and at phone size, and the whole walk in Safari's engine. |
| 40 | Medals and cups for my own sports, and my chess rating. Books people know on the bedroom shelves: Cervantes, Orwell, Greece and Rome, Hannibal and Scipio, Alexander, Cortés. All 36 subjects of my degree on the lab shelves, one book each. | The bedroom could have been anybody's, and few of the books would ring a bell. | The subjects checked against my transcript. Every book pressed. |
| 41 | The lab's screens, the vehicle, the flight search, the test emails and their sentences moved into files that both versions share. | Two copies would drift apart. | Every button pressed again in both versions. |
| 42 | The plain page rebuilt around photographs of the 3D rooms, with the same projects, words and deeper layers, by day and by night. | It looked like a different, older portfolio. | On a computer and at phone size, by day and by night, with every button pressed. |

## How a picture is made
1. **Shapes** come from code (`Shape` in `engine.js`) or from a scan packed by `scripts/pack.py`.
2. **Materials** say how rough, metallic or glowing a surface is, and whether it is wood, cloth, plaster, stone or skin.
3. **The sun** casts shadows that are sharp where they start and softer further away.
4. **Bounced light** is read from a grid of about 40,000 points per room, by day and by night. `scripts/bake.mjs` follows 400 rays from each point, five bounces deep.
5. **Reflections** come from a picture of the room in six directions, lined up with its walls.
6. **The camera** adds focus, glow, beams of light and a colour grade.
7. **Each picture joins the ones before it**, so detail adds up over a fraction of a second. Things that move are followed, so they stay sharp too.
8. A slower computer gets fewer pixels, not fewer frames.

## The plain page
It is the fast way through the same story, for a phone or a hurry. It has no 3D engine. Its pictures are photographs taken inside the 3D rooms, on my computer, once.

1. `scripts/photos.mjs` opens a room in Google Chrome without a window, puts the camera where a photographer would, and leaves out what the page draws itself: screens, letters, the vehicle.
2. The bench is one photograph 6.4 metres wide. The scroll moves the camera along it.
3. The vehicle is worked out live with the code of the 3D lab, and drawn from 208 small pictures of it, one for each direction and lean. The light it gives off, its shadow and the wall in front of it are put on top.
4. The device and the zoom are films that turn with the scroll. A coarse version loads first.
5. `scripts/photos.py` packs everything into `web/photos/`, by day and by night.

```bash
node scripts/photos.mjs lab dark && node scripts/photos.mjs lab light     # one set: bench, course, lab, study, room, film, device or words
python3 scripts/photos.py lab                                             # packs it
```
After changing a room, take its set again, or the two versions will not look the same.

## Files
| File | What it holds |
|---|---|
| `web/world/bench.js`, `agents.js` | What the bench shows and the test emails. The plain page uses them too, with `vehicle.js`, `flights.js` and `dives.js` |
| `web/world/shell.*` | The page around the chapters: map, tour, curtain between chapters |
| `web/world/opening.*` | The device that comes apart |
| `web/world/lab.js`, `vehicle.js`, `flights.js`, `dives.js` | The five projects and their subjects |
| `web/world/zoom.*`, `ward.js`, `patient.js`, `rounds.js` | The thesis zoom, its hospital and patient, and the generator's own output |
| `web/world/study.js` | The three gates and the test emails |
| `web/world/room.js`, `books.js` | The bedroom, and the books of all rooms |
| `web/world/house.js`, `place.js` | What all rooms share: walls, windows, furniture, walking, panels |
| `web/world/engine.js` | The 3D engine |
| `web/world/pack/` | Scans, surfaces, skies and baked light |
| `scripts/worlds.py`, `pack.py`, `night.py`, `views.mjs`, `patient.mjs`, `bake.mjs`, `rounds.py` | Build the page, pack the scans, make the night view, draw the forest and the city, shape the patient, work out the light, pack the generator's output |
| `web/`, `scripts/photos.mjs`, `photos.py` | The plain page, and the scripts that take and pack its photographs |
| `docs/` | The website as it is online: the 3D portfolio, and the page version in `docs/page/` |

To change a room: edit its file, run `python3 scripts/worlds.py`, then `node scripts/bake.mjs room` (about four minutes), then `worlds.py` again. To put it online: `python3 scripts/worlds.py docs`, then commit and push to `main`.

## Rules for the words
- Plain and short: the idea first, then what I did, then where it is used.
- Nothing invented. Drawings and invented examples say so. The bedroom is a generic one. The medals and cups are for my sports, but how many hang there, and which are gold or silver, is only drawing.
- The thesis result that did not work out is told in its chapter's deeper layer, not hidden.

## Credits
Scans, surfaces and skies: [Poly Haven](https://polyhaven.com), CC0 (free, no conditions).
- **Skies:** The Sky Is On Fire, Venice Sunset, Shanghai Bund, Studio Small 09.
- **Models:** Desk Lamp Arm 01, Potted Plant 04, Pachira Aquatica 01, Modern Arm Chair 01, Mid Century Lounge Chair, Modern Wooden Cabinet, Modern Ceiling Lamp 01, Stationery Supplies, Wall Clock, Retro Multimeter, Metal Tool Chest, Steel Frame Shelves 01, Metal Stool 01, Wheelchair 01.
- **Surfaces:** Laminate Floor 02, Oak Veneer 01, Rough Linen, White Plaster 02, Brushed Concrete, Pavement 02.

The forest, the city, the night lights and the patient come from the scripts in this folder.

Heartbeat pictures: made by my own thesis network. Recordings behind them: the public MIT-BIH Atrial Fibrillation Database on PhysioNet.

## Not done yet
- Not tried on a true phone, only at phone size. Safari was checked through its engine, not the app itself.
- The chat is on the plain page. The map leads to it, but it is not inside the 3D study yet.
