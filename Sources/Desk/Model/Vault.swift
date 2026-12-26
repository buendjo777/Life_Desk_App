import Foundation

/// Reads vault files. An in-memory overlay shadows the disk, which is how Demo mode
/// "writes" without ever touching it.
struct VaultReader {
    let root: URL
    var overlay: [String: String] = [:]

    func text(_ path: String) -> String? {
        overlay[path] ?? (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8))
    }

    /// Relative paths of the files in `folder` with the given extension, sorted.
    func list(_ folder: String, ext: String) -> [String] {
        let onDisk = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)) ?? []
        let paths = onDisk.filter { $0.hasSuffix("." + ext) }.map { "\(folder)/\($0)" }
        let overlaid = overlay.keys.filter { $0.hasPrefix(folder + "/") && $0.hasSuffix("." + ext) }
        return Set(paths).union(overlaid).sorted()
    }

    /// Changes when a file changes, comes or goes: a look at every file's time and size, without reading any.
    var fingerprint: Int {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        var hasher = Hasher()
        while let file = files?.nextObject() as? URL {
            let facts = try? file.resourceValues(forKeys: keys)
            hasher.combine(file.path)
            hasher.combine(facts?.contentModificationDate)
            hasher.combine(facts?.fileSize)
        }
        return hasher.finalize()
    }
}

/// Where the bundled demo vault lives: inside `Desk.app`, or the repo when run with `swift run`.
enum DemoVault {
    static let url: URL = {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("demo-vault"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        // Sources/Desk/Model/Vault.swift → the repo root.
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("demo-vault")
    }()
}

/// Everything Desk reads from a vault, already parsed.
struct VaultData {
    var settings = DeskSettings()
    var cal = DeskCalendar(timeZone: TimeZone.current.identifier)
    var rows: [SnapshotRow] = []
    var runs: [Run] = []
    var drafts: [Draft] = []
    var activities: [Activity] = []
    /// Nights and days of the body, oldest first, from the Garmin script.
    var body: [BodyDay] = []
    /// When it was fetched; `nil` when the activities come from the vault's export.
    var bodyUpdated: Stamp?
    var tasks: [TaskItem] = []
    var study: StudyFile?
    /// His plan for quant and AI lab applications, its ticks and the last score of each test. `nil`: this vault has none.
    var quant: QuantPlan?
    var quantTicks = QuantTicks()
    var quantScores: [String: QuantScore] = [:]
    /// The notes of its folder.
    var quantNotes: [QuantNote] = []
    var projects: [Project] = []
    var unis: [UniProgramme] = []
    /// The rounds in `Masters/Deadlines 2027.md`, in its order.
    var masterDeadlines: [MasterDeadline] = []
    /// The day the weekly runs last went over the openings (Mondays), and over the contacts and the deadlines (Sundays).
    var openingsChecked: Date?
    var contactsChecked: Date?
    var deadlinesChecked: Date?
    /// `nil` when the file is absent: the tab then shows an Open board button.
    var targets: [Target]?
    var people: [Person]?
    var decisions: [Decision] = []
    /// Demo: `calendar/events.json`. Live: filled from EventKit by the store.
    var events: [CalEvent] = []
    var tutoring = Tutoring()
    var finance = Finance()
    /// Finance's trips: all-day events of two days or more in his iCloud calendars.
    var trips: [CalEvent] = []
    /// Trusted Markdown from Jose's own docs (the two master's docs and each project's `doc:`), by path,
    /// with wikilinks already shown as plain text.
    var docs: [String: String] = [:]
    /// One-line hints for files that are missing or malformed, by path.
    var issues: [String: String] = [:]

