# Desk — design: "the instrument"

This is the branch `desk-base`: one app, two looks. This file describes the instrument look, which is the default, and then what glass changes. The earlier app (glass cards, sidebar, tide) is on `main`, with its own copy of this file. Pictures: `design/redesign/` (three of the glass look begin with `glass-`); the quant plan is `quant-*` in `design/screenshots/`.

**The idea.** Desk is a car's instrument, not a dashboard of cards. Jose asked for "more expensive, like Apple or Tesla" and "heavy", and he likes cars. So: one matte sheet, hairlines, wide numbers, and one gauge in the middle of every tab. It answers one question before anything is read: am I on time?

**Two looks, one kit.** `Theme.look` in DeskKit is `.glass` or `.instrument`. Desk has both, as Style in Customise; About Jose is always glass. A token that differs is written `by(glass, instrument)`, so a new block is drawn once and works in both. Changing Desk must leave About Jose's pictures byte for byte the same. **Glass** today has the earlier colours, type, rounded chips and the gradient behind; the structure, the bar and the gauge are shared. Its sidebar, moving background and cards are still to come.

## Rules
1. **The needle is now.** On every tab it stands at today, on that tab's own scale. The hot colour marks now and nothing else: the needle, the time under it, today in the calendar, this month in a chart.
2. **What is lit is done.** The band, the rim and the line under a figure fill with ink as things get done, spent or earned.
3. **Each fact stands once.** The gauge, the lines beside it, the sentence and the lists never repeat each other.
4. **A lamp means something.** A coloured dot stands only by what needs attention or has news: amber in a deadline's last week, red when it is late, green for an interview, an offer or a tick. Everything else is a plain word. A lamp always has its word.
5. **No boxes.** A hairline over each row and white space between sections. Only what floats has a plate: details, Customise, search, the plan's pop-up, menus.
6. **Shape says state.** Pointer or keyboard on a row: a soft plate. Its details open: the plate is inverted, ink with the sheet's colour on it.

## The gauge
270 degrees, 0.385 of the page's width, between 256 and 348 pt. From the outside in: the rim, the ticks, the band, the numbers, the figure. The needle crosses rim, ticks and band. At the foot: the date or time of the needle, then the difference in words.

| Tab | In the middle | Scale | Lit | At the foot |
|---|---|---|---|---|
| Today | time to the next event | 07:00 to 22:00 | the day's events; on the rim, one piece per piece of today's work | "0 of 6 done today" |
| Studying | days to the exam | 0 to 100% of the plan | what is done | "29% done in 16% of the time" |
| Studying, no exam ahead | days to the next test | the weeks of the quant plan, long ticks on the days of the tests | the share of each week that is ticked; on the rim, one piece per item of this week | "week 5 of 13" |
| Projects, Internships, Uni | days to the nearest date | the weeks ahead | a mark per date | what is done or submitted |
| Tutoring | hours taught this month | hours, up to what is planned | hours taught | "2 h more today" |
| History | earned this year | euros, last year marked | earned | "221 € ahead of 2025 by now" |
| Finance | spent this month | euros, a usual month marked | spent, fixed costs first | "325 € over the usual by now" |
| Health | time this week | hours, a usual week marked | time trained | "1 h 05 over the usual by now" |
| System | nights that ran | the last 14 nights | runs that worked | "last run 06:34" |
| Year | the day of the year, or the day under the pointer | 365 days, a full circle | three rings: spent, taught, trained | none |

- On a scale of amounts the needle stands where the usual stretch would be by now. On Finance the fixed costs count in full from the first day; only the rest is spread over the month.
- Nothing to measure, nothing shown: without a usual month or a start date there is no needle and there are no numbers.
- The pointer on a part of the gauge puts that part in the middle and lights its row; the pointer on a row lights its mark. A click opens it.
- The year's dial is 1.45 times the others (`yearDial`), because it holds a bar per day. Its rings are on a square-root scale.
- Any tab can have any gauge (Customise → Gauge).
- The band is drawn as filled pieces, not strokes. The numbers step aside for the needle and for the words in the middle. In a small gauge the foot uses its short wording.

