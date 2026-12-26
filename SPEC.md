# Desk for Mac — build spec

**The canonical spec for the app.** It lives in this repo (`buendjo777/Life_Desk_App`). A summary and the status are in the Proyecto Nini Project (`claude/desk-app.md`); the nightly agents, the vault and the safety rules are in `claude/life-os.md` there.

## What it is
A native macOS app called **Desk**: a full window, not a menu-bar widget or a web view. Ten tabs: **Today, Studying, Projects, Internship apps, Uni apps, Tutoring, History, Finance, Health, System.** It reads what the nightly cloud agents write into Jose's private vault (`jose-brain`), Jose's own notes and his Mac calendar, and hands work back to Claude in one click. It ships with `demo-vault/`, invented data for every tab, which is also the portfolio showcase.

## How to build it
- **All at once.** One build session builds everything in this spec, following "Build order". No phases, no dates.
- **Against `demo-vault/`.** Every tab must render fully from it. The live vault doesn't exist yet; when it does, Jose points Settings at it and nothing else changes.
- **Stop only** for something only Jose can do (install Xcode, grant a permission), and say exactly what.

## Hard constraints
- **Zero cost.** Swift and Xcode are free. Ad-hoc signature (`codesign --force --deep --sign -`). No Apple Developer Program, no notarisation, no App Store.
- **Built on the Mac** by Claude Code with the Xcode toolchain (`xcode-select -p` must point at Xcode, not only the Command Line Tools).
- **A Swift package, not a hand-written Xcode project.** `Package.swift` with one executable target. `scripts/build-app.sh` builds in release, assembles `Desk.app` (binary, `Info.plist`, icon, bundled `demo-vault/`), signs it ad hoc and copies it to `~/Applications`. The package still opens in Xcode.
- **No server, no credentials.** The app never holds Gmail, Calendar, Garmin or Claude tokens. The cloud agent reads mail; `scripts/garmin.py`, outside the app, reads his watch; the app reads files. The live calendar comes through EventKit, which uses the accounts already on the Mac.
- **One writer per file.** The app never writes `agent/`. In Live mode it writes only Jose's own files (`VaultWriter` has the list): ticks in `TASKS.md`, the study file, `Career/Quant/Quant progress.md` and `uni/*.md`; new tasks under `## Inbox` in `TASKS.md`; statuses in `internships/board.json` and `contacts/board.json`; clicks in `desk/decisions.jsonl`; `tutoring/payments.csv` (local, never committed). A tick shows at once. Committed changes are synced once ticking pauses for 2 seconds: one commit per file, then the sync below. A failure shows a banner.
- **Demo mode never writes to disk.** Ticks and clicks change in-memory state only.
- **Calendar writes only on Jose's click.** Add creates the event through EventKit. EventKit cannot add participants ("EventKit cannot add participants to an event nor change participant information", Apple, `EKParticipant`), so no invitation can leave his account. The event gets a title and times only: no notes, links or locations taken from email.
- **Untrusted text stays text.** Anything that came from email (`email` rows, `evidence`, draft bodies) renders with `Text(verbatim:)`: no Markdown, no links, no attributed strings. Links are built by code from IDs.
- **macOS 14 (Sonoma) or later, SwiftUI, Swift 5.9+.** No third-party packages.