    static let comparisonDoc = "Masters/Programme comparison.md"
    static let deadlinesDoc = "Masters/Deadlines 2027.md"
    /// The calendar on which that doc and the project on claude.ai last agreed, and the day they did.
    static let deadlinesCheckFile = "Masters/deadlines-checked.json"
    static let snapshotFile = "agent/snapshot.json"
    static let runsFile = "agent/runs.jsonl"
    static let stravaFile = "agent/exports/strava.json"
    /// Demo stand-in for what `scripts/garmin.py` fetches; Live reads that from this Mac, outside the vault (`GarminExport.file`).
    static let garminFile = "health/garmin.json"
    static let tasksFile = "TASKS.md"
    static let settingsFile = "desk/settings.json"
    /// The quant plan and its notes. Desk ticks boxes in the progress note and only reads the others.
    static let quantFolder = "Career/Quant"
    static let quantPlanFile = "\(quantFolder)/quant-plan.json"
    static let quantProgressFile = "\(quantFolder)/Quant progress.md"
    static let quantLogFile = "\(quantFolder)/Quant test log.md"
    static let decisionsFile = "desk/decisions.jsonl"
    static let eventsFile = "calendar/events.json"
    /// Demo stand-in for the iCloud trips; Live reads them from the Mac calendar.
    static let tripsFile = "calendar/trips.json"
    /// Jose's internship board: "openings" (postings) and "targets" (companies and labs). Desk sets statuses in it;
    /// the Monday scan adds postings.
    static let boardFile = "internships/board.json"
    /// The master's contacts board in the vault; Desk sets statuses in it.
    static let contactsBoardFile = "contacts/board.json"
    static let studentsFile = "tutoring/students.md"
    static let paymentsFile = "tutoring/payments.csv"
    static let tutoringContactsFile = "tutoring/contacts.json"
    static let lessonsFile = "tutoring/lessons.csv"
    static let lessonDatesFile = "tutoring/lesson-dates.csv"
    static let paymentsArchiveFile = "tutoring/payments-archive.csv"
    static let transactionsFile = "finance/transactions.jsonl"
    static let bankAccountsFile = "finance/accounts.json"
    static let categoriesFile = "finance/categories.json"
    static let budgetsFile = "finance/budgets.json"
    static let templateFile = "tutoring/template.md"
    static let reminderTemplateFile = "tutoring/template-reminder.md"
    static let messagesFolder = "tutoring/messages"
    /// A student's own wording: the monthly message, the reminder, and each of them for several months at once.
    static func messageFile(_ initials: String, reminder: Bool, months: Int = 1) -> String {
        "\(messagesFolder)/\(initials)\(reminder ? "-reminder" : "")\(months > 1 ? "-\(months)-months" : "").md"
    }
    /// The demo vault's optional numbers for the Portfolio tab.
    static let portfolioFile = "desk/portfolio.json"

    /// One student's lesson notes.
    static func notesFile(_ initials: String) -> String { "tutoring/notes/\(initials).md" }

    /// A programme's rounds: the lines of the master table that start with its school. `rows_of` in the vault's
    /// `scripts/desk.py` follows the same rule, so Desk and the nightly run can't disagree. "Not used: …" starts
    /// with something else.
    func rounds(of programme: UniProgramme) -> [MasterDeadline] {
        let school = Parse.nameKey(programme.school)
        guard !school.isEmpty else { return [] }
        return masterDeadlines.filter { round in
            guard round.name.hasPrefix(school) else { return false }
            return round.name.dropFirst(school.count).first.map { !$0.isLetter && !$0.isNumber } ?? true
        }
    }

    func rows(_ section: RowSection) -> [SnapshotRow] {
        rows.filter { $0.section == section }.sorted { ($0.rank ?? .max) < ($1.rank ?? .max) }
    }

