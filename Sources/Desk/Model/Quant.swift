import Foundation

/// How many hours he gives the plan in a week. It decides which items show and which hours count.
enum QuantSize: String, CaseIterable, Identifiable {
    /// 15 hours: only what has hours for a short week. 28: everything but the extras. 42: everything.
    case low, core, full
    var id: String { rawValue }
}

/// Jose's plan for quant and AI lab applications (`Career/Quant/quant-plan.json`). Desk only reads it.
/// Everything but an entry's id and name may be missing or of another kind. An entry without those is left out and
/// counted in `skipped`; the rest of the plan still shows.
struct QuantPlan: Equatable {
    /// The parts of a week, in the order he works through them.
    enum Group: String, CaseIterable, Identifiable {
        case study = "Study", code = "Code", build = "Build", apply = "Apply", test = "Test", extra = "Extra"
        var id: String { rawValue }
    }

    enum Kind: String {
        case study, coding, algorithm, project, apply, test, extra
        var group: Group {
            switch self {
            case .study: .study
            case .coding, .algorithm: .code
            case .project: .build
            case .apply: .apply
            case .test: .test
            case .extra: .extra
            }
        }
    }

    /// What to open for a step: a video, a PDF, a problem or a page on the web, or one of Desk's own tabs. On the web only `http` and
    /// `https`: anything else is not a link Desk opens.
    struct Link: Hashable {
        enum Kind: String { case video, pdf, problem, page }
        /// `note`: one of the plan's notes, by its name.
        enum Place: Hashable { case web(URL), tab(Tab), note(String) }
        let label: String
        let place: Place
        var kind = Kind.page
        var minutes: Int?

        var url: URL? { if case .web(let url) = place { url } else { nil } }
        /// What an opened link is remembered by.
        var key: String {
            switch place {
            case .web(let url): url.absoluteString
            case .tab(let tab): "tab:\(tab.rawValue)"
            case .note(let name): "note:\(name)"
            }
        }

        /// What an address is, where the plan does not say.
        static func kind(of url: URL) -> Kind {
            let address = url.absoluteString.lowercased()
            if address.contains("youtube.com/") || address.contains("youtu.be/") { return .video }
            return address.contains(".pdf") || address.contains("arxiv.org/pdf/") ? .pdf : .page
        }
    }

    /// A goal of a week.
    struct Item: Identifiable, Equatable {
        /// One thing to do for it, with what to open.
        struct Step: Equatable {
            let text: String
            var links: [Link] = []
        }

        let id: String
        let title: String
        var kind = Kind.study
        var subject: String?
        /// What the goal is about, when its steps do not say it.
        var about: String?
        /// In the order he does them, and never empty: a plan without steps has its description as the only one.
        var steps: [Step]
        var hours: Double?
        /// Its hours in a short week. 0, or none: it is skipped then.
        var lowHours: Double?
        var doneWhen: String?
        var deadline: Date?
        var algorithm: String?
        var algorithmTest: String?
        var links: [Link] { steps.flatMap(\.links) }

        /// What it is, in a word: the subject of what he studies, else its kind.
        var word: String {
            switch kind {
            case .study, .coding: subject ?? kind.group.rawValue
            case .algorithm: "Algorithm"
            case .project: "Project"
            case .apply: "Application"
            case .test: "Test"
            case .extra: ["Extra", subject].compactMap { $0 }.joined(separator: ", ")
            }
        }
    }

    /// A part of the plan: a few weeks with one aim. The last ones may lie after the last week.
    struct Phase: Equatable {
        let name: String
        var line: String?
        /// The numbers of its first and last week.
        var from: Int
        var to: Int
    }

    struct Day: Equatable {
        let text: String
        /// `nil`: "Mid-March: first offers" has no day.
        var date: Date?
    }

    struct Week: Identifiable, Equatable {
        /// Its place in the plan, from 0.
        let id: Int
        let number: Int
        let start: Date
        let end: Date
        var theme: String?
        var dates: [Day] = []
        var items: [Item] = []
    }

    struct Step: Identifiable, Equatable {
        let id: String
        let title: String
        var doneWhen: String?
        /// The weekly items that make it up. It has no tick of its own.
        var items: [String] = []
    }

