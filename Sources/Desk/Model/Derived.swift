import Foundation

/// What the tabs show, worked out by code from the vault and a clock. No AI, no I/O.
/// Each tab adds its own values in an extension next to its views.
struct Derived {
    let data: VaultData
    let now: Date
    /// What was open in the study plan when today began (kept by the Store). `nil`: today starts now.
    let dayStart: Pace?
    /// The hours he gives the quant plan in a week, from the preferences.
    let quantSize: QuantSize
    private let memo = Memo()

    init(data: VaultData, now: Date, dayStart: Pace? = nil, quantSize: QuantSize = .core) {
        self.data = data
        self.now = now
        self.dayStart = dayStart
        self.quantSize = quantSize
    }

    /// The part of the study plan that sets today's pace, and how much of it is open, group by group.
    struct Pace: Equatable {
        var key: String
        var groups: [Int]
        var open: Int { groups.reduce(0, +) }
    }

    private final class Memo { var values: [String: Any] = [:] }

    /// For values that scan or sort a whole file: worked out the first time a view asks, then kept. It is safe because
    /// nothing a `Derived` is built from ever changes; every edit and every minute make a new one.
    func once<Value>(_ key: String = #function, _ make: () -> Value) -> Value {
        if let known = memo.values[key] as? Value { return known }
        let value = make()
        memo.values[key] = value
        return value
    }

    var cal: DeskCalendar { data.cal }
    var today: Date { cal.startOfDay(now) }

    /// Whole days from today to `date`, or -1 once `date` has passed, to the minute. Every countdown uses it,
    /// so a deadline leaves the countdowns the moment it closes, not at midnight.
    func countdown(to date: Date) -> Int { date <= now ? -1 : cal.days(from: today, to: date) }

    /// When a deadline closes: its time, or the end of its day when it has none ("15 Dec 2026" is open all that day).
    func closing(_ stamp: Stamp) -> Date {
        stamp.hasTime ? stamp.date : cal.add(days: 1, to: cal.startOfDay(stamp.date)).addingTimeInterval(-60)
    }

    // MARK: Decisions

    /// The last click per row id. A row is decided unless its last click is `reopen`.
    var lastDecision: [String: Decision.Action] {
        once {
            var last: [String: Decision.Action] = [:]
            for decision in data.decisions.sorted(by: { $0.at.date < $1.at.date }) {
                last[decision.row] = Decision.Action(rawValue: decision.action)
            }
            return last
        }
    }

    func isDecided(_ rowID: String) -> Bool {
        guard let action = lastDecision[rowID] else { return false }
        return action != .reopen
    }

    // MARK: Today's list

    /// Focus: the agent's `today` rows.
    var focus: [SnapshotRow] { data.rows(.today) }

    /// Every unticked task due today.
    var dueToday: [TaskItem] {
        data.tasks.filter { task in !task.done && task.due.map { cal.isSameDay($0, today) } == true }
    }

    /// The Due tab: due today, minus titles already in Focus.
    var dueList: [TaskItem] {
        let inFocus = Set(focus.map { Self.key($0.title) })
        return dueToday.filter { !inFocus.contains(Self.key($0.title)) }
    }

    /// Unticked tasks dated before today.
    var leftovers: [TaskItem] {
        data.tasks.filter { task in !task.done && task.due.map { $0 < today } == true }
            .sorted { ($0.due ?? .distantPast) > ($1.due ?? .distantPast) }
    }

    /// Proposals still waiting for a click.
    var toConfirm: [SnapshotRow] { data.rows(.confirm).filter { !isDecided($0.id) } }

