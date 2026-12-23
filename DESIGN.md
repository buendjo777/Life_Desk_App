# Desk — design

**The target:** `design/mockup/today-light.png` and `today-dark.png`, rendered from `design/mockup/today.html` with the demo vault's data. Match them closely for Today, and apply the same system to every other tab.

**Where it comes from.** Jose picked four dashboard shots as inspiration: a clinic dashboard with a floating dark sidebar, colour-block stat cards and a calendar rail; the same product's billing and week views; a project tracker with counted tabs; and a "Life OS" page with progress bars, a habit grid and a project board. Keep their structure. Replace their pastel pink, yellow and lavender with a darker, earthier palette (Jose: "nicer, more manly colours"). Copy no logo, name, illustration or exact layout.

## Principles
- **Heavy and physical.** Big type and neutral glass cards over one calm backdrop; light gives the depth. No shapes, no stripes or texture, no emoji, no photos.
- **One glance answers "what now".** Greeting sentence → stat cards → lists → right rail.
- **Colour marks the category, words carry the meaning.** Every status has a label.
- **Calm density.** An 8-point grid, generous padding, one line per row.

## Palette
Two strong colours and one bright accent, in three colourways (Customise → Colours). Hex values live in `Theme/Palette.swift`; views read tokens from `Theme.swift` and never hold a colour.

| Colourway | Field (strong 1) | Glow (strong 2) | Bright accent |
|---|---|---|---|
| **Midnight Ember** (default) | blue-black `#070D1F` | coral `#FF6A3D` | light coral `#FF8A5C` |
| **Oxblood Marigold** | burgundy `#6E1230` | crimson `#C8324A` | marigold `#FFC21A` |
| **Ink Saffron** | deep teal `#0E4D4F` | burnt orange `#E8742A` | saffron `#FF9E1B` |

- **Backdrop.** One calm surface: the field runs dark at the top into a low glow at the bottom, with a cool light at the top centre. No texture, no stripes. Light mode uses a pale version of the same two colours.
- **Glass.** Cards and rows are smoked glass in dark mode (the field colour at 50%) and white glass in light mode (66%), with a hairline edge lit from above. Panels that float over content (inspector, search results) are opaque.
- **Accent.** `focus` is the bright accent in dark mode and the hot strong colour in light mode. In Ember it is the glow's own hue, so the window reads as two colours, not three. It marks one thing at a time: today, the selection, the focus row.
- **Primary buttons and chosen pills** are the ink colour: white in dark mode, near-black in light mode.
- **Stat cards** are all the same neutral glass, with a faint corner wash of their signal colour (10% light, 6% dark). No shapes, no ornament: light does the work (see Stat card).
- **Signals.** `good`, `caution`, `info`, `alert`, each with a darker light-mode tone. They appear as chips, dots and a faint wash on stat cards, never as a block of colour.
- **Accessibility.** Reduce Transparency or Increase Contrast makes every surface opaque. Text on glass must reach 4.5:1 where the glow is brightest.

## Type
SF Pro (the system font). The mockup uses Inter as a stand-in.

| Role | Size / weight | Notes |
|---|---|---|
| Display (greeting) | 40 / Bold | Tracking −0.8 |
| Title | 28 / Bold | Tab titles on non-Today tabs |
| Section | 20 / Semibold | "Today's list", "Important emails" |
| Card title | 17 / Semibold | |
| Figure | 26 / Bold | `.monospacedDigit()` |
| Body | 14 / Regular · Semibold for row titles | |
| Small | 12 / Medium | Row subtitles, chips |
| Caption | 10–11 / Semibold, uppercase | Tracking +0.6, under figures |