    /// The hint for an empty state, e.g. "agent/snapshot.json is missing."
    func hint(_ path: String) -> String? { issues[path] }
}

extension VaultData {
    /// Loads and parses every file. Never throws: problems become `issues`.
    static func load(_ reader: VaultReader) -> VaultData {
        var data = VaultData()

        func read(_ path: String) -> String? {
            let text = reader.text(path)
            if text == nil { data.issues[path] = "\(path) is missing." }
            return text
        }
        func malformed(_ path: String) { data.issues[path] = "\(path) could not be read." }

        if let text = read(settingsFile) {
            if let settings = Parse.json(DeskSettings.self, text, data.cal) { data.settings = settings } else { malformed(settingsFile) }
        }
        // Live follows the Mac's zone, which moves on its own when Jose travels; times written without a zone stay
        // in the vault's home zone. The demo keeps its own zone so its pinned clock reads the same anywhere.
        let shown = data.settings.demoToday == nil ? TimeZone.current.identifier : data.settings.timezone
        let cal = DeskCalendar(timeZone: shown, home: data.settings.timezone)
        data.cal = cal

        if let text = read(snapshotFile) {
            if let rows = Parse.array(SnapshotRow.self, text, cal) { data.rows = rows } else { malformed(snapshotFile) }
        }
        if let text = read(runsFile) {
            data.runs = Parse.lines(Run.self, text, cal).sorted { $0.startedAt.date < $1.startedAt.date }
        }
        if let text = read(stravaFile) {
            if let activities = Parse.array(Activity.self, text, cal) { data.activities = activities } else { malformed(stravaFile) }
        }
        if let text = reader.text(garminFile) { data.assignGarmin(text) }
        data.drafts = reader.list("agent/drafts", ext: "md").compactMap { path in
            reader.text(path).flatMap { Parse.draft(path: path, $0, cal) }
        }

        if let text = read(tasksFile) { data.tasks = Parse.tasks(text, cal) }
        if let exam = data.settings.exam, let text = read(exam.file) {
            data.study = Parse.study(text, cal)
            if data.study == nil { malformed(exam.file) }
        }
        data.loadQuant(reader)
        data.projects = reader.list("projects", ext: "md").compactMap { path in
            reader.text(path).flatMap { Parse.project(path: path, $0, cal) }
        }
        data.unis = reader.list("uni", ext: "md").compactMap { path in
            reader.text(path).flatMap { Parse.uni(path: path, $0) }
        }
        let docPaths = Set([deadlinesDoc, comparisonDoc] + data.projects.compactMap(\.doc).filter(Parse.isTrustedDoc))
        for path in docPaths {
            if let text = reader.text(path) { data.docs[path] = ParseCache.plainDoc(path, text) }
        }
        for path in [deadlinesDoc, comparisonDoc] where data.docs[path] == nil {
            data.issues[path] = "\(path) is missing."
        }
        if let text = data.docs[deadlinesDoc] { data.masterDeadlines = ParseCache.masterDeadlines(text, cal) }
        data.deadlinesChecked = reader.text(deadlinesCheckFile).flatMap { Parse.lastChecked($0, cal) }

        // Optional boards: absent until they move into the vault.
        for path in [boardFile, contactsBoardFile] {
            if let text = reader.text(path), !data.assignBoard(path, text) { malformed(path) }
        }
        if let text = reader.text(decisionsFile) { data.decisions = Parse.lines(Decision.self, text, cal) }
        if let text = reader.text(eventsFile) { data.events = Parse.array(CalEvent.self, text, cal) ?? [] }
        if let text = reader.text(tripsFile) { data.trips = Parse.array(CalEvent.self, text, cal) ?? [] }

        if let text = reader.text(transactionsFile) { data.finance.transactions = Parse.lines(Transaction.self, text, cal) }
        if let text = reader.text(bankAccountsFile) { data.finance.bank = Parse.json(BankAccounts.self, text, cal) ?? BankAccounts() }
        data.assignFinance(categories: reader.text(categoriesFile), budgets: reader.text(budgetsFile))

        if let text = read(studentsFile) { data.tutoring.students = Parse.students(text) }
        if let text = reader.text(paymentsFile) { data.tutoring.payments = Parse.payments(text, cal) }
        if let text = reader.text(lessonsFile) { data.tutoring.lessons = Parse.lessons(text) }
        if let text = reader.text(lessonDatesFile) { data.tutoring.lessonDates = Parse.lessonDates(text, cal) }
        if let text = reader.text(paymentsArchiveFile) { data.tutoring.archive = Parse.payments(text, cal) }
        if let text = reader.text(tutoringContactsFile) {
            data.tutoring.contacts = Parse.json([String: TutoringContact].self, text, cal) ?? [:]
        }
        for student in data.tutoring.students {
            if let text = reader.text(notesFile(student.initials)) {
                data.tutoring.notes[student.initials] = Parse.notes(text, cal)
            }
        }
        data.tutoring.template = reader.text(templateFile)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        data.tutoring.reminderTemplate = reader.text(reminderTemplateFile)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        for path in reader.list(messagesFolder, ext: "md") {
            let text = reader.text(path)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty { data.tutoring.ownTemplates[path] = text }
        }
        return data
    }

    /// The quant plan with its ticks and scores. A vault with none of the three files has no such plan, and nothing is said about it.
    private mutating func loadQuant(_ reader: VaultReader) {
        quantNotes = reader.list(Self.quantFolder, ext: "md").map { QuantNote(path: $0, text: reader.text($0)) }
        let paths = [Self.quantPlanFile, Self.quantProgressFile, Self.quantLogFile]
        let texts = paths.map(reader.text)
        guard texts.contains(where: { $0 != nil }) else { return }
        for (path, text) in zip(paths, texts) where text == nil {
            let exists = FileManager.default.fileExists(atPath: reader.root.appendingPathComponent(path).path)
            issues[path] = exists ? "\(path) could not be read." : "\(path) is missing."
        }
        if let text = texts[0] {
            switch ParseCache.quantPlan(text, cal) {
            case .success(let plan):
                quant = plan
                if plan.skipped > 0 { issues[Self.quantPlanFile] = "\(plan.skipped) in \(Self.quantPlanFile) left out: no id, name or start date, or an id used twice." }
            case .failure(let problem): issues[Self.quantPlanFile] = "\(Self.quantPlanFile) could not be read. \(problem.why)"
            }
        }
        quantTicks = texts[1].map(Parse.quantTicks) ?? QuantTicks()
        quantScores = texts[2].map { Parse.quantScores($0, tests: quant?.tests ?? [], cal) } ?? [:]
    }