    struct Project: Identifiable, Equatable {
        let id: String
        let name: String
        var dates: String?
        var pitch: String?
        var question: String?
        var cut: String?
        var steps: [Step] = []
        var links: [Link] = []
    }

    struct Test: Identifiable, Equatable {
        /// The letter of its column in the test log.
        let id: String
        let name: String
        var how: String?
        var link: Link?
        var march: String?
        var june: String?
        var ready: String?
    }

    struct Algorithm: Identifiable, Equatable {
        let id: String
        let name: String
        var core = false
    }

    struct Subject: Identifiable, Equatable {
        let name: String
        var know: [String] = []
        var id: String { name }
    }

    struct Firm: Identifiable, Equatable {
        let id: Int
        let name: String
        var wave: Int?
        var places: [String] = []
        var roles: String?
        var when: String?
        var visa: String?
        var fit: Int?
        var note: String?
        var link: URL?

        /// No visa needed in this place, or without one in at least one of its places: "None", "None in Zug, Paris".
        func isVisaFree(in place: String? = nil) -> Bool {
            guard let visa = visa?.lowercased(), visa.hasPrefix("none") else { return false }
            guard let place, visa.hasPrefix("none in ") else { return true }
            return visa.dropFirst(8).split(separator: ",").contains { $0.trimmingCharacters(in: .whitespaces) == place.lowercased() }
        }
        /// "No visa needed", "No visa in Zug, Paris", "Visa needed"; other words stay as they are.
        var visaText: String? {
            guard let visa else { return nil }
            if visa.lowercased() == "none" { return "No visa needed" }
            if isVisaFree() { return "No visa" + visa.dropFirst(4) }
            return visa.lowercased() == "needed" ? "Visa needed" : visa
        }
    }

    /// Two texts that belong together: what to do when someone says yes, a month of the autumn, the daily 15 minutes.
    struct Line: Identifiable, Equatable {
        let id: Int
        let title: String
        let text: String
    }

    struct Daily: Equatable {
        let text: String
        /// Its last day. `nil`: it always holds.
        var until: Date?
        var links: [Link] = []
    }

    var title: String?
    /// What all of it is for, in a line.
    var goal: String?
    /// The hours each size stands for, as the plan has them.
    var hours: [QuantSize: Int] = [.low: 15, .core: 28, .full: 42]
    var daily: [Daily] = []
    var dailyMinutes: Int?
    var weeks: [Week] = []
    var phases: [Phase] = []
    var autumn: [Line] = []
    var projects: [Project] = []
    var tests: [Test] = []
    var algorithms: [Algorithm] = []
    var subjects: [Subject] = []
    var firms: [Firm] = []
    var offers: [Line] = []
    /// Entries left out: no id, no name or no date to stand on, or an id that is taken.
    var skipped = 0

    var items: [Item] { weeks.flatMap(\.items) }
    /// What the plan calls the time after its last week.
    var later: Phase? { phases.first { $0.from > (weeks.last?.number ?? 0) } }
}

/// What he ticked and opened inside the goals: bookmarks of this Mac, kept with the app's preferences and never in the vault.
/// Only the goal itself has a tick in the progress note.
struct QuantMarks: Codable, Equatable {
    private var steps: Set<String> = []
    private var opened: Set<String> = []
    /// The goal he is on: the last one he worked on, or the one he chose.
    var goal: String?

    /// A step is known by its words and not by its place: the plan is revised under him, and a step put in or taken out before it
    /// must not hand its tick to another one.
    private static func key(_ step: Int, _ item: QuantPlan.Item) -> String {
        let text = item.steps[step].text, twins = item.steps[..<step].filter { $0.text == text }.count
        return "\(item.id)/\(text)" + (twins == 0 ? "" : "/\(twins + 1)")
    }
    private static func key(_ link: QuantPlan.Link, _ item: QuantPlan.Item) -> String { "\(item.id) \(link.key)" }

