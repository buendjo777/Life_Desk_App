import AppKit
import SwiftUI

enum Mode: String, Codable, CaseIterable, Identifiable {
    case demo, live
    var id: String { rawValue }
    var label: String { rawValue.uppercased() }
}

/// Something that can be highlighted, ticked with Space and opened in the inspector with Return.
enum DeskItem: Hashable {
    /// A snapshot row, by id.
    case row(String)
    /// A `TASKS.md` item, by line.
    case task(Int)
    /// A checkbox in the study file or a `uni/` file.
    case check(path: String, line: Int)
    case project(String)
    case uni(String)
    case target(String)
    case person(String)
    case student(String)
    /// The message about an invoice, by the invoice's id. `merged`: it asks for the student's other unpaid months too.
    case message(String, reminder: Bool, merged: Bool = false)
    /// A week of the quant plan, by its place in it, and one of its items. They open on the page, not in the inspector.
    case quantWeek(Int), quantItem(String)
}

/// The app's single source of truth: the mode, the parsed vault, the clock and the selection.
@Observable
@MainActor
final class Store {
    let prefs: Preferences
    /// True while drawing offscreen snapshots: views swap AppKit-backed controls for stand-ins.
    let isSnapshot: Bool
    @ObservationIgnored private let demoVault: URL
    /// Another day for the demo than the one its vault is pinned to. For tests and snapshots.
    @ObservationIgnored private let demoDay: String?
    /// Live only: EventKit. `nil` in tests, snapshots and Demo.
    @ObservationIgnored private let calendar: CalendarSource?
    /// Live only: the file `scripts/garmin.py` keeps on this Mac. `nil` in tests and snapshots.
    @ObservationIgnored private let garmin: URL?
    /// Live only: the vault's git queue.
    @ObservationIgnored private var git: VaultGit?
    /// The tail of the queued git work; `settle()` waits for it.
    @ObservationIgnored private var pending: Task<Void, Never>?
    /// Git jobs queued or running.
    @ObservationIgnored private var busy = 0
    /// Held while Live. Without it macOS stops the clock of an app nobody looks at: under a locked screen a minute took more
    /// than ten. The Mac itself still sleeps, and a hidden Desk needs next to nothing (`keepUp`).
    @ObservationIgnored private var awake: NSObjectProtocol?
    /// Bumped whenever the mode or the vault changes; queued work from an older epoch is dropped.
    @ObservationIgnored private var epoch = 0
    /// Live calendar events, refreshed on sync.
    @ObservationIgnored private var liveEvents: [CalEvent] = []
    @ObservationIgnored private var liveTrips: [CalEvent] = []
    /// Live: changes waiting behind a git job, oldest first, and the text each file shows meanwhile (path → text).
    @ObservationIgnored private var waiting: [Waiting] = []
    @ObservationIgnored private var pendingText: [String: String] = [:]
    /// Live: committed files changed since the last sync. They are synced together once ticking pauses.
    @ObservationIgnored private var dirty: Set<String> = []
    @ObservationIgnored private var syncTimer: Task<Void, Never>?
    @ObservationIgnored private var quitObserver: NSObjectProtocol?
    @ObservationIgnored private var zoneObserver: NSObjectProtocol?
    /// How long Desk waits after the last change before it commits and pushes.
    static let syncPause: Duration = .seconds(2)
    /// How long a sync waits for the network, twice, before the banner says it failed.
    static let offlinePauses: [Duration] = [.seconds(5), .seconds(15)]
    /// How long quitting waits for the git job in hand, so that a tick made behind it still reaches the disk.
    static let quitPause: Duration = .seconds(8)
    /// On quit, how long sending the notes may take: a second or two with a network, and never without one.
    static let sendPause: Duration = .seconds(4)
    /// Why the live calendar is empty, if it is.
    private(set) var calendarHint: String?

    var tab: Tab = .today
    private(set) var mode: Mode = .demo
    /// The vault and everything derived from it at `now`.
    private(set) var d = Derived(data: VaultData(), now: Date())
    /// The highlighted item. The inspector shows it while `inspectorOpen`.
    var selection: DeskItem?
    var inspectorOpen = false
    /// The page of the quant plan's pop-up, while it is open.
    var guide: GuidePage? { didSet { if guide != nil { (showSearch, showCustomise, showCockpit, inspectorOpen) = (false, false, false, false) } } }
    /// Demo's own ticks and opened links in the goals of the quant plan.
    private var demoQuantMarks = QuantMarks()
    private var demoQuantFolds: [String: Bool] = [:]
    /// Hands a link to the Mac. Tests put their own here, so that no browser opens.
    @ObservationIgnored var hand: (URL) -> Void = { Links.open($0) }
    /// The row that was clicked, when two stand for the same thing.
    @ObservationIgnored let openRow = OpenRow()
    var banner: String? { didSet { bannerKind = .edit } }
    /// What the banner is about. A sync's problem goes with the next good sync and the note's with the next good read;
    /// anything else ("nothing was written") stays until it is dismissed, and has nothing to retry.
    enum BannerKind { case sync, notes, edit }
    private(set) var bannerKind = BannerKind.edit
    /// The day shown in the timeline; `nil` means today.
    var selectedDay: Date?
    private(set) var lastSync: Date?
    /// What the last sync left on this Mac, and why it failed, if it did: named under "In step" on System.
    private(set) var leftBehind: [SyncReport.Left] = []
    private(set) var syncProblem: String?
    /// A sync is running, and whether the last one was asked for by hand (only that one gets a tick).
    private(set) var syncing = false
    private(set) var syncedByHand = false

    /// Internship apps: the status card Jose picked; the list below shows only that status.
    var targetFilter: String?