## Layout
- Designed at 1440×900; minimum window 1100×600, opening inside the screen's free area (clear of the Dock). Below its full height the sidebar's tab list scrolls. Hidden title bar; the traffic lights sit on the sidebar.
- **Sidebar:** floating panel, inset 12 pt from the window edges, 24 pt corners. Slim by default: a 76 pt rail of icons that opens to 232 pt over the page while the pointer is on it, and closes when it leaves (Customise → Slim sidebar turns this off). Open, it shows: The "Desk" wordmark and a mode chip (LIVE or DEMO). Groups with small uppercase labels: **Focus** (Today, Studying) · **Pipeline** (Projects, Internship apps, Uni apps) · **Life** (Tutoring, History, Health) · **Machine** (System). Rows 36 pt with an SF Symbol, the label and a muted ⌘ shortcut. The selected row: a 3 pt `focus` bar on the left and a faint light fill. At the bottom: sync time, vault and run status.
- **Content column:** a 24 pt gap after the sidebar. A search field across the top (⌘F) with scope chips; the greeting; the summary sentence; then the tab's content.
- **Right rail** (Today, Tutoring): 336 pt, 24 pt from the right edge. Status chip and round `control` icon buttons on top.
- **Inspector:** a raised panel that slides over the right rail when a row is selected; Esc closes it.
- **Density:** Compact is the mockup. Comfortable multiplies spacing and padding by 1.25, makes rows 60 pt tall and shows up to two fewer rows per list. Both read their values from `Theme.swift`.

## Components
- **Stat card.** 24 pt corners, 20 pt padding, a card title, two to four figures with uppercase captions, an optional mini chart. A slab of glass with three kinds of light: a soft highlight that rests at the top-left corner and follows the pointer; a 1 pt rim lit in the card's signal colour on the side away from the light, which slides round the edge as the pointer moves; and a shade towards the foot, so the slab reads as thick. The geometric shapes are gone (decision 121); `Shapes.swift` now only draws the app icon.
- **Feedback.** Every action answers: ticks pop, Sync turns and then ticks, a confirmed proposal says so for a moment, and the inspector grows out of the clicked row. All of it off with Reduce Motion.
- **Accent.** `focus` marks only "now" and the selection. Categories use the other accents.
- **Nested corners.** Inner radius = outer radius − (border + gap), never below half the outer one. Cards 24 hold boxes of 12.
- **List row.** `surface`, 18 pt corners, 52 pt tall: a 34 pt round icon badge (accent tint), a semibold title, a muted subtitle, a capsule chip on the right. Selected: `focus` background.
- **Counted tabs.** Capsules such as "Focus 3 · Due 4 · Leftovers 3". Active: `primary` with `onPrimary`. Inactive: outlined.
- **Buttons.** Primary: a `primary` capsule with `onPrimary` text. Secondary: an outlined capsule. Icon: a 44 pt `control` circle with a `panelText` symbol.
- **Chips.** Capsules, 12 pt medium, tinted at about 25% of the accent with `ink` text; status chips always say the status.
- **Month calendar.** A week-number column, Monday first, weekends muted, today in a `focus` circle, small dots for events and deadlines, the month name in a `focus`-tinted pill between arrows.
- **Timeline.** A time column on the left, then event cards (`raised`, 16 pt corners) with an icon badge, title, place and time range. Past events at 45% opacity. Now: a dashed `focus` line with a time pill.
- **Progress bar.** An 8 pt capsule track in `line` with an accent fill; label on the left, value on the right.
- **Streak grid.** Seven rounded squares, Monday to Sunday: `good` = trained, `line` = rest.
- **Board columns** (Projects). Column headers with count chips; compact cards inside.
- **Money** (Tutoring). A donut (received vs pending), stat cards for received, pending and hours, and table rows with status chips and an action button.
- **Empty state.** One muted line plus a hint, e.g. "No exam set — add one in desk/settings.json."