    func isDone(_ step: Int, of item: QuantPlan.Item) -> Bool { steps.contains(Self.key(step, item)) }
    func isOpened(_ link: QuantPlan.Link, of item: QuantPlan.Item) -> Bool { opened.contains(Self.key(link, item)) }
    /// The step he is at: the first without a tick. `nil`: all have one.
    func step(of item: QuantPlan.Item) -> Int? { item.steps.indices.first { !isDone($0, of: item) } }
    /// The first link of a step he has not opened yet.
    func next(_ step: Int, of item: QuantPlan.Item) -> QuantPlan.Link? { item.steps[step].links.first { !isOpened($0, of: item) } }

    mutating func set(_ step: Int, of item: QuantPlan.Item, done: Bool) {
        if done { steps.insert(Self.key(step, item)) } else { steps.remove(Self.key(step, item)) }
    }
    mutating func open(_ link: QuantPlan.Link, of item: QuantPlan.Item) { opened.insert(Self.key(link, item)) }
}

/// The ticks in `Quant progress.md`: one line per item, `- [ ] text ^id`. The only place they live.
struct QuantTicks: Equatable {
    var done: Set<String> = []
    /// How many lines end in each code. An item is ticked by the one line that ends in its id.
    var lines: [String: Int] = [:]

    /// Why a line cannot be ticked, in his words.
    enum Problem: Error, Equatable {
        case missing(String), repeated(String, Int), noBox(String)

        var message: String {
            let path = VaultData.quantProgressFile
            return switch self {
            case .missing(let code): "\(path) has no line that ends in ^\(code), so nothing was written."
            case .repeated(let code, let count): "\(path) has \(count) lines that end in ^\(code), so nothing was written. Keep one of them."
            case .noBox(let code): "The line that ends in ^\(code) in \(path) has no tick box, so nothing was written."
            }
        }
    }
}

/// A score in `Quant test log.md`: the last one of a test.
struct QuantScore: Equatable {
    let text: String
    var date: Date?
}

/// A note of the plan's folder as it stands in the vault. `text` is `nil` when it could not be read.
struct QuantNote: Equatable {
    let path: String
    var text: String?

    /// Its name, without the "Quant" most of them start with.
    var title: String {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return name.hasPrefix("Quant ") && name.count > 6 ? name.dropFirst(6).prefix(1).uppercased() + name.dropFirst(7) : name
    }
}

/// JSON of which any part may be missing or of another kind: every look into it gives something or nothing, never an error.
private struct Loose {
    let value: Any?

    subscript(_ key: String) -> Loose { Loose(value: (value as? [String: Any])?[key]) }
    var list: [Loose] { (value as? [Any])?.map(Loose.init) ?? [] }
    var text: String? {
        let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }
    var number: Double? { (value as? NSNumber)?.doubleValue }
    var whole: Int? { number.flatMap { Int(exactly: $0.rounded()) } }
    var flag: Bool { (value as? NSNumber)?.boolValue ?? false }
    var link: QuantPlan.Link? {
        if let tab = self["tab"].text.flatMap(Tab.init) { return .init(label: self["label"].text ?? tab.title, place: .tab(tab)) }
        if let note = self["note"].text { return .init(label: self["label"].text ?? note, place: .note(note)) }
        guard let url = Links.web(self["url"].text) else { return nil }
        return .init(
            label: self["label"].text ?? url.host() ?? "Open", place: .web(url), kind: self["kind"].text.flatMap(QuantPlan.Link.Kind.init) ?? QuantPlan.Link.kind(of: url),
            minutes: self["minutes"].whole.flatMap { $0 > 0 ? $0 : nil })
    }
    var links: [QuantPlan.Link] { self["links"].list.compactMap(\.link) }
}

extension Parse {
    struct Unreadable: Error, Equatable { let why: String }