    static func key(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The `TASKS.md` item with the same title, if any (also matches "Tick: <title>" proposals).
    func task(titled title: String) -> TaskItem? {
        let wanted = Self.key(title.hasPrefix("Tick: ") ? String(title.dropFirst("Tick: ".count)) : title)
        return data.tasks.first { Self.key($0.title) == wanted }
    }

    /// A Focus row is done when its task is ticked, or when Jose confirmed the row itself.
    func isDone(_ row: SnapshotRow) -> Bool {
        if let task = task(titled: row.title) { return task.done }
        return lastDecision[row.id] == .confirm
    }

    // MARK: Deadlines

    struct Deadline: Identifiable, Hashable {
        let id: String
        let title: String
        /// "Exam", "Alpine", "Lakeside"…
        let short: String
        let date: Date
        let daysLeft: Int
        let isExam: Bool
    }

    /// The moment something closes, and the time that is shown and counted for it: never later than the day his notes name.
    /// "6 Jan, 23:59 UK" is 00:59 on the 7th in Madrid. It is due on the 6th, and stays open until the moment itself.
    struct Due {
        let closes: Date
        let shown: Date
    }

    func due(_ stamp: Stamp, on day: Date? = nil) -> Due {
        let closes = closing(stamp)
        return Due(closes: closes, shown: day.map { min(closes, closing(Stamp(date: $0, hasTime: false))) } ?? closes)
    }

    /// Whole days until it is due, 0 to the last moment, -1 once it has closed.
    func countdown(to due: Due) -> Int { due.closes <= now ? -1 : max(0, cal.days(from: today, to: due.shown)) }

    /// When a programme closes: its next round in the master table, or its last one once all have passed. The nightly
    /// run's date stands in only when the table has no line for it.
    func deadline(of programme: UniProgramme) -> Due? {
        let rounds = data.rounds(of: programme).map { due($0.closes, on: $0.day) }.sorted { $0.closes < $1.closes }
        return rounds.first { $0.closes > now } ?? rounds.last ?? data.rows.first { $0.id == programme.deadlineRow }?.when.map { due($0) }
    }

    /// Upcoming deadlines, nearest first. The programmes and their dates come straight from his notes, so one he swaps
    /// is right at once; a submitted one has none left. The nightly run only adds the rest (the exam).
    var deadlines: [Deadline] {
        once {
            let linked = Set(data.unis.map(\.deadlineRow))
            let rest = data.rows(.deadline).filter { row in
                data.unis.isEmpty || (row.source != VaultData.deadlinesDoc && !linked.contains(row.id))
            }
            let programmes = data.unis.filter { !$0.isSubmitted }.map { uni in
                (id: uni.deadlineRow.isEmpty ? uni.path : uni.deadlineRow, title: uni.title, closes: deadline(of: uni), isExam: false)
            }
            return (rest.map { ($0.id, $0.title, $0.when.map { due($0) }, $0.source?.hasPrefix("study/") == true) } + programmes).compactMap { id, title, closes, isExam in
                guard let closes else { return nil }
                let first = title.split(separator: " ").first.map(String.init) ?? title
                return Deadline(id: id, title: title, short: isExam ? "Exam" : first, date: closes.shown,
                                daysLeft: countdown(to: closes), isExam: isExam)
            }
            .filter { $0.daysLeft >= 0 }
            .sorted { $0.date < $1.date }
        }
    }

    /// The deadline a Focus row is about: its short name stands in the title as a word ("ETH", never the "eth" in "something").
    func deadline(for row: SnapshotRow) -> Deadline? {
        func words(_ text: String) -> Set<String> { Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)) }
        let title = words(row.title)
        return deadlines.first { deadline in
            let name = words(deadline.short)
            return !deadline.isExam && !name.isEmpty && name.isSubset(of: title)
        }
    }

    // MARK: Email, drafts, waiting

    enum EmailTag: String, CaseIterable {
        case needsReply = "needs_reply", deadline, fyi
        var label: String {
            switch self {
            case .needsReply: "Needs reply"
            case .deadline: "Deadline"
            case .fyi: "FYI"
            }
        }
    }

    var emails: [SnapshotRow] { data.rows(.email) }
    func emails(_ tag: EmailTag) -> [SnapshotRow] { emails.filter { $0.tag == tag.rawValue } }
    var draftRows: [SnapshotRow] { data.rows(.draft) }
    var waiting: [SnapshotRow] { data.rows(.waiting) }
    func draft(for row: SnapshotRow) -> Draft? { data.drafts.first { $0.path == row.source } }

    // MARK: Exam mode

    /// Between `mode_starts` and `mode_ends`: Studying opens first and Today hides drafts and waiting.
    var examMode: Bool {
        guard let exam = data.settings.exam,
              let start = Parse.day(exam.modeStarts, cal), let end = exam.modeEnds.flatMap({ Parse.stamp($0, cal) }) else { return false }
        // A date without a time means the whole of that day.
        return end.hasTime ? now >= start && now <= end.date : now >= start && now < cal.add(days: 1, to: end.date)
    }

    // MARK: Run status (the same rule as the web Desk)

    enum RunLevel: String {
        case green, amber, red
        var word: String { rawValue.capitalized }
    }

    struct RunStatus {
        let level: RunLevel
        let lastRun: Date?
        /// "06:34", or "Tue 06:34" when the run was not today.
        let lastRunText: String?
    }

    /// The last successful run: the snapshot's `run` row, else the newest ok line in `runs.jsonl`.
    private var lastSuccess: (date: Date, manual: Bool)? {
        if let row = data.rows(.run).first, let when = row.when?.date {
            return (when, row.mode == "manual")
        }
        guard let run = data.runs.last(where: \.isOK), let finished = run.finishedAt?.date else { return nil }
        return (finished, run.mode == "manual")
    }

    /// The most recent scheduled run whose 60 minutes of grace have passed.
    var latestScheduledRun: Date? {
        let parts = data.settings.scheduledRunLocal.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        let components = cal.calendar.dateComponents([.year, .month, .day], from: now)
        guard let year = components.year, let month = components.month, let day = components.day,
              let todayRun = cal.date(year: year, month: month, day: day, hour: parts[0], minute: parts[1]) else { return nil }
        let grace: TimeInterval = 60 * 60
        return todayRun.addingTimeInterval(grace) <= now ? todayRun : cal.add(days: -1, to: todayRun)
    }

    /// Red: the last successful run is older than the latest scheduled run or than 30 hours.
    /// Amber: a manual snapshot. Green otherwise.
    var runStatus: RunStatus {
        guard let last = lastSuccess else { return RunStatus(level: .red, lastRun: nil, lastRunText: nil) }
        let text = cal.isSameDay(last.date, now) ? cal.time(last.date) : cal.format(last.date, "EEE HH:mm")
        let staleHours: TimeInterval = 30 * 60 * 60
        let missedSchedule = latestScheduledRun.map { last.date < $0 } ?? false
        let level: RunLevel = missedSchedule || now.timeIntervalSince(last.date) > staleHours ? .red : last.manual ? .amber : .green
        return RunStatus(level: level, lastRun: last.date, lastRunText: text)
    }

    // MARK: Calendar

    /// Everything that touches `day`, all-day events first: a three-day trip is there on all three days.
    func events(on day: Date) -> [CalEvent] {
        let start = cal.startOfDay(day), end = cal.add(days: 1, to: start)
        return data.events.filter { $0.start < end && ($0.end > start || $0.start >= start) }
            .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
    }

    /// The timeline's time column on `day`: the start, or midnight for an event that began the day before.
    func startText(_ event: CalEvent, on day: Date) -> String {
        let start = cal.startOfDay(day)
        if event.allDay || (event.start <= start && event.end >= cal.add(days: 1, to: start)) { return "All day" }
        return cal.time(max(event.start, start))
    }

    /// Where the "now" line goes among `events(on: today)`: before the first timed event that is not over.
    func nowIndex(in events: [CalEvent]) -> Int {
        events.firstIndex { !$0.allDay && $0.end > now } ?? events.count
    }

    func isTutoring(_ event: CalEvent) -> Bool { event.calendar == data.settings.tutoringCalendar }

    /// Tutoring events are titled with initials only; show them as "Tutoring · AB".
    func displayTitle(_ event: CalEvent) -> String {
        isTutoring(event) ? "Tutoring · \(event.title)" : event.title
    }

    // MARK: Greeting and summary

    var greeting: String {
        let part = switch cal.hour(now) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
        return "\(part), \(data.settings.name)"
    }

    /// A sentence in pieces; `strong` pieces are drawn in ink, the rest muted.
    struct Phrase: Hashable {
        let text: String
        var strong = false
    }

    static func plural(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(count) \(count == 1 ? singular : plural ?? singular + "s")"
    }

    /// "Wednesday 11 November. 4 due today, 3 leftovers and 2 to confirm. 16 days to the exam, 19 to Alpine. Last run 06:34, all green."
    /// What waits today. The deadlines, the date and the last run have their own places on the page; the run is
    /// mentioned here only when it needs a look.
    var todaySummary: [Phrase] {
        var phrases = [
            Phrase(text: "\(dueToday.count) due today", strong: true), Phrase(text: ", "),
            Phrase(text: Self.plural(leftovers.count, "leftover"), strong: true), Phrase(text: " and "),
            Phrase(text: "\(toConfirm.count) to confirm", strong: true), Phrase(text: "."),
        ]
        if let target = studyTarget, !target.checks.isEmpty {
            phrases += [Phrase(text: " \(Self.plural(target.checks.count, "study item")) today", strong: true), Phrase(text: ".")]
        }
        if runStatus.level != .green { phrases.append(Phrase(text: " " + runSentence)) }
        return phrases
    }

    var runSentence: String {
        let status = runStatus
        guard let text = status.lastRunText else { return "No run yet: red." }
        switch status.level {
        case .green: return "Last run \(text), all green."
        case .amber: return "Last run \(text), a manual snapshot: amber."
        case .red: return "Last run \(text) is stale: red."
        }
    }
}