## Per tab
- **Today:** as the mockup. Cards in two rows: Deadlines (caution) + Today (focus), then Inbox (info) + Health (good). Below: Today's list and Important emails side by side. Right rail: calendar, Needs confirmation, timeline.
- **Studying:** a hero card (caution: countdown, overall progress ring); today's target, with today's share of a list ticked right on the card; the study file's own lists under it (a header with the due day, days left and items to go, then two group cards per row); progress bars per topic in two columns (Theory, Problems); a plan chart (info: papers done against the plan line); the past-papers list with score chips; today's target.
- **Projects:** four board columns; the inspector shows the project's linked doc and the checklist.
- **Internship apps:** a row of stat cards (Open, Applied, Interview, Rejected); counted tabs Apply now · All targets; the table.
- **Uni apps:** a horizontal deadline runway with a today marker; a grid of programme cards (info) with a progress bar and days left; the Contacts Board section below.
- **Tutoring:** the billing layout: this year's donut (received against still to come) and three money cards (this month so far, owed, hours) on the left; rows carry the student's name; Waiting for payment cards with Send reminder; Month end; the payments table; right rail with this week's lessons.
- **History:** four stat cards (this year and last year in info, all time in good, best month in caution); 24 monthly bars (info, this month in the deep tone, the year under each January); By year and By student lists side by side.
- **Health:** stat cards (sessions, time, distance); the streak grid; 12-week bars (good); the activity list.
- **System:** navy cards with light text for the latest run and the models; the 14-day run strip; the history table with status chips.

## Customise and Welcome
- **Customise** is a drawer on the right edge, 372 pt wide, always a dark opaque panel like the sidebar. The page stays live behind it, so a change shows at once. Top: Look (appearance, the three colourways as rows with their colour dots, density, switches for the slim sidebar and motion). Below: the sections of the tab on screen, each with an eye and up/down buttons; a menu switches tab. Foot: Reset layout, and Vault and sync… (Settings). Esc or the cross closes it.
- **Sidebar geometry.** The slim rail's inner width (52 pt) is the span of the three traffic lights. Lights, icons and the sync dot share one centre line, and an icon does not move when the sidebar opens.
- **Welcome** covers the window on first launch where no vault exists: a glass card in three steps with a progress mark. 1: the name and three ways in (set up my own desk, open a folder, look around). 2: the optional tabs as a two-column grid of switches, each with one line on what it is for. 3: two optional connections (the Mac's calendar, a Claude hand-off). Shown once.
- **Customise → Tabs** is the same grid without the descriptions. Today cannot be switched off.

## Motion and accessibility
All motion is off with Reduce Motion, in Low Power Mode, in snapshots, and when Motion is switched off in Customise. The backdrop also stops while Desk is not the active app.
- **The day's tide.** The glow at the bottom of the window is a meter, not decoration: it rises and brightens as today's work gets done (today's study share plus the tasks due today), and a bright core appears on the horizon. The same number is written under the greeting on Today.
- **Drift.** Two colour fields move slowly (20 frames a second, no blur). They move faster when a deadline is within two days.
- **Depth.** A card rises 2 pt under the pointer with a shadow; the light on a stat card follows the pointer and its coloured rim slides round the edge; rows brighten.
- **Entrance.** Opening a tab, sections fade up one after another (360 ms, 45 ms apart).
- **Numbers.** Digits roll when a figure changes; bars and rings fill when they appear.
- **A tick.** The checkmark bounces and eight sparks fly out.
- VoiceOver labels on every icon button. Keyboard: ⌘1–⌘9, ⌘0, ⌘R, ⌘F, Space ticks, Return opens, Esc closes the inspector.

## Don't
- Pastel pink, yellow or lavender. Glassmorphism. Gradients. Drop shadows on canvas cards (only raised panels get a soft one).
- Photos, illustrations or avatars of people (use initials in circles).
- Colour-only status.

## The 3D portfolio
It has its own look; [BUILD.md](BUILD.md) tells how it is made.
- **One signature effect: the place itself.** Nothing decorative is stacked on top of it.
- **Colours:** near-black, white text, and one orange that marks what you can touch or where you are.
- **Words:** the system font. Big, tight titles; short lines of 16 points or more; one dark glass panel at a time, at the bottom left, or at the bottom on a phone.
- **Light:** one sun by day, lamps and far-off city lights by night. The lamp button changes between them, in every room at once.
- **Movement has a reason:** a device comes apart to show what is inside, a pulse travels to show distance. With Reduce Motion on, nothing plays by itself and the camera does not fly.
- **Always a way out:** the map, the plain page, Esc and the back button work everywhere.