## Architecture
```
cloud nightly agent ──writes──▶ jose-brain (private GitHub repo, separate)
                                  agent/snapshot.json       brief rows
                                  agent/runs.jsonl          one line per run
                                  agent/drafts/*.md         reply drafts
                                  agent/exports/strava.json last 12 weeks
                                  Masters/ Research/ …      Jose's docs (Nini Project copies, Obsidian wikilinks)
                                  TASKS.md study/ projects/ uni/ internships/ contacts/ desk/   Jose's files
Mac: git, both ways ────▶ local clone of jose-brain ──read──▶ Desk.app
Mac: macOS Calendar (Google account added) ──EventKit──▶ Desk.app
Mac: tutoring/ (inside the vault folder, gitignored) ──read/write──▶ Desk.app
Phone: the web Desk (claude.ai) reads the same snapshot rows
```
- **Two repos.** This one (`Life_Desk_App`): the app and `demo-vault/`, public later. `jose-brain`: the private vault, never published.
- **Modes.** *Live* reads the vault path set in Settings (default `~/jose-brain`). *Demo* reads the bundled `demo-vault/` and pins the clock to `demo_today` from its `desk/settings.json`, so the demo always looks the same. Demo is the default until a live vault path is set and exists.
- **Up to date (Live).** Every minute, and whenever the window comes back into view, Desk looks at the files' times and reads the vault again when one changed, so a note saved in Obsidian shows at once. While nobody can see the window (locked screen, Dock, another Space) nothing is drawn; it catches up when it is back in view. A change in the Mac's calendar is read 2 seconds after the last one.
- **Sync (Live).** Desk need not stay open: it syncs the moment it opens, before the window is drawn. Then every 15 minutes, 3 minutes after the last change to a note, before the Mac sleeps, when Desk quits with unsent notes, when the window comes back into view 5 minutes or more after the last try, and on ⌘R. The minutes go by the clock, so a slowed-down app or a Mac that slept syncs as soon as it can. With `/usr/bin/git` and Jose's existing git credentials (`VaultGit`):
  1. **Save.** Every note that changed on this Mac, whoever changed it (Jose, Obsidian, Claude), goes into one commit. An automatic round leaves a note alone until it has been untouched for 3 minutes, and comes back for it; ⌘R, quitting and sleep do not wait, and ask git what GitHub lacks. Left on the Mac and named under "In step": code (`.claude/`, `scripts/`, `tests/`: a new version of the nightly run reads no email until it has passed its check), files over 20 MB, JSON with a mistake in it, and more than 10 notes that vanished at once, until he says what that was. `tutoring/`, `finance/`, `private/`, hidden and gitignored files are never touched.
  2. **Bring in and send.** Fetch, fast-forward or rebase, push; once more when GitHub got something new in between.
  3. **Two versions of one file** are put together (`NoteJoin`): what one side changed is taken; of what both changed, both lines stay, this Mac's first; a checklist item stays one item, ticked if either side ticked it; the boards are joined entry by entry; a file only one side deleted stays. The note is named under "In step" until he has seen it. In `agent/`, which only the nightly run writes, GitHub's copy wins and a local edit is kept in `.git/desk-set-aside/`. Code changed on both sides stops the sync, and the banner names it.
  On failure, a banner; never a silently stale view.

## Data contract
Unknown fields are ignored. A missing or malformed file gives an empty state with a one-line hint, never a crash. Dates are ISO 8601: a date (`2026-11-12`) or a datetime with an offset (`2026-11-18T12:30:00Z`). Times display in `settings.timezone`.

### `desk/settings.json`
`name` · `timezone` · `scheduled_run_local` (`"06:18"`, the live run) · `exam {title, file, mode_starts, mode_ends}` · `tutoring_calendar` · `tutoring_locale` · `currency` · `links {internship_board, contacts_board, run_now}` · `demo_today` (demo vault only).

### `agent/snapshot.json`
A JSON array of rows. The web Desk reads the same file.

| Field | Type | Notes |
|---|---|---|
| `id` | string | Unique |
| `section` | `run` · `deadline` · `today` · `confirm` · `event` · `draft` · `waiting` · `email` · `workout` | |
| `rank` | integer, optional | Order within a section |
| `title` | string | For `email` rows: the sender |
| `detail` | string, optional | For `email` rows: the one-line summary |
| `when` | ISO 8601, optional | |
| `source` | string | A vault path, `Gmail <thread id>`, `Calendar` or `Strava` |
| `mode` | `manual` · `nightly` | `run` row only |
| `subject` | string, optional | `email` rows |
| `tag` | `needs_reply` · `deadline` · `fyi` | `email` rows |
| `action` | `tick` · `add_event` | `confirm` rows |
| `event` | `{title, start, end, all_day}`, optional | `add_event` and `event` rows |
| `evidence` | string, optional | The email line behind a proposal. Untrusted |

`deadline` rows are parsed by code from `Masters/Deadlines 2027.md` (the first table with `Closes` and `Programme` columns); that doc stays the master. A programme's rounds are the lines that start with its school (its note's title up to " · "); the next one counts. Desk reads them from the doc itself, by the same rule as `scripts/desk.py`, so a programme swapped in the notes is right at once; the run's rows only add the exam. The day in the doc is the day that is shown and counted, also when its hour ("23:59 UK") is after midnight here; the programme stays open until the moment itself. A submitted programme has no deadline left.