    var query = ""
    var searchScope = Derived.SearchScope.all
    var showSearch = false { didSet { if showSearch { showCockpit = false } } }
    /// Counts ⌘F: each one puts the cursor in the search field, also when the panel is already open.
    private(set) var searchAsked = 0
    /// The part of the gauge, or its row, that the pointer is on: both light up.
    var pointed: String?
    /// The needle has made its opening sweep.
    @ObservationIgnored var ignited = false
    /// ⌘D: the window as three dials. It covers everything, so whatever is opened on the page leaves it.
    var showCockpit = false { didSet { if showCockpit { (showSearch, showCustomise, inspectorOpen, guide) = (false, false, false, nil) } } }
    /// Its dials, left to right.
    var dials: [Tab] { prefs.cockpit ?? d.usualDials }
    func setDial(_ index: Int, _ tab: Tab) {
        var chosen = dials
        chosen[index] = tab
        prefs.cockpit = chosen
    }
    /// The year's dial: the year on it, and the day under the pointer. `nil` is this year and today.
    var yearShown: Int?
    var yearDay: Date?
    var showCustomise = false { didSet { if showCustomise { (inspectorOpen, showCockpit, guide) = (false, false, nil) } } }
    /// First launch on a Mac with no vault: the Welcome screen.
    var showWelcome = false
    /// Which of Welcome's three steps is on screen.
    var welcomeStep = 0

    /// Demo "writes" live here and never reach the disk.
    @ObservationIgnored private var overlay: [String: String] = [:]
    /// Events added from proposals in Demo mode (memory only).
    @ObservationIgnored private var addedEvents: [CalEvent] = []
    /// Messages to parents as Jose left them, so closing the panel loses nothing. In memory only.
    @ObservationIgnored var messageText: [DeskItem: String] = [:]
    /// The last proposal decided in this session, for Undo, and what the click did besides recording it.
    private(set) var lastDecided: String?
    @ObservationIgnored private var undo = Undo()
    private struct Undo {
        /// The calendar event Add made (Live).
        var event: String?
        /// The task Confirm ticked.
        var task: String?
    }
    @ObservationIgnored private var demoDayStart: DayStart?
    private var demoDayMoves: DayMoves?
    /// The vault the selection, the filters and Undo belong to.
    @ObservationIgnored private var shownVault: String?