    /// The plan, or what is wrong with the file and where.
    static func quantPlan(_ text: String, _ cal: DeskCalendar) -> Result<QuantPlan, Unreadable> {
        let root: Loose
        do {
            root = Loose(value: try JSONSerialization.jsonObject(with: Data(text.utf8)))
        } catch {
            let detail = (error as NSError).userInfo[NSDebugDescriptionErrorKey] as? String
            return .failure(.init(why: detail ?? "It is not valid JSON."))
        }
        guard root.value is [String: Any] else { return .failure(.init(why: "It does not hold a plan.")) }
        var plan = QuantPlan()
        plan.title = root["title"].text
        plan.goal = root["goal"].text

        /// Keeps what can be shown and counts the rest.
        func kept<Entry>(_ list: [Loose], _ make: (Loose, Int) -> Entry?) -> [Entry] {
            list.enumerated().compactMap { index, entry in
                let made = make(entry, index)
                if made == nil { plan.skipped += 1 }
                return made
            }
        }
        func day(_ raw: Loose) -> Date? { Parse.day(raw.text, cal).map(cal.startOfDay) }
        var ids: Set<String> = []
        func item(_ raw: Loose, _: Int) -> QuantPlan.Item? {
            // One tick cannot stand for two items, so of two with one id the first stays.
            guard let id = raw["id"].text, let title = raw["title"].text, ids.insert(id).inserted else { return nil }
            var steps = raw["steps"].list.compactMap { step -> QuantPlan.Item.Step? in
                let links = step.links
                return (step["do"].text ?? (links.isEmpty ? nil : "Open")).map { .init(text: $0, links: links) }
            }
            if steps.isEmpty { steps = [.init(text: raw["detail"].text ?? title)] }
            // Links of the goal as a whole are needed from its first step on.
            steps[0].links.insert(contentsOf: raw.links, at: 0)
            return .init(
                id: id, title: title, kind: raw["kind"].text.flatMap(QuantPlan.Kind.init) ?? .study, subject: raw["subject"].text,
                about: raw["about"].text, steps: steps, hours: raw["hours"].number, lowHours: raw["low_hours"].number, doneWhen: raw["done_when"].text, deadline: day(raw["deadline"]), algorithm: raw["algorithm_id"].text, algorithmTest: raw["algorithm_test"].text)
        }
        func line(_ raw: Loose, _ index: Int, _ title: String, _ text: String) -> QuantPlan.Line? {
            guard let title = raw[title].text, let text = raw[text].text else { return nil }
            return .init(id: index, title: title, text: text)
        }

        for (size, key) in [(QuantSize.low, "low"), (.core, "core"), (.full, "full")] {
            if let hours = root["hours"][key].whole { plan.hours[size] = hours }
        }
        plan.dailyMinutes = root["hours"]["daily_minutes"].whole
        plan.daily = root["daily"].list.compactMap { raw in raw["text"].text.map { .init(text: $0, until: day(raw["until"]), links: raw.links) } }
        let weeks: [(Loose, Date)] = kept(root["weeks"].list) { raw, _ in day(raw["start"]).map { (raw, $0) } }
        plan.weeks = weeks.sorted { $0.1 < $1.1 }.enumerated().map { index, week in
            let (raw, start) = week
            return .init(
                id: index, number: raw["number"].whole ?? index, start: start, end: day(raw["end"]) ?? cal.add(days: 6, to: start),
                theme: raw["theme"].text, dates: raw["dates"].list.compactMap { entry in entry["text"].text.map { .init(text: $0, date: day(entry["date"])) } },
                items: kept(raw["items"].list, item))
        }
        plan.autumn = kept(root["autumn"].list) { line($0, $1, "month", "text") }
        plan.phases = root["phases"].list.compactMap { raw in
            guard let name = raw["name"].text, let from = raw["weeks"].list.first?.whole else { return nil }
            return .init(name: name, line: raw["line"].text, from: from, to: raw["weeks"].list.last?.whole ?? from)
        }
        plan.offers = kept(root["offers"].list) { line($0, $1, "when", "do") }
        plan.projects = kept(root["projects"].list) { raw, _ in
            guard let id = raw["id"].text, let name = raw["name"].text ?? raw["title"].text else { return nil }
            return .init(
                id: id, name: name, dates: raw["dates"].text, pitch: raw["pitch"].text, question: raw["question"].text, cut: raw["kill_rule"].text,
                steps: kept(raw["steps"].list) { step, _ in
                    guard let id = step["id"].text, let title = step["title"].text else { return nil }
                    return .init(id: id, title: title, doneWhen: step["done_when"].text, items: step["items"].list.compactMap(\.text))
                },
                links: raw.links)
        }
        plan.tests = kept(root["tests"].list) { raw, _ in
            guard let id = raw["id"].text, let name = raw["name"].text else { return nil }
            return .init(id: id, name: name, how: raw["how"].text, link: raw["link"].link, march: raw["march"].text, june: raw["june"].text, ready: raw["ready"].text)
        }
        plan.algorithms = kept(root["algorithms"].list) { raw, _ in
            raw["id"].text.map { .init(id: $0, name: raw["name"].text ?? $0, core: raw["core"].flag) }
        }
        plan.subjects = kept(root["subjects"].list) { raw, _ in
            raw["name"].text.map { .init(name: $0, know: raw["know"].list.compactMap(\.text)) }
        }
        plan.firms = kept(root["firms"].list) { raw, index in
            guard let name = raw["firm"].text else { return nil }
            let places = raw["where"].text?.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let note = raw["note"].text
            return .init(
                id: index, name: name, wave: raw["wave"].whole, places: places ?? [], roles: raw["roles"].text, when: raw["when"].text,
                visa: raw["visa"].text, fit: raw["fit"].whole, note: note == "—" ? nil : note, link: Links.web(raw["link"].text))
        }
        return .success(plan)
    }

