import Foundation

/// The quant plan on the Studying tab: his week, what is next, how far every subject is.
extension Derived {
    var quant: QuantPlan? { data.quant }

    /// An exam that is still ahead leads Studying, and the quant plan stands under it. Once it is over, the plan leads.
    var examLeads: Bool { study != nil && !examDone }

    /// What is wrong with the files behind Studying, one line each.
    var studyingProblems: [String] {
        let exam = data.settings.exam.flatMap { study == nil ? data.hint($0.file) ?? "\($0.file) could not be read." : nil }
        return [exam].compactMap { $0 } + quantProblems
    }

    var quantProblems: [String] {
        var lines = [VaultData.quantPlanFile, VaultData.quantProgressFile, VaultData.quantLogFile].compactMap { data.issues[$0] }
        if let quant, data.issues[VaultData.quantProgressFile] == nil {
            let counts = quant.items.map { data.quantTicks.lines[$0.id] ?? 0 }
            let missing = counts.filter { $0 == 0 }.count, repeated = counts.filter { $0 > 1 }.count
            if missing > 0 { lines.append("\(Self.plural(missing, "item")) without a line in \(VaultData.quantProgressFile), so Desk cannot tick \(missing == 1 ? "it" : "them").") }
            if repeated > 0 { lines.append("\(Self.plural(repeated, "item")) with two lines or more in \(VaultData.quantProgressFile), so Desk cannot tick \(repeated == 1 ? "it" : "them").") }
        }
        return lines
    }

    /// The subjects with something to know.
    var quantSubjects: [QuantPlan.Subject] { quant?.subjects.filter { !$0.know.isEmpty } ?? [] }

    /// The notes of the plan's folder: the plan first, then its parts, then the rest by name. A brief for Desk itself is no study note.
    var quantNotes: [QuantNote] {
        let order = ["Plan", "Week by week", "Projects", "Library", "Tests", "Test log", "Firms and dates", "Who gets in", "Progress"]
        func place(_ note: QuantNote) -> (Int, String) { (order.firstIndex(of: note.title) ?? order.count, note.title) }
        return data.quantNotes.filter { !$0.title.hasPrefix("Desk prompt") }.sorted { place($0) < place($1) }
    }

    // MARK: The pop-up

    /// The pages beside the goals: what Desk draws from the plan, then the notes it has no page of its own for. A part that is not
    /// there takes no line, and where the plan itself is missing the note stands in for it.
    var guidePages: [(title: String, page: GuidePage)] {
        let notes = quantNotes
        func entry(_ title: String, _ page: GuidePage, _ exists: Bool = true) -> (title: String, page: GuidePage)? {
            exists ? (title, page) : notes.first { page.notes.contains($0.title) }.map { (title, .note($0.path)) }
        }
        let drawn = [
            notes.first { $0.title == "Plan" }.map { (title: "Overview", page: GuidePage.note($0.path)) },
            entry("All weeks", .weeks(nil), quant?.weeks.isEmpty == false), entry("Progress", .progress, !quantBars.isEmpty),
            entry("Projects", .projects, quant?.projects.isEmpty == false), entry("Tests", .tests, quant?.tests.isEmpty == false),
            entry("Firms", .firms, quant?.firms.isEmpty == false),
        ].compactMap { $0 }
        let told = Set(["Plan"] + [GuidePage.weeks(nil), .progress, .projects, .tests, .firms].flatMap(\.notes))
        return drawn + notes.filter { !told.contains($0.title) }.map { ($0.title, .note($0.path)) }
    }

    /// The notes a page of Desk's own is drawn from, to read them whole.
    func quantNotes(behind page: GuidePage) -> [QuantNote] { quantNotes.filter { page.notes.contains($0.title) } }

    /// The entry of the list that stands for a page: its own, or the one that is drawn from that note.
    func guideEntry(_ page: GuidePage) -> GuidePage? {
        let pages = guidePages.map(\.page)
        if case .note(let path, _) = page {
            return pages.first { $0 == .note(path) } ?? pages.first { quantNotes(behind: $0).contains { $0.path == path } }
        }
        return pages.first { $0.isSame(as: page) }
    }