## Colour
The colourways keep their names (Customise → Colours). Each is a sheet and a needle.

| Colourway | Sheet, dark / light | Needle, dark / light |
|---|---|---|
| Midnight Ember | `#0C0C0E` / `#F5F5F6` | `#FF6231` / `#C93A12` |
| Oxblood Marigold | `#140A0D` / `#F8F4F3` | `#FFC21A` / `#9E1B3F` |
| Ink Saffron | `#08110F` / `#F1F5F3` | `#FF9E1B` / `#B05700` |

- Two calm colours, sheet and ink, and one loud one. Ink is nearly white on dark and nearly black on light; muted text is a grey of it.
- Charts and categories are ink too, dim to full. Signals (`good`, `caution`, `alert`) are lamps, numbers over the usual, and the part of the band past the mark.
- Every text reads at 4.5:1 or better and every lamp at 3:1, in all three colourways, light and dark (`ThemeTests`).
- Reduce Transparency or Increase Contrast makes plates and lines stronger.

## Type
SF Pro. Titles and figures are SF Pro Expanded: wide, like the numbers on a dial.

| Role | Size | Weight |
|---|---|---|
| Greeting and tab title | 42 expanded | Semibold |
| The gauge's figure | 46 expanded, smaller in a small gauge | Semibold |
| Figures | 27, 21 and 16 expanded | Semibold |
| Section title | 16 | Semibold |
| Row title | 14 | Medium |
| Second lines, words of a status | 12.5 | Regular, Medium |

No uppercase labels, no dots between words in Desk's own text. Titles from the vault or a calendar stay as they are.

## Layout
- Designed at 1440×900. Jose's window is 1440×796; the smallest is 1100×600. Margins 40 pt. Everything reads its size from `Theme.swift`.
- **The bar**, 52 pt: the window's lights, the tabs as words in their four groups, centred over the gauge; on the right Demo or Live, when the run last worked, search, sync, Customise. The tab words are always visible, so the page has the full width.
- **The head of a tab:** left the title, one sentence and the lines beside the gauge; the gauge in the middle; right, what comes next.
- **Below:** sections in two or three columns, each a title, a hairline and rows. An empty section takes no room.
- One layout (`PageFlow`) places the parts of every page, so the gauge stays one view and its needle swings from tab to tab. When the block on the left is longer than the gauge (the quant week), the right side runs on beside it, and in a narrow window the next dates stand under the gauge.
- **Blocks** can stand in four places: left of the gauge, right of it, below, below on the right. Each has a home; `TabLayout` lists them all once. A block must read well in the narrowest place: scales go under a chart, column names stand upright, filters become a menu.
- **Three tabs of his own** hold any blocks. In a narrow window the last tab words go into "More".
- **Rows** are 50 pt (60 in Comfortable): an icon, initials or a tick, a title, a second line, and on the right a figure or a word.
- **Details** stand beside the row they belong to, on the side with room, level with it, never on it (`DetailsPlace`). From search or a key they stand in the top right corner. Esc or the cross closes them.
- **The plan** opens in a pop-up over the page, 1020 x 780 at most, with the page stepped back behind it. Left: the goals of the week, the one he is on first, and the pages of the plan. Right: one page, its title on the line of the cross. A goal is a list of steps with numbers; the number ticks its step, and under each step stands what to open, a line each: the symbol says video, PDF, problem or page, the right edge how long it takes or where it leads, then "opened". The hot colour marks the step he is at and no other. A long list of links shows five, from the next one on. A note is drawn whole; one with more than three headings is folded at them. Esc, the cross or a click beside it closes it, and so does anything else that opens; only the search goes over it.
- **Find** (⌘F) is a panel over the page: one field, scopes, results. Arrows choose, Return opens. An answer is one large figure, what it counts, its time, and a few lines behind it. Another month rolls the digits; another question is another figure.
- **Cockpit** (⌘D) covers the window: three gauges, the middle one larger, a menu under each, and today's three. A panel, a tab or an item's details leave it. Until he picks his own gauges, one with nothing to show gives way to the next.
- **Customise** (⌘K) is a panel on the right edge; the page behind it changes at once. Look, tabs, the blocks of the tab on screen, and setups. Blocks are saved by id: never change one.
- **Welcome** uses the gauge to count its three steps.