### Jose's docs
`Masters/Deadlines 2027.md`, `Masters/Programme comparison.md` (one `###` heading per programme, grouped under `##` sections) and each project's `doc:` file are copies of the Nini Project docs. They contain Obsidian wikilinks (`[[Note]]`, `[[path|label]]`), which Desk shows as plain text (the label, or the note's name). They render as trusted Markdown; a `doc:` path under `agent/` is never loaded. The Sunday run on claude.ai keeps the calendar in the deadlines doc the same as the project's, through `scripts/check_deadlines.py` in the vault. That script leaves `Masters/deadlines-checked.json`: `{checked (the day), calendar: [the rows both agreed on]}`. A row that is not used has "Not used:" before its name; a remark stands in brackets.

### Other agent files
- `agent/runs.jsonl`: one JSON object per line: `started_at, finished_at, status (ok|failed|aborted), mode, agents [{name, model}], messages_scanned, drafts, usage_note, failures [string]`.
- `agent/drafts/<date>-<slug>.md`: front matter `to, thread, status (unreviewed|reviewed), created`; the body is the draft. Untrusted text.
- `agent/exports/strava.json`: the last 12 weeks: `[{id, date, type (Run|Ride|Strength|Swim|Walk), name, duration_s, distance_m?, avg_hr?}]`.

### His watch
`~/Library/Application Support/Desk/garmin.json` in Live (`health/garmin.json` in the demo vault), written by `scripts/garmin.py` and never committed: `{updated, days: [{date, sleep_s, deep_s, rem_s, bed "23:41", up "07:12", score, hrv, hrv_low, hrv_high, resting_hr, battery_high, battery_low, stress, steps}], activities: [as in strava.json]}`. A day's `date` is the morning its night ended. Every field but `date` is optional; where it has activities they replace the Strava file's.

### Jose's files
- `TASKS.md`: Markdown checkboxes under `##` sections. Due date as `📅 YYYY-MM-DD` (Obsidian Tasks format).
- The study file (path in `settings.exam.file`): front matter `exam, date, plan_per_day, plan_start` and optional `counts` (`Carnicero = Hoja, Vídeos = Sesión`: an extra figure on the exam card per pair, counting list items whose title starts with the prefix); sections `## Theory` and `## Problems` (one checkbox per topic) and `## Past papers` (`- [x] June 2025 — 2026-11-08 — 6.5/10`; unticked papers have no date or score). Optional `## Review`: concepts to practise through the papers, one checkbox each, with indented bullets as notes; shown first on Studying and kept out of every progress figure. Optional `expected: 7/10`: the grade Jose expects. Once the exam has started, Studying folds into one "Expecting results" card (with `expected`, coverage and papers) until `settings.exam.file` points at a new study file.
- `Career/Quant/quant-plan.json` (Desk only reads it): his plan for quant and AI lab applications. Everything but an item's `id` and `title` is optional: `hours {low, core, full, daily_minutes}`, `daily [{until, text, links}]`, `phases [{name, weeks [first, last], line}]` (the one after the last week names the autumn), `weeks [{number, start, end, theme, dates [{date|null, text}], items [{id, kind (study|coding|algorithm|project|apply|test|extra), subject, title, about, steps [{do, links}], detail, hours, low_hours, links, done_when, deadline, algorithm_id, algorithm_test}]}]`, `projects [{id, name, dates, pitch, question, kill_rule, links, steps [{id, title, done_when, items}]}]`, `tests [{id, name, how, link, march, june, ready}]`, `algorithms [{id, name, core}]`, `subjects [{name, know}]`, `firms [{wave, firm, where, roles, when, visa, fit, note, link}]`, `offers [{when, do}]`, `autumn [{month, text}]`. What has no id, name or start date, and the second of two items with one id, is left out and counted in a line above the week.
    - A link is `{label, url, kind (video|pdf|problem|page), minutes}`, `{label, tab}` for one of Desk's own tabs, or `{label, note}` for one of the plan's notes: on the page Desk has for it, else in Obsidian, where it can be written in. Without a `kind` its address decides. Only `http` and `https` open.
    - `steps` are what he does for a goal, in order, each with what to open for it. Without them `detail` is the only step. Links of the goal itself belong to its first step.