    /// Parses one of the two boards and keeps the result. False when `path` is not a board or its text is not one.
    private mutating func assignBoard(_ path: String, _ text: String) -> Bool {
        switch path {
        case Self.boardFile:
            guard let board = Parse.board(text, cal) else { return false }
            targets = board
            openingsChecked = Parse.lastChecked(text, cal)
        case Self.contactsBoardFile:
            guard let board = Parse.contactsBoard(text, cal) else { return false }
            people = board
            contactsChecked = Parse.lastChecked(text, cal)
        default:
            return false
        }
        return true
    }

    /// What the Garmin script fetched. Its activities stand in for the export's when it has any.
    mutating func assignGarmin(_ text: String) {
        guard let export = Parse.json(GarminExport.self, text, cal) else { return }
        body = export.days.sorted { $0.date.date < $1.date.date }
        bodyUpdated = export.updated
        if !export.activities.isEmpty { activities = export.activities }
    }

    /// Jose's categories and budgets; a payment's category depends on the first.
    mutating func assignFinance(categories: String?, budgets: String?) {
        finance.categories = categories.flatMap { Parse.json([String: SpendCategory].self, $0, cal) } ?? [:]
        finance.budgets = budgets.flatMap { Parse.json([String: Double].self, $0, cal) }?.filter { $0.value.isFinite && $0.value > 0 } ?? [:]
        finance.categorise()
    }

    /// Re-reads one file Desk writes and updates only what it feeds: a tick costs one small file, not the vault.
    /// False when `path` is not one of those files; the caller then reloads everything.
    mutating func refresh(_ path: String, from reader: VaultReader) -> Bool {
        let text = reader.text(path)
        if let text, assignBoard(path, text) { return true }
        if path == Self.tasksFile {
            tasks = text.map { Parse.tasks($0, cal) } ?? []
        } else if path == Self.quantProgressFile, let text {
            quantTicks = Parse.quantTicks(text)
        } else if path == Self.decisionsFile {
            decisions = text.map { Parse.lines(Decision.self, $0, cal) } ?? []
        } else if path == Self.categoriesFile || path == Self.budgetsFile {
            assignFinance(categories: reader.text(Self.categoriesFile), budgets: reader.text(Self.budgetsFile))
        } else if path == Self.paymentsFile {
            tutoring.payments = text.map { Parse.payments($0, cal) } ?? []
        } else if path == settings.exam?.file, let text, let parsed = Parse.study(text, cal) {
            study = parsed
        } else if let index = unis.firstIndex(where: { $0.path == path }), let text, let uni = Parse.uni(path: path, text) {
            unis[index] = uni
        } else {
            return false
        }
        return true
    }
}

/// The long docs (the programme comparison, the deadline table) are most of a reload's work and rarely change,
/// so the last parse of each is kept and reused while its text is the same.
enum ParseCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var docs: [String: (raw: String, plain: String)] = [:]
    nonisolated(unsafe) private static var deadlines: (raw: String, zone: String, result: [MasterDeadline])?

    nonisolated(unsafe) private static var quant: (raw: String, zone: String, result: Result<QuantPlan, Parse.Unreadable>)?

    static func quantPlan(_ text: String, _ cal: DeskCalendar) -> Result<QuantPlan, Parse.Unreadable> {
        let zone = cal.calendar.timeZone.identifier
        if let hit = lock.withLock({ quant }), hit.raw == text, hit.zone == zone { return hit.result }
        let result = Parse.quantPlan(text, cal)
        lock.withLock { quant = (text, zone, result) }
        return result
    }

    static func plainDoc(_ path: String, _ raw: String) -> String {
        lock.lock()
        if let hit = docs[path], hit.raw == raw {
            lock.unlock()
            return hit.plain
        }
        lock.unlock()
        let plain = Parse.plainWikilinks(raw)
        lock.lock()
        docs[path] = (raw, plain)
        lock.unlock()
        return plain
    }

    static func masterDeadlines(_ text: String, _ cal: DeskCalendar) -> [MasterDeadline] {
        let zone = cal.calendar.timeZone.identifier
        lock.lock()
        if let hit = deadlines, hit.raw == text, hit.zone == zone {
            lock.unlock()
            return hit.result
        }
        lock.unlock()
        let result = Parse.masterDeadlines(text, cal)
        lock.lock()
        deadlines = (text, zone, result)
        lock.unlock()
        return result
    }
}