## Per tab
- **Today:** deadlines | gauge | timeline. Then today's three, today's list (Focus, Also due, Leftovers), important emails, needs confirmation; drafts, waiting, study today, the month.
- **Year:** spent, taught, trained | the year's dial | the day under the pointer. Then what goes with what.
- **Studying:** the parts of the plan | gauge | today's target. Then Jose's own lists, the topics to review, theory and problems, past papers against the plan. Under them, as a second part with its own title, the quant plan.
- **Studying, no exam ahead:** what to do now | gauge | the next three dates, "Plan and notes", and the parts of the plan. On the left the next step of one goal in large type, with one filled button: it opens what the step needs, and once that is open it is "Step done". Under the buttons four small lines: what the goal is about, the step after this one, when it is done, its time. Then the other goals of the week, each with its "Done when", the 15 minutes of every day, and what next week is about. In the parts of the plan the hot dot marks the one he is in; only this one and the next have a line of their own, and past ones are muted. Everything else is in the pop-up. What past weeks left open is one line and never red. The exam that is over is the last line of the page and opens in full.
- **Projects:** active | gauge | waiting and frozen. Ideas below.
- **Internship apps:** gauge | the deadlines after the nearest. Then the board.
- **Uni apps:** programmes | gauge | the next step of each, to tick in place. Then the step grid and the contacts.
- **Tutoring:** money | gauge | this week's lessons. Then waiting for payment, month end (this month opens under it, to send early), the payments. The message panel has one switch, for the student's other unpaid months.
- **History:** best month and all time | gauge | by year. Then 24 months and by student.
- **Finance:** balance and received | gauge | by category. Then money ahead, insights, budgets, fixed costs, the calendar, trips, months, places, payments.
- **Health:** last night's signs, each on its usual range | gauge | activities. Then the nights, sessions, distance and streak, twelve weeks.
- **System:** the latest run | gauge | models. Then In step (one line when all is well), the history and the way to the portfolio page.

## Motion
- **The one effect:** when Desk opens, the needle runs up the scale and back to now, once. When a tab opens it swings to its place; on Year it draws the days as it passes them.
- Everything else answers an action: a tick pops, sync turns and then ticks, a confirmed proposal says so and offers Undo, digits roll, lines fill.
- The background never moves. All motion is off with Reduce Motion, in Low Power Mode, in snapshots, and with Motion off in Customise.

## Keyboard and VoiceOver
⌘1 to ⌘9 and ⌘0 for the tabs, ⌘R sync, ⌘F find, ask or add, ⌘D the cockpit, ⌘K Customise, Space ticks, Return opens, Esc closes. Space and Return act on the chosen row, which is let go when the tab changes. Every button has words; a row is a button only when it opens something, and it says its status. The gauge reads out as one sentence.

## Where this bends Jose's design rules, and why
- **"Shapes on cards are childish"** (121). The gauge is a shape, but one that measures. There is one, it is the page's only picture, and there are no cards.
- **The sidebar** (111). Ten words fit across the top, are always readable and give the page 76 pt more.
- **The day's tide.** It was a glow whose height had to be learned. The rim of the gauge says the same in countable pieces.
- **The loud colour for now *or* the selection** (154). It is now only "now"; an open row is inverted instead.

## Don't
- Cards, glass, glows, gradients on things, textures, photos, emoji.
- A second loud colour, or the hot colour for anything but now.
- A lamp for "all is well". A status without a word.
- Icons for the tabs, uppercase labels, dots between words, sparkle icons.