    // MARK: Ticks

    /// The code a line ends in: "… first draft ^w00-a" → "w00-a". It is a word of its own, so "^w01-a" is never found in "^w01-ab".
    static func lineCode(_ line: some StringProtocol) -> String? {
        guard let last = line.split(whereSeparator: \.isWhitespace).last, last.first == "^", last.count > 1 else { return nil }
        return String(last.dropFirst())
    }

    static func quantTicks(_ text: String) -> QuantTicks {
        var ticks = QuantTicks(), open: Set<String> = []
        for line in splitLines(text) {
            guard let code = lineCode(line) else { continue }
            ticks.lines[code, default: 0] += 1
            if checkbox(line)?.done == true { ticks.done.insert(code) } else { open.insert(code) }
        }
        // Of two lines with one code, neither speaks for the item.
        ticks.done.subtract(open)
        return ticks
    }

    /// The text with one box ticked or cleared: the one on the only line that ends in `^code`. Only the character inside that
    /// box changes, so line endings, spaces and everything around it stay byte for byte.
    static func settingTick(in text: String, code: String, done: Bool) -> Result<String, QuantTicks.Problem> {
        let found = text.utf8.split(separator: UInt8(ascii: "\n")).map(Substring.init).filter { lineCode($0) == code }
        guard let line = found.first else { return .failure(.missing(code)) }
        guard found.count == 1 else { return .failure(.repeated(code, found.count)) }
        guard let box = checkbox(String(line)), let open = line.utf8.firstIndex(of: UInt8(ascii: "[")) else { return .failure(.noBox(code)) }
        guard box.done != done else { return .success(text) }
        let mark = line.utf8.index(after: open)
        return .success(text[..<mark] + (done ? "x" : " ") + text[line.utf8.index(after: mark)...])
    }

    // MARK: Scores

    /// The last score of each test: the column that starts with the test's letter, the row with the latest date.
    static func quantScores(_ text: String, tests: [QuantPlan.Test], _ cal: DeskCalendar) -> [String: QuantScore] {
        // The log's first table. A later one, such as a list of mistakes, holds no scores.
        let lines = splitLines(text).map { $0.trimmingCharacters(in: .whitespaces) }.drop { !$0.hasPrefix("|") }
        let rows = table(lines.prefix { $0.hasPrefix("|") }.joined(separator: "\n"))
        // A row may leave out its last cells, so the columns are those of all rows.
        let columns = Set(rows.flatMap(\.keys)).sorted()
        var scores: [String: QuantScore] = [:]
        for test in tests {
            guard let column = columns.first(where: { $0 == test.id || $0.hasPrefix(test.id + " ") }) else { continue }
            for row in rows {
                guard let score = row[column], !["", "—", "-"].contains(score) else { continue }
                let date = looseDate(row["Date"] ?? "", cal)?.date
                // Rows without a day keep the order of the file.
                if let known = scores[test.id]?.date, let date, date < known { continue }
                scores[test.id] = QuantScore(text: score, date: date)
            }
        }
        return scores
    }
}