extension Derived {
    /// The one-sentence summary under each tab's title.
    func summary(for tab: Tab) -> [Phrase] {
        switch tab {
        case .today: todaySummary
        case .studying: studyingSummary
        case .projects: projectsSummary
        case .internships: internshipsSummary
        case .uni: uniSummary
        case .tutoring: tutoringSummary
        case .history: historySummary
        case .finance: financeSummary
        case .health: healthSummary
        case .system: systemSummary
        case .year: yearSummary
        case .own1, .own2, .own3: [Phrase(text: cal.format(today, "EEEE d MMMM"), strong: true), Phrase(text: ", week \(cal.weekNumber(today)).")]
        case .portfolio: [Phrase(text: "The showcase.", strong: true),
                          Phrase(text: " Invented demo data only: this screen never reads the live vault.")]
        }
    }

    /// A tab with nothing to show gets one muted line and a hint instead of its sections.
    func emptyState(for tab: Tab) -> (line: String, hint: String?)? {
        switch tab {
        case .studying where data.study == nil && quant == nil && quantProblems.isEmpty:
            if let exam = data.settings.exam { return ("The study file could not be read.", data.hint(exam.file)) }
            return ("No exam set — add one in desk/settings.json.", data.hint(VaultData.settingsFile))
        case .history where data.tutoring.lessons.isEmpty:
            return ("No lessons yet.", "Desk reads them from the Classes note in Notes when it syncs in Live mode.")
        default: return nil
        }
    }
}