- `Career/Quant/Quant progress.md`: one line per item of the plan, `- [ ] text ^id`. The only place the quant ticks live. A tick sets the one character in the box of the only line that ends in `^id`; with no such line, or more than one, nothing is written and Desk says so. A project step is done when all its items are ticked, an algorithm when its item is. Ticks of single steps, opened links and the goal he is on are bookmarks in the app's preferences, not in the vault.
- `Career/Quant/Quant test log.md` (Desk only reads it): in its first table a column per test, headed by the test's letter, and a row per day. The latest score of each shows.
- The other notes in `Career/Quant/` (Desk only reads them): shown whole in the pop-up of the plan.
- `projects/<slug>.md`: front matter `title, status (active|waiting|frozen|idea), next, next_date?, doc?` (`doc` is a vault path, e.g. `Research/EMG project.md`). Body: sub-items as checkboxes. Never restates the doc's facts.
- `uni/<slug>.md`: front matter `title, deadline_row` (a snapshot `deadline` id) and `comparison_heading` (a `###` heading in `Masters/Programme comparison.md`). Body: the checklist (portal, CV, statement, letters, transcript, fee, submitted). One he is only considering has "(maybe)" in its title, and its first step is to decide.
- `internships/board.json` (Jose's, edited from Desk): `{checked (the day of the last scan), openings: [{id, order, company, title, location, start, duration, language, eligType (graduate|convenio), eligibility, fit, url, status, notes, added}], targets: [{id, name, kind, track, place, placeOrder, priority, status, url, why, notes}]}`. Status words: Not started, Researching, Applied, Interviewing, Offer, Rejected / closed.
- `contacts/board.json` (Jose's, edited from Desk; the Sunday run on claude.ai brings in what his notes there record): `{checked (the day of its last pass), contacts: [{id, name, prog, progOrder, uni, lab, role, why, paper, contact, url, priority, status, notes}]}`. Status words: Not contacted, Email drafted, Email sent, Replied, Call booked, No reply.
- `desk/decisions.jsonl`: one line per click: `{at, row, action (add|dismiss|confirm|reopen)}`. The agent reads it, so it never re-proposes and can count clean confirmations.
- `calendar/events.json` (**demo vault only**): `[{id, calendar, title, start, end, all_day, location?}]`. Stands in for EventKit in Demo mode.

### `tutoring/` (local only)
Inside the vault folder, so Obsidian sees it; listed in the vault's `.gitignore`, so it never reaches GitHub or the cloud agent.
- `students.md`: a table `Initials | Level | Subject | Rate (€/h) | Pays by`.
- `payments.csv`: `month,initials,lessons,hours,amount,sent,paid` (dates, or empty). An eighth cell, `2` and up, marks the invoice for lessons given after a message that went out before the month was over.
- `notes/<initials>.md`: `## YYYY-MM-DD` entries, newest last.
- `template.md` (the monthly message) and `template-reminder.md`: what a student's first message starts from, with the placeholders `{parent} {student} {month} {lessons} {hours} {amount} {method}`. Desk only reads them.
- `messages/<initials>.md` and `messages/<initials>-reminder.md`: that student's own wording, written by Copy. `…-2-months.md` is the one for two months at once: there `{month}`, `{lessons}`, `{hours}` and `{amount}` are the whole message, `{month1}`, `{amount1}` and so on one month. `{MONTH}` writes it in capitals.
- `contacts.json`: `{initials: {parent, student, phone}}`, the phone in international format. The only file with names, and it never leaves the Mac.
- Initials everywhere else. GDPR likely applies (paid work is not a "purely personal or household activity"), so keep only what invoicing needs.
- Messages format `{month}` in `settings.tutoring_locale` (e.g. `es_ES` → "octubre").
- **Classes importer.** Jose's tutoring log is one Notes note, "Classes": month headings, `Name (rate): (dd/mm), (dd/mm)x1.5` lines, month and family totals, and other text that is ignored. In Live mode Desk reads it through `osascript` on launch, on Sync Now and after a Settings change (never on the 15-minute timer), and writes `tutoring/`: `lessons.csv` (every month and student), `payments.csv` (this term) and `payments-archive.csv`, `students.md` and `students-archive.md`, `contacts.json`, `lesson-dates.csv` (one row per dated lesson) and `classes-review.md` (what to check). Rates: a number in the note, else an amount on the line, else Jose's rate in `tutoring/import.json` (before the note writes one), else an exact fit to the month's total, else the student's previous rate. A re-import keeps sent and paid dates, this month's invoices, the figures of an invoice sent before its month was over, phone numbers, parents, subjects and payment methods. It refuses unless `tutoring/` is gitignored and never runs in Demo. `Desk --import-classes [--dry-run]` runs the same import from the terminal (through `open`, so the Notes permission is Desk's) and prints counts, euros and initials only. The import stops and changes nothing when the note is locked or holds no lessons, or when `import.json` or `contacts.json` has a mistake in it. Initials stay with their student for good, and a payment that is settled, sent or paid stays when its month is cut from the note.

## Tabs
A bar of tab words across the top, one gauge per tab and the page under it. See DESIGN.md. ⌘1–⌘9 in this order; ⌘0 opens Portfolio. Below, a "card" is a section of the page; what each tab's gauge measures is in DESIGN.md's table.

**Find** (⌘F) does three things in one field.
- *Search*, below.
- *Ask*: money spent, received or earned, the balance, who owes him, lessons, training, distance, sleep and deadlines, over a day, week, month, year or "last 3 weeks", in English or Spanish; totals, counts, averages, the most and the last. A word that is neither known nor a name in his data gives no answer. On macOS 26 a question the rules cannot read is offered to the Mac's own language model, which only rewords it.
- *Add*: "add call the lab tomorrow" puts a line under `## Inbox` in `TASKS.md`.

Search (a panel over the page) covers tasks, emails, projects, applications (programmes and internships) and people (contacts, and students by initials), on the tabs that are shown. Case and accents do not matter. The arrows choose a result and Return opens it.

Every countdown closes at the deadline's exact time, not at midnight, and follows the clock while the app is open. A date without an hour lasts the whole day, the exam's too. Once past, a deadline leaves Today's deadlines and the gauge; a programme card or an opening still marked open moves behind the others and fades. A tick inside the inspector keeps the inspector on its item.

1. **Today**
   - The greeting and one summary sentence built by code, e.g. "4 due today, 3 leftovers, 2 to confirm. 16 days to the exam, 19 to Alpine Tech."
   - **Deadlines** (the nearest three, days left) · the gauge (the day from 07:00 to 22:00 with its events, the time to the next one, and one piece on the rim per piece of today's work).
   - **Today's list**, tabs Focus (the `today` rows) · Also due (TASKS.md items due today, minus titles already in Focus) · Leftovers (unticked items dated before today). Worked out by code; no AI.
   - **Important emails**, tabs All · Needs reply · Deadline: sender, subject, summary, tag, Open in Gmail. As of the last run, not live. Tutoring email is never scanned.
   - A month calendar; **Needs confirmation** (ticks, and proposed events with Add and Dismiss; deadlines and changes to existing dates are always confirm-only; **Undo** takes back the last click, with the event it added or the task it ticked); today's **timeline**, where an event shows on every day it touches.
   - Drafts and Waiting open in the inspector.
   - **Today's three**: one application, one person to write to and one step of a programme, each with a button that finishes it and Skip until tomorrow; how many wait, and the day they are done at three a day.
   - **Year** (its own tab): 365 days on one dial in three rings (spent, taught, trained), any earlier year, the day under the pointer line by line, and **What goes with what**: pairs that differ clearly between two kinds of days.
2. **Studying.** The exam in `settings.exam`: countdown, overall progress, progress per topic for theory and problems, past papers done against the plan line (`plan_per_day` from `plan_start`; each paper gets a day in file order, and an open paper past its day is late), today's target. Jose's own lists: any other `##` section with checkboxes, such as `## This weekend — due 2026-11-15`, with its `###` headings as groups. A `### Past papers` group inside a list (numbered or not) holds the papers instead of the section: they keep scores and the plan chart, show as that list's items, are worked in its order and count once. A card per group shows progress, the items, and the video time left when titles carry minutes (`· 105 min`). Until a list's due day, today's target is its share for today: in each group, the items open this morning ÷ the days left, rounded up, less the ones ticked since. After the due day the list shows as late, and the paper plan sets the target again. Between `mode_starts` and `mode_ends` (exam mode) it becomes the first screen, and Today hides drafts and waiting. With no exam set: an empty state, or the quant plan.
   **The quant plan** (`Career/Quant/`) is the other part of this tab. While an exam is ahead it stands under the exam, with a title of its own. Once the exam is over the plan leads the tab and has the gauge, and the exam is the last line of the page: a click opens its whole study plan as it was before the exam, and it stays open or closed as he left it.
   - **On the page** stands only what to do. Now: the goal he is on, its next step in large type, and a button that opens the video, PDF or page the step needs. "Step done" brings the next step, "Goal done" ticks the goal in `Quant progress.md`. Under the buttons: what the goal is about (`about`, else the pitch of its project), the next step, `done_when`, and its hours and deadline; a line with nothing to say is left out. Then the other goals of the week with their ticks, hours and "done when", what past weeks left open as one line, the 15 minutes of every day, the theme of the week after, and the next three dates. The sentence under the title says what the week is about.
   - **The plan** stands beside it: what all of it is for (`goal`), and its parts with the day each begins. The part he is in and the next one say what they are for. A click opens the weeks of a part in the pop-up.
   - The goal he is on is the last one he worked on, until it is done; else the nearest deadline of the week; else its first open goal. Work on a goal of a week to come does not change it.
   - **A click on a goal, on a week of the gauge or on "Plan and notes" opens the pop-up** over the page. On its left are the goals of the week and the pages of the plan, on its right the chosen one. A goal: what it is about, its steps in order, each with its links, an algorithm's test, "done when", and the notes on it. The pages: the overview, all weeks by the parts of the plan and the autumn after them, progress (a bar per subject without the extras, core algorithms, project steps, tests, applications, what past weeks left open, and what he has to know), projects, tests with their bars and last scores, firms by wave with filters for place, visa and fit, what to do with an offer, and every other note of the folder. A note is drawn whole: headings that open and close, lists, tables, and links to other notes that stay in the pop-up. "Open in Obsidian" is on each.
   - **The size of a week** is 15, 28 or 42 hours: 42 shows everything, 28 leaves out `extra`, 15 shows only goals with `low_hours` above 0, with those hours.
   - Progress, projects, firms, what to know, tests, offers and notes are also blocks for the page. They are off until he adds them in Customise.
   - A file that is missing or broken is named above the week, with what is wrong.
3. **Projects.** Active on the left, Waiting and Frozen on the right, Ideas below; one row per project with its next step and date. The inspector renders the linked doc (trusted Markdown, wikilinks as plain text) and the sub-item checklist. Open in Obsidian, Open in Claude.
4. **Internship apps.** From `internships/board.json`, Jose's internship board in the vault: its "openings" are Apply now and its "targets" the rest. Jose sets each one's status from Desk (a menu on the status chip). Desk rewrites only that line, then commits and syncs. The Monday scan routine adds new postings, marked New for a week. Without it, from `internships/targets.json`: counts per status; tabs Active · All targets; rows with company, role, city, eligibility (Graduate OK or Needs convenio), status in the board's own words, deadline, next step and an Apply button that opens the posting. The inspector adds start, duration, language, eligibility, fit and notes. Only without the file: an Open board button (`links.internship_board`), since the board on claude.ai is an old copy.
5. **Uni apps.** The programmes, one row per `uni/*.md` with days left and checklist progress; the next step of each, to tick in place; the **step grid**, programmes against steps; the deadlines as marks on the gauge (two programmes of one school on one day are one mark); the inspector shows that programme's section of the comparison doc. The Contacts Board from `contacts/people.json` (counts by status, list), or an Open board button.
6. **Tutoring.**
   - This month: lessons, hours and amount per student from the Classes note (`lessons.csv`), with the student's name; without it, from the tutoring calendar (event titles are initials; amount = hours × rate).
   - Lines beside the gauge: this month so far, owed, and this year received (paid invoices for this year's months) against still to come (owed, plus this month so far). The hours are on the gauge.
   - **Waiting for payment**: sent, unpaid rows, each with **Write reminder**.
   - **Month end**: for a finished month not yet sent, **Write message** per student, then Mark sent. Under it, **Send <this month> now** opens the students with lessons so far, to write to before the month is over. Lessons given after such a message show up as an invoice of their own.
   - The payments table, archive included, with status chips (Not sent · Sent · Paid) and Mark paid.
   - This week's lessons: the ones logged in the Classes note (`lesson-dates.csv`), then the calendar's still to come. The inspector shows the last note and the student's history.
7. **History.** From `tutoring/lessons.csv`: earned this year, last year, all time and in the best month; euros per month for the last 24 months; each year (lessons, hours, students, change on the year before); each student's total, former students included, with their name.
   - **Finance** (no ⌘ number; shown once there is data). From `finance/transactions.jsonl` and `finance/accounts.json`: balance, spent and received this month, a usual month; **money ahead**, the balance day by day to the end of August with three scales for what if; spending by category with icons (this month, last month, 12 months), insights, budgets per category, fixed costs, a spending calendar, trips (the all-day events of two days or more in his iCloud calendars whose title names a place (from the GeoNames list bundled as `data/places.txt`, so nothing is looked up online) or has one of the `trip_words` in `desk/settings.json`, read on the Mac like the rest of the calendar; each counts what he spent during it plus travel bookings paid up to 120 days before it, and opens to every payment; Demo uses `calendar/trips.json`), spending per month for 24 months, top places, and every payment. Categories are guessed from the payment's name; Jose changes one from its chip, and his choice is kept for that name in `finance/categories.json`. Budgets are set in `finance/budgets.json`. These two are the only finance files Desk writes, and they are never committed. Desk only reads these files. The vault's `scripts/bank.py` writes them with read-only bank access, and its key never touches Desk or the vault.
8. **Health.** Hidden while there is no data. From his watch's file, or an optional `agent/exports/strava.json`: last night's signs against his usual range, the last 14 nights, this week's sessions, time and distance; a 7-day streak grid; 12-week bars; the activity list.
9. **System.** "In step": whether the notes, GitHub, the nightly run and the weekly runs agree, and each thing that does not, in plain words, with what can be done about it (`Store.outOfStep`); the lamp in the header lights up for it. Run history from `runs.jsonl` (time, status, duration, models, failures, usage note); a 14-day strip of runs; models used. This is the showcase panel.

**Run-status rule** (the same as the web Desk): red when the last successful run is older than the latest scheduled run (`scheduled_run_local` in `timezone`, with 60 minutes' grace) or older than 30 hours; amber for a manual snapshot; green otherwise. Always with a word, never colour alone.

## Built to iterate
The Today mockup is V1 and a little dense, and Jose will keep changing the look. So:
- Every colour, font size, radius and spacing value lives in `Theme.swift`. Views use tokens, never literals.
- Every card and section is its own view, listed once per tab in a `TabLayout`. Adding, removing or reordering one is a one-line change.
- **Customise** (the sliders button in the bar, ⌘K, or View → Customise…; a panel on the right, not a sheet): the style (Instrument or Glass), appearance, colours, density (Compact or Comfortable) and motion; the tabs, with up to three of his own; and per tab its gauge and its blocks: show, hide, reorder, move to another place, or add from any other tab (also View → Add a Block). Saved as app preferences, not in the vault. Reset restores the defaults.
- **Setups** keep all of that under a name, except appearance and motion.
- **Cockpit** (⌘D): three gauges of his choice and today's three, over the whole window.


## Integrations: what is possible and what is not
- **WhatsApp: never read.** Reading a personal account needs an unofficial tool, and WhatsApp's terms forbid access "through automated or other means" and allow suspending the account (https://www.whatsapp.com/legal/terms-of-service-eea). Sending uses the official click-to-chat link with prefilled text (https://whatsapp.com/faq/en/general/26000030); Jose presses send.
- **Calendar.** Live: EventKit with full access (`NSCalendarsFullAccessUsageDescription`; Apple TN3152). Google's own "Show events from Gmail" adds flights, trains, hotels, restaurants and tickets; it is off by default in the EEA (https://support.google.com/calendar/answer/6084018). Anything else arrives as an `add_event` proposal. Agents never write the calendar.
- **Garmin.** Garmin has a free, read-only Personal API key for your own data (https://developer.garmin.com/gc-developer-program/personal/personal-api). Jose makes the key and runs `scripts/garmin.py setup` once; the key stays in his Keychain, and the script fetches at 8:10 and 11:10. `remove` undoes it. Not in this API: Training Readiness, Training Status, sending workouts.
- **Boards.** The email-reading run never gets a tool that can edit the artifact boards. Their data reaches the app by moving into the vault.

## Hand-offs
- **Open in Claude**: `https://claude.ai/new?q={urlencoded seed}`. The seed is Jose's own work order and never contains third-party text: it names the item and where it lives. No seed for anything about money, health or credentials.
- **Open in Gmail**: `https://mail.google.com/mail/u/0/#all/<thread id>` (check it opens the right thread).
- **Messages to parents**: the side panel shows the message in a box to edit, with **Copy**. Copy also keeps the edits as that student's own wording, and nobody else's: figures and names go back to placeholders, and a sentence that is only true this time (a date, another figure, "sorry about Tuesday") is left out. The first message to a family starts from the general one. When the student has not paid another month either, **Include <month>** asks for all of it in one message, with the total and a line for each month; Mark sent then covers every month in it. Nothing is sent by Desk.
- **Open in Obsidian**: `obsidian://open?vault=<vault folder name>&file=<path>`.
- **Web pages** open in Chrome, whatever the Mac's own browser is. Without Chrome they open in the Mac's browser.
- **Run again…** (behind the run's time in the bar): opens `links.run_now` in the browser.

## Verification
- Unit tests for every parser against `demo-vault/`, plus malformed input (empty state, no crash).
- Snapshots: `Desk --render-snapshots <dir>` renders every tab in light and dark at 1440×900 with `ImageRenderer`, then exits. Compare with `design/mockup/`. If a view can't render offscreen, use `screencapture -l<windowID>` on the running app (Jose grants Screen Recording once).
- At the end: screenshots of all nine tabs, light and dark, in `design/screenshots/`.

## Build order (one session, no stops between steps)
1. The package, `scripts/build-app.sh`, the app shell: window (hidden title bar), floating sidebar, tab routing, ⌘1–⌘9, theme tokens from DESIGN.md, light and dark.
2. Models and parsers for every file above, with tests. A clock service (real time, or `demo_today`). The mode switch.
3. Today.
4. Studying.
5. Projects.
6. Internship apps.
7. Uni apps.
8. Tutoring.
9. Health.
10. System.
11. Writes (Live: commit, pull --rebase, push; Demo: memory only) and `desk/decisions.jsonl`.
12. EventKit: live calendar and Add (Live); `calendar/events.json` (Demo).
13. Git sync, the banner, the Settings window (vault path, mode).
14. Customise panel and density ("Built to iterate").
15. The Portfolio screen.
16. App icon, final build and install, screenshots, README.

## Portfolio mode
- The demo vault plus a Portfolio screen: what the system does, an architecture diagram, the agents and their models, the evaluation result (missed-reply rate), the cost table, the failure log, a link to the thesis repo.
- Never reads the live vault.
- Distribution: the public repo, plus a GitHub release made by `scripts/release.sh` and installed with one Terminal line (`install.sh`). The app is signed ad hoc, not notarised; the installer downloads with `curl`, which sets no quarantine flag, so it opens without a Gatekeeper prompt.
- Before the first public commit: run a secret scan and confirm no real names, emails or vault content anywhere in the history.

## Open questions (none blocks the build)
1. The real exam topics and past papers: Jose fills the study file in his vault.
2. Garmin's personal API with Jose's real key: the script is tested only against made-up answers in the shape of Garmin's specification.
3. Do code-built Gmail thread links open the right thread on his Mac?
4. Does an ad-hoc-signed app keep its Calendar permission across rebuilds?
5. Does the Comillas Outlook account work in macOS Calendar?

## Do not
- Make network calls beyond `git` and opening links.
- Store or ask for any token or password.
- Render email-derived text as Markdown or HTML.
- Read, scrape, open or automate WhatsApp. Desk writes a message to copy.
- Put attendees, notes, links or locations from email into a calendar event.
- Write to `agent/`, or write to disk in Demo mode.
- Commit real personal data to this repo.
- Add third-party packages.