    init(prefs: Preferences? = nil, isSnapshot: Bool = false, demoVault: URL = DemoVault.url, demoDay: String? = nil, calendar: CalendarSource? = nil, garmin: URL? = nil) {
        self.prefs = prefs ?? Preferences(defaults: nil)
        self.isSnapshot = isSnapshot
        self.demoVault = demoVault
        self.demoDay = demoDay
        self.calendar = calendar
        self.garmin = garmin
        showWelcome = !isSnapshot && !self.prefs.onboarded && !self.prefs.vaultExists
        resolveMode()
        quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.commitBeforeQuit() }
        }
        // The Mac changed zone (Jose landed somewhere): re-read so days, countdowns and times follow at once.
        zoneObserver = NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            NSTimeZone.resetSystemTimeZone()
            MainActor.assumeIsolated { self?.reload() }
        }
        // In exam mode Studying is the first screen, unless that tab is switched off.
        tab = d.examMode && self.prefs.shows(.studying) ? .studying : .today
        selection = d.focus.first.map { .row($0.id) }
    }

    /// The Portfolio screen's data: always the bundled demo vault at its pinned clock, never the live vault.
    @ObservationIgnored private(set) lazy var showcase: Derived = {
        let data = VaultData.load(VaultReader(root: demoVault))
        return Derived(data: data, now: Parse.day(data.settings.demoToday, data.cal) ?? Date())
    }()
    @ObservationIgnored private(set) lazy var portfolio: PortfolioInfo? = {
        VaultReader(root: demoVault).text(VaultData.portfolioFile).flatMap { Parse.json(PortfolioInfo.self, $0, showcase.cal) }
    }()

    var data: VaultData { d.data }
    var now: Date { d.now }
    var cal: DeskCalendar { d.cal }
    var vaultURL: URL { mode == .live ? prefs.vaultURL : demoVault }
    var vaultName: String { vaultURL.lastPathComponent }
    var inspector: DeskItem? { inspectorOpen ? selection : nil }

    // MARK: Loading

    /// Demo is the default until a live vault path is set and exists. Snapshots are always Demo.
    func resolveMode() {
        let next: Mode = !isSnapshot && prefs.wantsLive && prefs.vaultExists ? .live : .demo
        overlay = [:]
        addedEvents = []
        liveEvents = []
        liveTrips = []
        banner = nil
        lastSync = nil
        lastTry = .distantPast
        changed = nil
        leftBehind = []
        syncProblem = nil
        busy = 0
        syncing = false
        pending = nil
        pendingText = [:]
        waiting = []
        dirty = []
        syncTimer?.cancel()
        syncTimer = nil
        epoch += 1
        mode = next
        if next == .demo { awake.map(ProcessInfo.processInfo.endActivity) }
        awake = next == .demo ? nil : awake ?? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                                                    reason: "Keeping the notes in step")
        git = next == .live ? VaultGit(root: prefs.vaultURL) : nil
        let vault = "\(next.rawValue)|\(vaultURL.path)"
        if vault != shownVault { forgetOldVault() }
        shownVault = vault
        reload()
        // Finance and Health come and go with their data: never stay on a tab the sidebar no longer has.
        if tab != .portfolio, !visibleTabs.contains(tab) { tab = .today }
    }

    /// Another vault: what was open, picked or typed belongs to the old one. Undo above all, which would write a click
    /// about the old vault's proposal into the new one.
    private func forgetOldVault() {
        selection = nil
        inspectorOpen = false
        selectedDay = nil
        guide = nil
        targetFilter = nil
        query = ""
        messageText = [:]
        lastDecided = nil
        undo = Undo()
        calendarHint = nil
        importStatus = nil
        lastImport = nil
    }

    private func show(_ problem: String, _ kind: BannerKind) {
        banner = problem
        bannerKind = kind
    }

    /// After a change in Settings: pick the mode again and, in Live, pull, load the calendar and read the
    /// Classes note at once.
    func settingsChanged() {
        resolveMode()
        sync()
        importClasses(explicit: false)
    }

    // MARK: Welcome

    /// Welcome → Start my own desk: a starter vault in `~/Desk` with the person's name. A folder that already
    /// holds a vault is opened instead. Returns what went wrong, if anything.
    func startOwnDesk(name: String, tabs: Set<Tab> = Tab.starter, calendar: Bool = true, askClaude: Bool = false) -> String? {
        let path = StarterVault.defaultPath
        let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        if !StarterVault.isVault(folder) {
            do { try StarterVault.create(at: folder, name: name, tabs: tabs) } catch { return error.localizedDescription }
        }
        prefs.hiddenTabs = Set(Tab.optional.filter { !tabs.contains($0) }.map(\.rawValue))
        prefs.wantsCalendar = calendar
        useVault(path)
        tab = .today
        if askClaude { Links.open(Links.claude(seed: StarterVault.claudeSeed)) }
        return nil
    }

    /// Welcome → Open a folder I already have (a vault, or a clone of one from GitHub).
    func useVault(_ path: String) {
        prefs.vaultPath = path
        prefs.wantsLive = true
        leaveWelcome()
        settingsChanged()
    }

    /// Welcome → Look around first: the demo vault. Nothing is written.
    func leaveWelcome() {
        prefs.onboarded = true
        showWelcome = false
    }

    private var reader: VaultReader {
        VaultReader(root: vaultURL, overlay: mode == .demo ? overlay : pendingText)
    }

    /// Re-reads the vault and recomputes everything. Demo pins the clock to `demo_today`.
    func reload() {
        // Looked at before reading: what changes meanwhile is read next time.
        if mode == .live { seen = reader.fingerprint }
        behind = false
        var data = VaultData.load(reader)
        if mode == .demo {
            data.events += addedEvents
        } else {
            // `calendar/events.json` is a Demo stand-in; Live shows the Mac calendar only.
            data.events = liveEvents
            data.trips = liveTrips
            data.body = []
            if let text = garmin.flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) { data.assignGarmin(text) }
        }
        let pinned = mode == .demo ? Parse.day(demoDay ?? data.settings.demoToday, data.cal) : nil
        d = derive(data, now: pinned ?? Date())
        if mode == .demo { lastSync = d.now.addingTimeInterval(-120) }
    }

    /// Everything derived from the vault at `now`, with the day's starting point for the tide: the first look
    /// of the day records what is open; later looks count today's ticks against it.
    private func derive(_ data: VaultData, now: Date) -> Derived {
        let fresh = Derived(data: data, now: now)
        let day = fresh.cal.isoDay(now)
        // Demo keeps its own: a visit there must not move the starting point of the day in the live vault.
        var start = mode == .live ? prefs.dayStart : demoDayStart
        let open = start.map { fresh.open(forPace: $0.key) } ?? []
        if let known = start, known.day == day, known.groups.count == open.count {
            // Items were added during the day: the day's start grows with them.
            start?.groups = zip(known.groups, open).map(max)
        } else {
            start = DayStart(day: day, key: fresh.paceNow.key, groups: fresh.paceNow.groups)
        }
        if mode == .live {
            if start != prefs.dayStart { prefs.dayStart = start }
        } else {
            demoDayStart = start
        }
        return Derived(data: data, now: now, dayStart: start.map { Derived.Pace(key: $0.key, groups: $0.groups) }, quantSize: prefs.quantSize)
    }

    /// Movement is on: not in snapshots, and not when switched off in Customise.
    var motion: Bool { !isSnapshot && prefs.motion }

    /// After Desk changed one file: re-parse just that file when it feeds one part of the model, else everything.
    private func reload(changed path: String) {
        var data = d.data
        guard data.refresh(path, from: reader) else { return reload() }
        d = derive(data, now: mode == .demo ? d.now : Date())
    }

    /// Live only: moves the clock forward. The demo clock stays pinned.
    func tick() {
        guard mode == .live else { return }
        d = derive(d.data, now: Date())
    }

    /// What the files looked like at the last look, when a note last changed, and when a sync was last tried.
    @ObservationIgnored private var seen = 0
    @ObservationIgnored private var changed: Date?
    @ObservationIgnored private var lastTry = Date.distantPast
    /// Nobody can see the window, and what has happened since is still to be read.
    @ObservationIgnored private var hidden = false
    @ObservationIgnored private var behind = false

    /// Every minute, and when his window is back in view. Notes that changed on the disk are read again. A sync is made once
    /// `minutes` have gone by since the last try, or the notes have been still for 3 minutes after a change. By the clock,
    /// never by counting: a Mac that sleeps does not count. While nobody can see the window nothing is drawn, so Desk can keep
    /// its clock going under a locked screen for next to nothing.
    func keepUp(syncAfter minutes: Int, visible: Bool = true, now: Date = Date()) {
        guard mode == .live, !isSnapshot else { return }
        hidden = !visible
        let look = reader.fingerprint
        if look != seen {
            seen = look
            behind = true
            if busy == 0 { changed = now }
        }
        if visible, busy == 0 { if behind { reload() } else { tick() } }
        let still = changed.map { now.timeIntervalSince($0) >= VaultGit.quiet } ?? false
        guard still || now.timeIntervalSince(lastTry) >= Double(minutes * 60) else { return }
        sync()
        importClassesIfDue()
    }

    /// After a sync or a change in the calendar.
    private func catchUp() {
        guard hidden else { return reload() }
        seen = reader.fingerprint
        behind = true
    }

    // MARK: Selection

    /// Goes up when a text field lets go of the keyboard, so that Space, Return and Esc work on the page again.
    private(set) var keysReturned = 0
    func returnKeys() { keysReturned += 1 }

    /// What the search finds, on the tabs that are shown.
    var hits: [Derived.SearchHit] {
        let tabs = visibleTabs
        return d.search(query, scope: searchScope).filter { tabs.contains($0.tab) }
    }

    /// A search result: its tab, with the item open.
    func go(to hit: Derived.SearchHit) {
        query = ""
        tab = hit.tab
        open(hit.item)
    }

    func open(_ item: DeskItem) {
        // The quant plan has a pop-up of its own, over whatever tab he is on.
        if case .quantItem(let id) = item { return guide = .goal(id) }
        if case .quantWeek(let week) = item { return guide = .weeks(week) }
        guide = nil
        selection = item
        // A clicked row says so itself, right after this.
        openRow.id = nil
        // The details and Customise stand in the same place: the last one asked for is there.
        showCustomise = false
        showCockpit = false
        inspectorOpen = true
    }

    func search() {
        showSearch = true
        searchAsked += 1
    }

    /// The bar's tabs: those switched on, and Health and Finance only once they have data.
    var visibleTabs: [Tab] { Tab.sidebar.filter { prefs.shows($0) && ($0 != .health || d.hasHealthData) && ($0 != .finance || d.hasFinanceData) } }

    /// Customise → Tabs. Switching off the tab on screen goes back to Today.
    func setTab(_ tab: Tab, shown: Bool) {
        prefs.setShown(shown, tab: tab)
        if !shown, self.tab == tab { show(.today) }
    }

    // MARK: Today's three

    /// What was done and put off today. Demo keeps its own.
    private(set) var dayMoves: DayMoves {
        get {
            let day = d.cal.isoDay(d.now), saved = mode == .live ? prefs.dayMoves : demoDayMoves
            return saved?.day == day ? saved! : DayMoves(day: day)
        }
        set { if mode == .live { prefs.dayMoves = newValue } else { demoDayMoves = newValue } }
    }

    var moves: [Derived.Move] { d.moves(skipping: Set(dayMoves.done + dayMoves.skipped)) }

    func skip(_ move: Derived.Move) { dayMoves.skipped.append(move.id) }

    /// Writes it where it belongs: applied, written to, or ticked. The next one of its kind takes the place.
    func finish(_ move: Derived.Move) {
        let taken = switch move.opens {
        case .target(let id): (d.data.targets ?? []).first { $0.id == id }.map { setTargetStatus($0, to: TargetStatus.applied.boardWord) } ?? false
        case .person(let id): (d.data.people ?? []).first { $0.id == id }.map { setPersonStatus($0, to: PersonStatus.sent.boardWord) } ?? false
        case .check(let path, let line): toggleCheck(path: path, line: line)
        default: false
        }
        if taken { dayMoves.done.append(move.id) }
    }

    /// The quick "add …" line in Find: a task at the end of the inbox.
    @discardableResult
    func addTask(_ title: String, due: Date?) -> Bool {
        let day = due.map { d.cal.isoDay($0) }
        return edit(VaultData.tasksFile) { Parse.addTask($0, title: title, due: day) }
    }

    /// Customise → Tabs → New tab. It opens at once.
    func addOwnTab() { if let tab = prefs.addOwnTab() { show(tab) } }

    func use(_ setup: Setup) {
        prefs.use(setup)
        if !visibleTabs.contains(tab) { show(.today) }
    }

    func removeOwnTab(_ tab: Tab) {
        if self.tab == tab { show(.today) }
        prefs.removeOwnTab(tab)
    }

    func show(_ tab: Tab) {
        // Space and Return act on the chosen row, so it must not stay chosen on a page he has left.
        if tab != self.tab { selection = tab == .today ? d.focus.first.map { .row($0.id) } : nil }
        self.tab = tab
        inspectorOpen = false
        showCockpit = false
        guide = nil
        pointed = nil
    }

    /// The pointer came to a row that has its place on the gauge, or left it.
    func point(_ id: String, _ on: Bool) {
        if on { pointed = id } else if pointed == id { pointed = nil }
    }

    /// Space: ticks the highlighted item, if it can be ticked.
    func tickSelection() {
        switch selection {
        case .row(let id):
            if let row = d.focus.first(where: { $0.id == id }) { toggleFocus(row) }
        case .task(let line):
            if let task = data.tasks.first(where: { $0.line == line }) { toggle(task) }
        case .check(let path, let line):
            toggleCheck(path: path, line: line)
        default:
            break
        }
    }

    // MARK: Edits (Demo: memory only. Live: disk, then commit, pull --rebase, push.)

    func canWrite(_ path: String) -> Bool {
        VaultWriter.isWritable(path, studyFile: data.settings.exam?.file)
    }

    /// An edit that was not written, with the sentence for the banner.
    private struct Refused: Error {
        let message: String
        /// The file holds something Desk cannot read, so an edit would replace all of it with one entry.
        static func unreadable(_ path: String) -> Refused {
            Refused(message: "\(path) has a mistake in it and Desk cannot read it, so nothing was written. Correct the file, then try again.")
        }
    }

    /// A change that waits for the git job in front of it.
    private struct Waiting {
        let path: String
        let transform: (String) throws -> String?
    }

    /// Changes one of Jose's files. `transform` gets the file's current text and returns the new
    /// text, or `nil` when the edit no longer applies (the file changed underneath). True when it was taken.
    /// The view changes at once. Live writes never overlap a running git operation: while one runs, the change
    /// is shown from memory and written when it ends. Commits and pushes wait for a pause in ticking (`syncPause`).
    @discardableResult
    private func edit(_ path: String, _ transform: @escaping (String) throws -> String?) -> Bool {
        do {
            guard canWrite(path) else { throw Refused(message: "Desk does not write \(path).") }
            if mode == .live, busy == 0 {
                try applyLive(path, transform)
                if VaultWriter.isCommitted(path) { scheduleSync(path) }
                return true
            }
            guard let text = try transform(reader.text(path) ?? "") else {
                if mode == .demo { reload() }
                throw Refused(message: Self.stale(path))
            }
            if mode == .demo {
                // Demo never writes to disk.
                overlay[path] = text
                reload(changed: path)
            } else {
                pendingText[path] = text
                waiting.append(Waiting(path: path, transform: transform))
                reload(changed: path)
                enqueue(failure: "Could not save \(path)", isSync: false) { [weak self] _ in try self?.landNext() }
            }
            return true
        } catch {
            show((error as? Refused)?.message ?? "Could not save \(path): \(error.localizedDescription)", .edit)
            return false
        }
    }

    /// Writes the change that has waited longest. Once none is left for its file, the view shows the file on disk again.
    private func landNext() throws {
        guard !waiting.isEmpty else { return }
        let change = waiting.removeFirst()
        defer {
            if !waiting.contains(where: { $0.path == change.path }) {
                pendingText[change.path] = nil
                reload(changed: change.path)
            }
        }
        try applyLive(change.path, change.transform)
        if VaultWriter.isCommitted(change.path) { scheduleSync(change.path) }
    }

    /// Commits and pushes once ticking pauses, so five quick ticks make one sync instead of five in a row.
    private func scheduleSync(_ path: String) {
        dirty.insert(path)
        syncTimer?.cancel()
        let queuedIn = epoch
        syncTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.syncPause)
            guard !Task.isCancelled, let self, self.epoch == queuedIn else { return }
            self.flushSync()
        }
    }

    private func flushSync() {
        syncTimer?.cancel()
        syncTimer = nil
        let paths = dirty.sorted()
        dirty = []
        guard !paths.isEmpty else { return }
        enqueue(failure: "Saved locally, but the vault did not sync") { [weak self] git in
            do { self?.noteJoined(try await git.commitAndSync(paths: paths)) } catch {
                // Another tool may have held the vault before anything was committed: the next sync tries these again.
                self?.dirty.formUnion(paths)
                throw error
            }
        }
    }

    /// Quitting now would lose a change that waits in memory, or leave a tick uncommitted.
    var hasUnfinishedWork: Bool { mode == .live && (!waiting.isEmpty || !dirty.isEmpty) }

    /// Something here is not on GitHub yet, and Desk can send it.
    var hasUnsentNotes: Bool { mode == .live && VaultGit.hasUnsent(prefs.vaultURL, besides: Set(leftBehind.map(\.path))) }

    /// On quit: lets the git job in hand end (for `quitPause` at most), then writes and commits what waited behind it, and
    /// sends the notes that changed: until Desk is opened again nobody else does.
    func finishBeforeQuit() async {
        func wait(_ limit: Duration) async {
            let end = ContinuousClock.now + limit
            while mode == .live, busy > 0, ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(50)) }
        }
        await wait(Self.quitPause)
        commitBeforeQuit()
        guard hasUnsentNotes, busy == 0 else { return }
        sync(byHand: true)
        await wait(Self.sendPause)
    }

    /// The Mac goes to sleep, perhaps until after the morning run: the notes that changed go out now. macOS waits while this
    /// runs, so it waits for the sync itself, a few seconds at most.
    func sendBeforeSleep() {
        guard hasUnsentNotes else { return }
        sync(byHand: true)
        let end = Date().addingTimeInterval(8)
        while busy > 0, Date() < end { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
    }

    /// On quit: write what still waits in memory and commit what was waiting for the pause, so no tick is lost or left
    /// uncommitted. The next sync pushes it.
    func commitBeforeQuit() {
        guard hasUnfinishedWork else { return }
        let git = Git(root: prefs.vaultURL)
        // In the middle of a rebase the files are git's; in any other phase of a sync a new edit does no harm.
        guard !git.isRepo || git.busyReason() == nil else { return }
        while !waiting.isEmpty { try? landNext() }
        syncTimer?.cancel()
        guard git.isRepo, busy == 0 else { return }
        for path in dirty.sorted() {
            _ = try? git.run(["add", "--", path])
            _ = try? git.run(["commit", "-m", VaultWriter.commitMessage(for: path), "--", path])
        }
        dirty = []
    }

    private static func stale(_ path: String) -> String {
        "\(path) changed on disk, so nothing was written. The view is reloaded; try again."
    }

    private func applyLive(_ path: String, _ transform: (String) throws -> String?) throws {
        // Demo never writes to disk, even if an edit was queued while the app was still Live.
        guard mode == .live else { throw Refused(message: "Not saved: Desk is no longer in Live mode.") }
        // The file on disk, not the view: a change waiting in `pendingText` is already in the view.
        guard let text = try transform(VaultReader(root: prefs.vaultURL).text(path) ?? "") else {
            reload()
            throw Refused(message: Self.stale(path))
        }
        try VaultWriter.write(text, to: path, in: prefs.vaultURL, studyFile: data.settings.exam?.file)
        reload(changed: path)
    }

    /// Queues git work behind whatever is already running. A failure shows the banner. A sync (`isSync`) may
    /// pull other changes, so everything is re-read after it; a waiting write has already refreshed its file.
    private func enqueue(failure: String, isSync: Bool = true, _ work: @escaping (VaultGit) async throws -> Void) {
        guard let git else { return }
        let previous = pending
        let queuedIn = epoch
        busy += 1
        pending = Task { [weak self] in
            await previous?.value
            // The mode or the vault changed while this waited: drop it, write nothing.
            guard let self, self.epoch == queuedIn else { return }
            do {
                try await work(git)
                self.finished(nil, queuedIn, isSync: isSync)
            } catch let refused as Refused {
                self.finished(refused.message, queuedIn, isSync: isSync)
            } catch {
                self.finished("\(failure). \(error.localizedDescription)", queuedIn, isSync: isSync)
            }
        }
    }

    private func finished(_ problem: String?, _ queuedIn: Int, isSync: Bool) {
        guard epoch == queuedIn else { return }
        busy -= 1
        if let problem {
            show(problem, isSync ? .sync : .edit)
        } else if isSync, bannerKind == .sync {
            banner = nil
        }
        if busy == 0 { syncing = false }
        guard isSync else { return }
        syncProblem = problem
        if problem == nil { lastSync = Date() }
        catchUp()
    }

    /// Syncs what is waiting for the pause and waits for all queued git work (used by tests).
    func settle() async {
        repeat {
            if syncTimer != nil { flushSync() }
            await pending?.value
        } while syncTimer != nil
    }

    /// The title the model holds for a checkbox, used to check the line is still the same item.
    private func checkTitle(path: String, line: Int) -> String? {
        if path == VaultData.tasksFile { return data.tasks.first { $0.line == line }?.title }
        if path == data.settings.exam?.file, let study = data.study {
            return (study.theory + study.problems + study.lists.flatMap(\.items) + study.review.map(\.check)).first { $0.line == line }?.title
                ?? study.papers.first { $0.line == line }?.title
        }
        return (data.unis.first { $0.path == path }?.items ?? data.projects.first { $0.path == path }?.items)?.first { $0.line == line }?.title
    }

    /// Flips a Markdown checkbox in one of Jose's files.
    /// If the file changed since it was read, the item is found again by its title; a tick never
    /// lands on a different item.
    @discardableResult
    func toggleCheck(path: String, line: Int) -> Bool {
        guard let title = checkTitle(path: path, line: line) else { return false }
        return edit(path) { Parse.toggleCheckbox(in: $0, line: line, expecting: title) }
    }

    /// Ticks an item of the quant plan, or clears it: the box on the one line of its progress note that ends in the item's id.
    /// The state is named, not flipped, so an edit that waited behind a sync cannot undo a tick made meanwhile.
    @discardableResult
    func setQuant(_ item: QuantPlan.Item, done: Bool) -> Bool {
        edit(VaultData.quantProgressFile) { text in
            switch Parse.settingTick(in: text, code: item.id, done: done) {
            case .success(let changed): return changed
            case .failure(let problem): throw Refused(message: problem.message)
            }
        }
    }

    func setQuantSize(_ size: QuantSize) {
        prefs.quantSize = size
        d = derive(data, now: d.now)
    }

    /// What he ticked and opened inside the goals. Demo keeps its own: its goals have the same ids as his.
    private(set) var quantMarks: QuantMarks {
        get { mode == .live ? prefs.quantMarks ?? QuantMarks() : demoQuantMarks }
        set { if mode == .live { prefs.quantMarks = newValue } else { demoQuantMarks = newValue } }
    }

    /// What he opened and closed on the quant pages. The demo's are forgotten with it.
    var quantFolds: [String: Bool] {
        get { mode == .live ? prefs.quantFolds : demoQuantFolds }
        set { if mode == .live { prefs.quantFolds = newValue } else { demoQuantFolds = newValue } }
    }

    /// The goal he is on: the one he last worked on, until it is done, or else what the week asks for first.
    var quantGoal: QuantPlan.Item? {
        if let id = quantMarks.goal, let item = d.quantItem(id), !d.isDone(item) { return item }
        return d.quantWeek(d.quantNow).flatMap(d.quantNext)
    }

    func workOn(_ item: QuantPlan.Item) { quantMarks.goal = item.id }

    /// Work on a goal of a week to come is a look ahead, and one that is done is only looked up again: neither takes the place of what
    /// is due now.
    private func touched(_ item: QuantPlan.Item) {
        if !d.isDone(item), let week = d.quantWeek(of: item.id), week.id <= d.quantNow { workOn(item) }
    }

    func setQuantStep(_ step: Int, of item: QuantPlan.Item, done: Bool) {
        quantMarks.set(step, of: item, done: done)
        touched(item)
    }

    /// A link of a goal: the page, PDF or video it names, or a tab of Desk's own.
    func openQuant(_ link: QuantPlan.Link, of item: QuantPlan.Item) {
        quantMarks.open(link, of: item)
        touched(item)
        follow(link)
    }

    func follow(_ link: QuantPlan.Link) {
        switch link.place {
        case .web(let url): hand(url)
        case .tab(let tab):
            if visibleTabs.contains(tab) { show(tab) } else { show("\(prefs.title(tab)) is not one of your tabs now. Customise can bring it back.", .edit) }
        case .note(let name):
            // One that Desk has a page for opens there. Any other opens where he can write in it.
            let page = d.guidePage(named: name)
            if case .note(let path, _) = page { openNote(path) } else if let page { guide = page } else { openNote(name) }
        }
    }

    private func openNote(_ file: String) {
        if let url = Links.obsidian(vault: vaultName, file: file) { hand(url) }
    }

    /// A link inside one of his notes: another note opens in the pop-up, or in Obsidian when it is not one of the plan's, and a web
    /// page in the browser. Nothing else is opened.
    func follow(_ url: URL) {
        if var note = Parse.noteTarget(url) {
            if note.hasPrefix("#") {
                // `[[#Books]]`: a part of the note it stands in.
                guard case .note(let path, _) = guide else { return }
                note = path + note
            }
            if let page = d.guidePage(named: note) { guide = page } else { openNote(note) }
        } else if Links.web(url.absoluteString) != nil {
            hand(url)
        }
    }

    @discardableResult
    func toggle(_ task: TaskItem) -> Bool {
        toggleCheck(path: VaultData.tasksFile, line: task.line)
    }

    /// Ticking a Focus row ticks its task in `TASKS.md`; a row with no task is recorded as a click.
    func toggleFocus(_ row: SnapshotRow) {
        if let task = d.task(titled: row.title) {
            toggle(task)
        } else {
            decide(row.id, d.isDone(row) ? .reopen : .confirm)
        }
    }

    /// Appends one click to `desk/decisions.jsonl`, so the agent never re-proposes.
    @discardableResult
    func decide(_ rowID: String, _ action: Decision.Action) -> Bool {
        func quoted(_ value: String) -> String {
            String(data: (try? JSONEncoder().encode(value)) ?? Data("\"\"".utf8), encoding: .utf8) ?? "\"\""
        }
        let line = "{\"at\": \(quoted(cal.isoStamp(now))), \"row\": \(quoted(rowID)), \"action\": \(quoted(action.rawValue))}"
        return edit(VaultData.decisionsFile) { text in
            text + (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + line + "\n"
        }
    }

    /// Add (a proposed event) or Confirm (a proposed tick). Nothing happens without this click, and the proposal leaves
    /// the queue only when all of it worked.
    func accept(_ row: SnapshotRow) {
        var done = Undo()
        if row.action == "add_event" {
            // A proposal with no event cannot be added, and must not be recorded as a clean confirmation.
            guard let event = row.event else {
                banner = "This proposal has no event to add."
                return
            }
            // Title and times only: nothing else from the email reaches the calendar.
            if mode == .live {
                do {
                    guard let calendar else { throw Git.Failure(message: "The calendar is not available.") }
                    done.event = try calendar.add(title: event.title, start: event.start.date, end: event.end.date, allDay: event.allDay ?? false)
                } catch {
                    banner = "Could not add the event: \(error.localizedDescription)"
                    return
                }
            } else {
                addedEvents.append(CalEvent(id: "added-\(row.id)", calendar: "Desk", title: event.title,
                                            start: event.start.date, end: event.end.date, allDay: event.allDay ?? false))
            }
        } else if let task = d.task(titled: row.title), !task.done {
            guard toggle(task) else { return }
            done.task = task.title
        }
        guard decide(row.id, row.action == "add_event" ? .add : .confirm) else {
            takeBack(done, of: row.id)
            return
        }
        calendarChanged()
        undo = done
        lastDecided = row.id
    }

    func dismiss(_ row: SnapshotRow) {
        guard decide(row.id, .dismiss) else { return }
        undo = Undo()
        lastDecided = row.id
    }

    /// Undo: takes back what the last click did and puts the proposal back in the queue.
    func reopenLast() {
        guard let id = lastDecided, takeBack(undo, of: id) else { return }
        decide(id, .reopen)
        calendarChanged()
        undo = Undo()
        lastDecided = nil
    }

    /// Removes the event Add made and unticks the task Confirm ticked: only what that click did itself.
    @discardableResult
    private func takeBack(_ done: Undo, of rowID: String) -> Bool {
        if let event = done.event {
            do { try calendar?.remove(event) } catch {
                banner = "Could not remove the event from the calendar: \(error.localizedDescription)"
                return false
            }
        }
        addedEvents.removeAll { $0.id == "added-\(rowID)" }
        if let title = done.task, let task = d.task(titled: title), task.done { return toggle(task) }
        return true
    }

    /// Sets a contact's status in `contacts/board.json`, in the board's own words.
    @discardableResult
    func setPersonStatus(_ person: Person, to status: String) -> Bool {
        guard let id = person.sourceID else {
            banner = "This contact is not in contacts/board.json, so its status cannot be set here."
            return false
        }
        return edit(VaultData.contactsBoardFile) { Parse.setBoardStatus($0, id: id, status: status) }
    }

    // MARK: Student details (tutoring/, local, never committed)

    /// Sets a student's parent or phone in `contacts.json`, the only file with names and numbers.
    func updateContact(_ initials: String, parent: String? = nil, phone: String? = nil) {
        let cal = cal
        let first = String(d.studentName(initials).split(separator: " ").first ?? Substring(initials))
        edit(VaultData.tutoringContactsFile) { text in
            guard var contacts = Parse.editable(TutoringContact.self, text, cal) else { throw Refused.unreadable(VaultData.tutoringContactsFile) }
            var contact = contacts[initials] ?? TutoringContact(parent: "", student: first, phone: "")
            if let parent { contact.parent = parent.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let phone { contact.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines) }
            contacts[initials] = contact
            return Parse.contactsJSON(contacts)
        }
    }

    /// After Copy: what Jose changed becomes that student's own wording, and a name he greeted is kept as their parent.
    /// Returns the sentences left out because they are only true this time.
    func learnMessage(_ edited: String, payment: Payment, reminder: Bool, merged: Bool = false) -> [String] {
        guard !edited.isEmpty, edited != d.tutoringMessage(for: payment, reminder: reminder, merged: merged) else { return [] }
        let (path, text, learned) = d.learned(from: edited, payment: payment, reminder: reminder, merged: merged)
        if let text { edit(path) { _ in text + "\n" } }
        if let parent = learned.parent { updateContact(payment.initials, parent: parent) }
        return learned.leftOut
    }

    /// Sets a student's level, subject or payment method in `students.md`.
    func updateStudent(_ initials: String, level: String? = nil, subject: String? = nil, paysBy: String? = nil) {
        edit(VaultData.studentsFile) { Parse.updateStudentRow($0, initials: initials, level: level, subject: subject, paysBy: paysBy) }
    }

    // MARK: Finance (finance/: local, never committed)

    /// Puts every payment with this name in `category` from now on.
    func setCategory(_ name: String, _ category: SpendCategory) {
        let cal = cal
        edit(VaultData.categoriesFile) { text in
            // As plain words, so a category this version does not know is kept.
            guard var chosen = Parse.editable(String.self, text, cal) else { throw Refused.unreadable(VaultData.categoriesFile) }
            chosen[name] = category.rawValue
            return Parse.prettyJSON(chosen)
        }
    }

    /// Sets a category's monthly limit; `nil` removes it.
    func setBudget(_ category: SpendCategory, _ amount: Double?) {
        let cal = cal
        edit(VaultData.budgetsFile) { text in
            guard var budgets = Parse.editable(Double.self, text, cal) else { throw Refused.unreadable(VaultData.budgetsFile) }
            budgets[category.rawValue] = amount
            return Parse.prettyJSON(budgets)
        }
    }

    // MARK: Internships (internships/board.json)

    /// Sets a posting's or target's status in the board, in the board's own words.
    @discardableResult
    func setTargetStatus(_ target: Target, to status: String) -> Bool {
        guard let id = target.sourceID else {
            banner = "This list is not in internships/board.json, so its statuses cannot be set here."
            return false
        }
        let list = target.list == .applyNow ? "openings" : "targets"
        return edit(VaultData.boardFile) { Parse.setBoardStatus($0, id: id, status: status, in: list) }
    }

    // MARK: Tutoring (tutoring/payments.csv: local, never committed)

    /// Changes these rows of `payments.csv` in place; every other line is kept as it is.
    private func upsert(_ payments: [Payment]) {
        // The import rewrites payments.csv; a click during it could be lost.
        guard !importing else {
            banner = "Desk is reading the Classes note. Try again in a few seconds."
            return
        }
        let cal = cal
        edit(VaultData.paymentsFile) { payments.reduce($0) { Parse.upsertPayment($1, in: $0, cal) } }
    }

    /// One message may ask for several months. One that was sent before keeps its day.
    func markSent(_ payments: [Payment]) {
        upsert(payments.filter { $0.sent == nil }.map { payment in
            var payment = payment
            payment.sent = d.today
            return payment
        })
    }

    func markPaid(_ payment: Payment) {
        var payment = payment
        payment.paid = d.today
        upsert([payment])
    }

    // MARK: The Classes note (Notes → tutoring/, Live only)

    /// The last read of the Classes note: when, and its one-line result or why it failed.
    private(set) var importStatus: String?
    @ObservationIgnored private var importing = false
    @ObservationIgnored private var lastImport: Date?
    /// How often the 15-minute sync reads the note again; each read wakes Notes.
    static let importInterval: TimeInterval = 3 * 3600

    /// On the periodic sync: reads the note again once `importInterval` has passed since the last read.
    func importClassesIfDue() {
        guard let last = lastImport, Date().timeIntervalSince(last) >= Self.importInterval else { return }
        importClasses(explicit: false)
    }

    /// Live: reads the Classes note through Notes and rewrites `tutoring/` (gitignored, so no git). Runs on
    /// launch and on Sync Now, never on the 15-minute timer, because each read wakes Notes. A failure shows
    /// the banner only when Jose asked for the sync (⌘R).
    func importClasses(explicit: Bool) {
        guard mode == .live, !isSnapshot, !importing else { return }
        let vault = prefs.vaultURL
        // Only a vault set up for tutoring reads the Classes note: nobody else is asked for access to Notes.
        guard FileManager.default.fileExists(atPath: vault.appendingPathComponent(ClassesImport.settingsFile).path) else { return }
        importing = true
        let cal = cal
        let queuedIn = epoch
        Task { [weak self] in
            let outcome = await Task.detached(priority: .utility) { () -> (checks: Int, error: String?) in
                do {
                    return (Set(try ClassesImport.run(vault: vault, today: Date(), cal: cal).checks).count, nil)
                } catch {
                    return (0, error.localizedDescription)
                }
            }.value
            guard let self else { return }
            self.importing = false
            guard self.epoch == queuedIn, self.mode == .live else {
                // The vault changed while Notes was being read: the new one still needs its own read.
                self.importClasses(explicit: false)
                return
            }
            let time = self.cal.format(Date(), "HH:mm")
            self.lastImport = Date()
            if let error = outcome.error {
                self.importStatus = "Not read from Notes at \(time): \(error)"
                if explicit { self.show("The Classes note was not imported. \(error)", .notes) }
            } else {
                if self.bannerKind == .notes { self.banner = nil }
                self.importStatus = "Read from Notes at \(time)"
                    + (outcome.checks > 0 ? ", \(outcome.checks) to check in \(ClassesImport.reviewFile)" : "")
            }
            self.reload()
        }
    }

    // MARK: Sync

    /// ⌘R, the round button and Retry: the vault, the calendar and the Classes note.
    func syncNow() {
        sync(byHand: true)
        importClasses(explicit: true)
    }

    /// Live: save the notes, bring in GitHub's side and send this Mac's (`VaultGit`), then re-read the vault and the
    /// calendar. On failure, a banner: never a silently stale view. Demo: re-read the bundled vault.
    func sync(byHand: Bool = false) {
        guard mode == .live else {
            reload()
            return
        }
        lastTry = Date()
        changed = nil
        // Changes waiting for the pause go first, so the pull never meets an uncommitted tick.
        if !dirty.isEmpty { flushSync() }
        syncedByHand = (byHand || syncing && syncedByHand) && git != nil
        // One is already running: a second click does not queue another.
        guard !syncing else { return }
        syncing = git != nil
        let queuedIn = epoch
        enqueue(failure: "Sync failed, so this view may be stale") { [weak self] git in
            // The Mac has just woken up and the network is not there yet: wait a little before saying anything.
            for pause in Self.offlinePauses {
                do {
                    self?.took(try await git.pull(byHand: byHand), queuedIn)
                    return
                } catch let problem as Git.Failure where problem.isOffline {
                    try? await Task.sleep(for: pause)
                }
            }
            self?.took(try await git.pull(byHand: byHand), queuedIn)
        }
        refreshCalendar()
    }

    /// His answer about many notes that vanished at once.
    func settleGone(bringBack: Bool) {
        let queuedIn = epoch
        enqueue(failure: "Sync failed, so this view may be stale") { [weak self] git in
            self?.took(try await git.settleGone(bringBack: bringBack), queuedIn)
        }
    }

    private func took(_ report: SyncReport, _ queuedIn: Int) {
        guard epoch == queuedIn else { return }
        leftBehind = report.left
        // Changed just before Desk was opened, say: it goes out in 3 minutes, or on quitting if that comes first.
        if report.isFresh { changed = Date() }
        noteJoined(report)
    }

    private func noteJoined(_ report: SyncReport) {
        guard mode == .live, !report.joined.isEmpty else { return }
        prefs.joinedNotes += report.joined.filter { !prefs.joinedNotes.contains($0) }
    }

    /// After Add or Undo. Demo has no Mac calendar: what was added there is in memory and comes in with a full read.
    private func calendarChanged() {
        if mode == .live { refreshCalendar() } else { reload() }
    }

    /// Live: asks for calendar access once, then loads events around today.
    func refreshCalendar() {
        guard mode == .live, prefs.wantsCalendar, let calendar else { return }
        let cal = cal, queuedIn = epoch, today = Date()
        Task { [weak self] in
            let granted = await calendar.requestAccess()
            let events = granted ? await calendar.events(from: cal.add(days: -62, to: today), to: cal.add(days: 120, to: today)) : []
            let trips = granted ? await calendar.trips(from: cal.add(days: -730, to: today), to: cal.add(days: 365, to: today)) : []
            guard let self, self.epoch == queuedIn, self.mode == .live else { return }
            self.calendarHint = granted ? nil : "Calendar access is off: System Settings → Privacy & Security → Calendars → Desk."
            self.liveEvents = events
            self.liveTrips = trips
            self.catchUp()
        }
    }
}