    /// Where his notes say more about a goal: the note with a heading of its subject's name, and the page of its kind. The list of
    /// ticks says no more than the goal does.
    func quantNotes(about item: QuantPlan.Item) -> [(title: String, page: GuidePage)] {
        let about = item.subject.flatMap { subject in
            quantNotes.lazy.filter { $0.path != VaultData.quantProgressFile && Parse.headings($0.text ?? "", level: 2).contains(subject) }.first.map { (title: "\($0.title): \(subject)", page: GuidePage.note($0.path, at: subject)) }
        }
        let kind: GuidePage? = switch item.kind {
        case .project: .projects
        case .test: .tests
        case .apply: .firms
        default: nil
        }
        return [about, kind.flatMap { kind in guidePages.first { $0.page == kind } }].compactMap { $0 }
    }

    /// The page for a link of a note to another: "Quant library#Probability". `nil`: that note is not in the plan's folder.
    func guidePage(named target: String) -> GuidePage? {
        let parts = target.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        var name = ((parts[0] as NSString).lastPathComponent).lowercased()
        if name.hasSuffix(".md") { name.removeLast(3) }
        guard let note = quantNotes.first(where: { (($0.path as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased() == name }) else { return nil }
        if parts.count > 1, !parts[1].isEmpty, !parts[1].hasPrefix("^") { return .note(note.path, at: Parse.part(parts[1], of: note.text ?? "")) }
        // Where Desk has a page of its own for it, that one: it is the same and can be ticked and filtered.
        return guidePages.map(\.page).first { $0.notes.first == note.title } ?? .note(note.path)
    }

    // MARK: The week

    /// The week today is in: the last one that has begun, the first before the plan starts, and the autumn (one past the
    /// last week) once the weeks are over.
    var quantNow: Int {
        guard let quant, let last = quant.weeks.last else { return 0 }
        if today > last.end { return quant.autumn.isEmpty ? last.id : quant.weeks.count }
        return quant.weeks.last { $0.start <= today }?.id ?? 0
    }

    func quantWeek(_ index: Int) -> QuantPlan.Week? {
        quant.flatMap { $0.weeks.indices.contains(index) ? $0.weeks[index] : nil }
    }

    func quantItem(_ id: String) -> QuantPlan.Item? { quant?.items.first { $0.id == id } }

    /// The week a goal belongs to.
    func quantWeek(of id: String) -> QuantPlan.Week? { quant?.weeks.first { $0.items.contains { $0.id == id } } }

    func isDone(_ item: QuantPlan.Item) -> Bool { data.quantTicks.done.contains(item.id) }

    /// Whether an item belongs to a week of the chosen size.
    func shows(_ item: QuantPlan.Item) -> Bool {
        switch quantSize {
        case .low: (item.lowHours ?? 0) > 0
        case .core: item.kind != .extra
        case .full: true
        }
    }

    func hours(_ item: QuantPlan.Item) -> Double? { quantSize == .low && shows(item) ? item.lowHours : item.hours }

    /// The week's items at the chosen size, in the order of the groups.
    func quantItems(_ week: QuantPlan.Week) -> [QuantPlan.Item] {
        QuantPlan.Group.allCases.flatMap { group in week.items.filter { $0.kind.group == group && shows($0) } }
    }

    func progress(_ week: QuantPlan.Week) -> Progress {
        let items = quantItems(week)
        return Progress(done: items.filter(isDone).count, total: items.count)
    }

    /// The weeks by the parts of the plan. Weeks that no part names stand without a title.
    var quantParts: [(phase: QuantPlan.Phase?, weeks: [QuantPlan.Week])] {
        (quant?.weeks ?? []).reduce(into: []) { parts, week in
            let phase = quant?.phases.first { ($0.from...max($0.from, $0.to)).contains(week.number) }
            if let last = parts.last, last.phase == phase { parts[parts.count - 1].weeks.append(week) } else { parts.append((phase, [week])) }
        }
    }

    /// The one to do first: the nearest deadline among what is not ticked, or else the first.
    func quantNext(_ week: QuantPlan.Week) -> QuantPlan.Item? {
        let open = quantItems(week).filter { !isDone($0) }
        let dated = open.compactMap { item in item.deadline.map { (item, $0) } }
        return dated.min { $0.1 < $1.1 }?.0 ?? open.first
    }

    /// The daily 15 minutes that hold on a day. In another week than this one: on its first day.
    func quantDaily(_ week: QuantPlan.Week) -> QuantPlan.Daily? {
        let day = week.id == quantNow ? today : week.start
        return quant?.daily.first { ($0.until ?? .distantFuture) >= day }
    }

    /// What he skipped in the weeks behind him, oldest first.
    var quantLeft: [(week: QuantPlan.Week, item: QuantPlan.Item)] {
        quant?.weeks.prefix(quantNow).flatMap { week in quantItems(week).filter { !isDone($0) }.map { (week, $0) } } ?? []
    }

    /// "5 h", "2 h 30", "45 min".
    static func hourParts(_ hours: Double) -> [Figure.Part] {
        let minutes = Int((hours * 60).rounded()), whole = minutes / 60, rest = minutes % 60
        if whole == 0, rest > 0 { return [.init(text: String(rest)), .init(text: "min", unit: true)] }
        return [.init(text: String(whole)), .init(text: rest > 0 ? "h \(String(format: "%02d", rest))" : "h", unit: true)]
    }

    static func hoursWords(_ hours: Double) -> String { hourParts(hours).map(\.text).joined(separator: " ") }

    /// `alone`: it stands under the title "Quant", so it need not say so again.
    func quantSummary(alone: Bool = false) -> [Phrase] {
        let name = alone ? "" : "Quant: "
        func said(_ words: String) -> [Phrase] { [Phrase(text: alone ? words.prefix(1).uppercased() + words.dropFirst() : name + words, strong: true)] }
        guard let quant, !quant.weeks.isEmpty else { return [] }
        guard let week = quantWeek(quantNow) else { return said("the \(quant.weeks.count) weeks are over.") }
        let items = quantItems(week), open = items.filter { !isDone($0) }
        guard !open.isEmpty else { return said(items.isEmpty ? "nothing this week." : "this week is done.") }
        let left = open.compactMap(hours).reduce(0, +), rest = left > 0 ? ", \(Self.hoursWords(left)) to go." : "."
        let count = "\(items.count - open.count) of \(items.count) done", now = "\(alone ? "This" : "Quant this") week: "
        guard let theme = week.theme else { return [Phrase(text: now + count, strong: true), Phrase(text: rest)] }
        // Some end their sentence themselves: "Do the edits hold?"
        return [Phrase(text: now + theme + (theme.last.map(".?!".contains) == true ? "" : "."), strong: true), Phrase(text: " \(count)\(rest)")]
    }

    /// "5 h 30, due 10 Jan, in 17 days": how long a goal takes, and until when.
    func timing(_ item: QuantPlan.Item) -> String? {
        let done = isDone(item), left = item.deadline.map { cal.days(from: today, to: $0) }
        let due = item.deadline.map { "\((left ?? 0) < 0 && !done ? "was due" : "due") \(cal.shortDay($0))" }
        let away = done ? nil : left.flatMap { $0 < 0 ? nil : $0 == 0 ? "today" : "in \(Self.plural($0, "day"))" }
        let parts = [hours(item).map(Self.hoursWords), due, away].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// What a goal is about: in its own words, or else in those of the project it works on.
    func about(_ item: QuantPlan.Item) -> String? { item.about ?? project(of: item)?.pitch }

    /// The project a goal belongs to: the one with a step that names the goal, or the one the goal names, as in "Project 2, step 4".
    func project(of item: QuantPlan.Item) -> QuantPlan.Project? {
        guard item.kind == .project, let projects = quant?.projects else { return nil }
        if let named = projects.first(where: { $0.steps.contains { $0.items.contains(item.id) } }) { return named }
        guard let number = item.title.firstMatch(of: /Project (\d+)/).flatMap({ Int($0.1) }) else { return nil }
        return projects.indices.contains(number - 1) ? projects[number - 1] : nil
    }

    // MARK: The parts of the plan

    /// A part of the plan on the way to its end.
    struct QuantLeg: Identifiable {
        enum Place { case past, now, next, later }
        let id: Int
        let phase: QuantPlan.Phase
        let place: Place
        let start: Date
        /// `nil`: it lies after the last week.
        let end: Date?
        /// The week a click opens: this one, or the first of another part.
        let week: Int
    }

    /// The parts as in the list of all weeks, and which one he is in. The first that has not begun is the next.
    var quantRoad: [QuantLeg] {
        guard let quant, let last = quant.weeks.last else { return [] }
        var parts = quantParts.compactMap { part in part.phase.map { (phase: $0, start: part.weeks[0].start, end: part.weeks.last?.end, week: part.weeks[0].id) } }
        if let later = quant.later { parts.append((later, cal.add(days: 1, to: last.end), nil, quant.weeks.count)) }
        let next = parts.firstIndex { $0.start > today }
        return parts.enumerated().map { index, part in
            let over = part.end.map { $0 < today } ?? false
            let place: QuantLeg.Place = over ? .past : part.start <= today ? .now : index == next ? .next : .later
            return QuantLeg(id: index, phase: part.phase, place: place, start: part.start, end: part.end, week: place == .now ? quantNow : part.week)
        }
    }

    // MARK: Dates

    struct QuantDate: Identifiable {
        let id: Int
        let title: String
        let date: Date
        let days: Int
    }

    /// The next three days the plan names.
    var quantDates: [QuantDate] {
        let days = quant?.weeks.flatMap(\.dates).compactMap { day in day.date.map { (day.text, $0) } } ?? []
        return days.filter { $0.1 >= today }.sorted { $0.1 < $1.1 }.prefix(3).enumerated().map { index, day in
            QuantDate(id: index, title: day.0, date: day.1, days: cal.days(from: today, to: day.1))
        }
    }

    // MARK: Progress

    func isDone(_ step: QuantPlan.Step) -> Bool { !step.items.isEmpty && step.items.allSatisfy(data.quantTicks.done.contains) }

    func progress(_ project: QuantPlan.Project) -> Progress { Progress(done: project.steps.filter(isDone).count, total: project.steps.count) }

    /// A bar per subject, without the extras. The projects count in steps and the algorithms in core ones: neither has a tick
    /// of its own, both follow from the weekly items.
    var quantBars: [(title: String, progress: Progress)] {
        guard let quant else { return [] }
        let items = quant.items.filter { ![.extra, .project, .algorithm].contains($0.kind) }
        var names = quant.subjects.map(\.name)
        for name in (items.filter { $0.kind != .apply } + items.filter { $0.kind == .apply }).compactMap(\.subject) where !names.contains(name) { names.append(name) }
        let bySubject = names.map { name in
            let own = items.filter { $0.subject == name }
            return (name, Progress(done: own.filter(isDone).count, total: own.count))
        }
        let written = Set(quant.items.filter(isDone).compactMap(\.algorithm)), core = quant.algorithms.filter(\.core)
        let steps = quant.projects.map(progress)
        let derived = [("Algorithms", Progress(done: core.filter { written.contains($0.id) }.count, total: core.count)),
                       ("Project steps", Progress(done: steps.map(\.done).reduce(0, +), total: steps.map(\.total).reduce(0, +)))]
        // His subjects first, then what follows from them, then the rest: the tests and, last, the applications.
        return (bySubject.prefix(quant.subjects.count) + derived + bySubject.dropFirst(quant.subjects.count)).filter { $0.1.total > 0 }
    }

    // MARK: Firms

    /// What the firms list is narrowed to. Empty: everything.
    struct FirmFilter: Equatable {
        enum Visa: Hashable { case any, free, needed }
        var place: String?
        var visa = Visa.any
        var fit = 0
    }

    func quantFirms(_ filter: FirmFilter) -> [QuantPlan.Firm] {
        quant?.firms.filter { firm in
            (filter.place.map(firm.places.contains) ?? true) && (filter.visa == .any || firm.isVisaFree(in: filter.place) == (filter.visa == .free)) && (firm.fit ?? 0) >= filter.fit
        } ?? []
    }

    /// The filter without what the plan no longer has. A place that is gone would hide every firm, and its menu would have no word.
    func valid(_ filter: FirmFilter) -> FirmFilter {
        var filter = filter
        let firms = quant?.firms ?? []
        if let place = filter.place, !firms.contains(where: { $0.places.contains(place) }) { filter.place = nil }
        if !firms.contains(where: { $0.fit == filter.fit }) { filter.fit = 0 }
        return filter
    }

    // MARK: The gauge

    /// The next day the plan works towards: a test, or else the next date it names.
    private var quantGoal: (title: String, date: Date)? {
        let tests = quant?.items.filter { $0.kind == .test }.compactMap { item in item.deadline.map { (item.title, $0) } } ?? []
        guard let next = tests.filter({ $0.1 >= today }).min(by: { $0.1 < $1.1 }) else { return quantDates.first.map { ($0.title, $0.date) } }
        // The plan's list of dates has the short name: "Test 1".
        let named = quant?.weeks.flatMap(\.dates).first { $0.date == next.1 }?.text
        return (named ?? next.0, next.1)
    }

    /// The plan's weeks as pieces of the scale, each lit by the share of it that is ticked, with the needle on today. The rim is this
    /// week's items, the long ticks are the days of the tests.
    var quantReading: GaugeReading? {
        guard let quant, let first = quant.weeks.first?.start, let last = quant.weeks.last else { return nil }
        let span = Double(max(1, cal.days(from: first, to: last.end) + 1)), gap = 0.0022
        func at(_ day: Date) -> Double { min(1, max(0, Double(cal.days(from: first, to: day)) / span)) }
        let arcs = quant.weeks.flatMap { week -> [GaugeReading.Arc] in
            let counted = week.items.filter { $0.kind != .extra }, done = counted.filter(isDone).count
            let start = at(week.start) + gap, end = at(cal.add(days: 1, to: week.end)) - gap
            guard start < end else { return [] }
            let lit = counted.isEmpty ? start : start + (end - start) * Double(done) / Double(counted.count)
            let days = "\(cal.shortDay(week.start)) to \(cal.shortDay(week.end))"
            let face = GaugeReading.Face(value: [.init(text: "Week", unit: true), .init(text: String(week.number))], title: week.theme ?? days, note: week.theme == nil ? nil : days)
            let pieces: [(name: String, from: Double, to: Double, tone: GaugeReading.Tone)] = [("done", start, lit, .bright), ("open", lit, end, .faint)]
            return pieces.filter { $0.from < $0.to }.map { .init(id: "quant.\(week.id).\($0.name)", start: $0.from, end: $0.to, tone: $0.tone, face: face, opens: .quantWeek(week.id)) }
        }
        // The name of a month stands at the week that starts nearest to its middle.
        var months: [Int: String] = [:]
        var month = cal.monthStart(first)
        while month <= last.end {
            let middle = cal.add(days: 14, to: month)
            if middle >= first, middle <= last.end, let week = quant.weeks.min(by: { abs(cal.days(from: $0.start, to: middle)) < abs(cal.days(from: $1.start, to: middle)) }) {
                months[week.id] = cal.format(month, "MMM")
            }
            month = cal.add(months: 1, to: month)
        }
        let tests = quant.items.filter { $0.kind == .test }.compactMap(\.deadline)
        let ticks = quant.weeks.map { GaugeReading.Tick(at: at($0.start), text: months[$0.id]) } + tests.map { GaugeReading.Tick(at: at($0), long: true) }
        let now = quantWeek(quantNow), items = now.map(quantItems) ?? []
        return GaugeReading(
            id: Tab.studying.id, face: quantFace(now), arcs: arcs, needle: min(1, at(today) + 0.5 / span), ticks: ticks,
            steps: items.isEmpty ? nil : Progress(done: items.filter(isDone).count, total: items.count),
            clock: cal.shortDay(today), foot: now.map { "week \($0.number) of \(last.number)" })
    }

    /// The days to the next test or date. With none ahead: the week, and after the last one that nothing is left.
    private func quantFace(_ week: QuantPlan.Week?) -> GaugeReading.Face {
        if let goal = quantGoal {
            let days = cal.days(from: today, to: goal.date)
            let value: [Figure.Part] = days == 0 ? [.init(text: "Today")] : [.init(text: String(days)), .init(text: days == 1 ? "day" : "days", unit: true)]
            return .init(value: value, title: days == 0 ? goal.title : "to \(goal.title)", note: cal.weekdayDay(goal.date))
        }
        guard let week else { return .init(value: [.init(text: "0"), .init(text: "weeks", unit: true)], title: "left in the plan") }
        return .init(value: [.init(text: "Week", unit: true), .init(text: String(week.number))], title: week.theme ?? "of the plan", note: "\(cal.shortDay(week.start)) to \(cal.shortDay(week.end))")
    }
}
