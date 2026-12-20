# Life_Desk_App — instructions for Claude

**Desk for Mac** is a native SwiftUI app Jose uses every day, and **About Jose** is his portfolio (an app and a website). Both are built and live here. Work is now small changes, not a first build.

## Read what the task needs
- `DESIGN.md`: how Desk looks. `ABOUT.md`: the portfolio.
- `DECISIONS.md`: why things are the way they are. Search it before changing something; do not reopen a row unless Jose does. Add a row for each new choice.
- `SPEC.md`: the data contract. Where it disagrees with a later decision, the decision wins.
- `demo-vault/`: the invented data the snapshots and tests use.

## How to work
- Change only what was asked. Ask before a design decision that has a reason behind it.
- The repo sits in iCloud, so git and builds can hang. Use a fresh clone outside `~/Documents` for long work.
- Two sessions may work at once: one per branch and per set of files.
- Keep the build warning-free and the tests green (`swift build`, `swift test`). Compare snapshots in light and dark.
- Commit per change with a clear message. `main` feeds the live website (`docs/`): merge there only when Jose says so.

## Never
- Store or ask for tokens or passwords. No network calls beyond `git` and opening links.
- Render email-derived text as Markdown or HTML: use `Text(verbatim:)`.
- Read, scrape or automate WhatsApp beyond opening the app (or a wa.me link) with a message typed in.
- Put attendees, notes, links or locations from email into a calendar event.
- Write to `agent/` in any vault, or to disk in Demo mode.
- Commit real personal data. `demo-vault/` is invented data only.
- Add third-party Swift packages.

## Done means
- Built, tests green, snapshots checked in light and dark, `DESIGN.md` and `DECISIONS.md` up to date.
- `scripts/build-app.sh` installs `Desk.app` to `~/Applications`, and it launches from the Dock.
