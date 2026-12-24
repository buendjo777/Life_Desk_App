import XCTest
@testable import Desk

/// The quant plan on Studying: reading a file of which any part may be missing, the tick that changes one character, the three
/// sizes of a week, what follows from the ticks, and who leads the page.
@MainActor
final class QuantTests: XCTestCase {
    private let cal = DeskCalendar(timeZone: "Europe/Madrid")
    /// Wednesday 11 November 2026: week 2 of the demo's plan, sixteen days before its exam.
    private lazy var data = VaultData.load(VaultReader(root: DemoVault.url))
    private lazy var note = VaultReader(root: DemoVault.url).text(VaultData.quantProgressFile) ?? ""
    private let afterTheExam = "2026-12-01T08:12:00+01:00"

    private func derived(_ size: QuantSize = .core, on day: String? = nil, note: String? = nil) -> Derived {
        var data = data
        if let note { data.quantTicks = Parse.quantTicks(note) }
        return Derived(data: data, now: Parse.day(day ?? data.settings.demoToday, cal)!, quantSize: size)
    }

    private func ticked(_ note: String, _ codes: [String]) throws -> String {
        try codes.reduce(note) { try Parse.settingTick(in: $0, code: $1, done: true).get() }
    }

    private func plan(_ json: String) throws -> QuantPlan { try Parse.quantPlan(json, cal).get() }

    // MARK: Reading the plan

    func testTheDemoPlanReadsWhole() throws {
        let plan = try XCTUnwrap(data.quant)
        XCTAssertEqual(plan.weeks.count, 14)
        XCTAssertEqual(plan.items.count, 56)
        XCTAssertEqual(Set(plan.items.map(\.id)).count, 56)
        XCTAssertEqual(plan.skipped, 0)
        XCTAssertEqual(plan.hours, [.low: 9, .core: 14, .full: 18])
        XCTAssertEqual(plan.dailyMinutes, 15)
        XCTAssertEqual(plan.later?.name, "Interviews, then a decision", "the phase after the last week")
        XCTAssertEqual([plan.projects.count, plan.tests.count, plan.algorithms.count, plan.subjects.count, plan.firms.count, plan.offers.count, plan.autumn.count, plan.daily.count], [2, 4, 6, 4, 8, 3, 2, 2])
        XCTAssertNil(data.issues[VaultData.quantPlanFile])
        XCTAssertEqual(derived().quantProblems, [])
        let item = try XCTUnwrap(plan.items.first { $0.id == "w02-e" })
        XCTAssertEqual(item.kind, .apply)
        XCTAssertEqual(item.deadline.map(cal.isoDay), "2026-11-13")
        XCTAssertEqual(item.steps.map(\.text), ["Read what they ask for", "Write one page and the two short answers", "Send the form"])
        XCTAssertEqual(item.links.map(\.label), ["Hollow Oak, interns", "The form"])
        XCTAssertEqual(item.steps.map(\.links.count), [1, 0, 1])
        XCTAssertEqual(plan.items.first { $0.id == "w00-c" }?.algorithmTest, "Finds the first and the last place of a value that repeats.")
    }

    /// Every field but the id and the name may be missing or of another kind.
    func testAPlanWithHolesStillReads() throws {
        let plan = try plan("""
        {"weeks": [
          {"start": "2026-11-16", "items": [
            {"id": "a", "title": "Only a name"},
            {"id": "b", "title": "Odd types", "kind": "dance", "hours": "two", "low_hours": null, "links": "none", "deadline": "soon", "detail": 7, "done_when": ""},
            {"id": "c", "title": "Links", "links": [{"label": "Safe", "url": "https://example.com/a"}, {"label": "Not", "url": "javascript:alert(1)"}, {"label": "File", "url": "file:///etc/hosts"}, {"url": "http://example.com/b"}, {"label": "None"}]},
            {"title": "No id"}, {"id": "d"}, "text", null
          ]},
          {"start": "2026-11-09", "number": 1, "end": "2026-11-15"},
          {"theme": "No start"}
        ], "daily": 1.5, "hours": {"core": "28"}, "projects": {"id": "x"}, "tests": [{"id": "A"}, {"id": "B", "name": "Kept"}],
         "firms": [{"firm": "Alone"}, {"where": "Nowhere"}], "subjects": [{"name": "S"}], "offers": null, "autumn": [{"month": "May"}], "algorithms": [{"id": "x"}]}
        """)
        XCTAssertEqual(plan.weeks.map(\.start).map(cal.isoDay), ["2026-11-09", "2026-11-16"], "in the order of the days")
        XCTAssertEqual(plan.weeks[1].end, cal.add(days: 6, to: plan.weeks[1].start), "a week without an end lasts seven days")
        XCTAssertEqual(plan.weeks[1].number, 1)
        XCTAssertNil(plan.later)
        XCTAssertNil(plan.dailyMinutes)
        XCTAssertEqual(plan.items.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(plan.items[1], .init(id: "b", title: "Odd types", steps: [.init(text: "Odd types")]), "without steps and without a text, the name is what there is to do")
        XCTAssertEqual(plan.items[2].links.map(\.label), ["Safe", "example.com"], "only web links, and one without a name says where it goes")
        XCTAssertEqual(plan.skipped, 8, "four items, a week, a test, a firm and a month")
        XCTAssertEqual(plan.daily, [], "a number of hours is no text")
        XCTAssertEqual(plan.hours, [.low: 15, .core: 28, .full: 42])
        XCTAssertEqual(plan.projects, [])
        XCTAssertEqual(plan.tests.map(\.name), ["Kept"])
        XCTAssertEqual(plan.firms.map(\.name), ["Alone"])
        XCTAssertEqual(plan.algorithms, [.init(id: "x", name: "x")])
        // One tick cannot stand for two items: the first stays, the other is counted.
        let twice = try self.plan("""
        {"weeks": [{"start": "2026-11-09", "items": [{"id": "a", "title": "One"}, {"id": "a", "title": "Two"}, {"id": "b", "title": "Three"}]}]}
        """)
        XCTAssertEqual(twice.items.map(\.title), ["One", "Three"])
        XCTAssertEqual(twice.skipped, 1)
        XCTAssertEqual(try self.plan("{}"), QuantPlan())
        XCTAssertThrowsError(try self.plan("[]"))
        // Nothing of it makes the page fail.
        var data = VaultData()
        data.quant = plan
        for size in QuantSize.allCases {
            for day in ["2026-01-01", "2026-11-12", "2026-11-20", "2027-06-01"] {
                let d = Derived(data: data, now: Parse.day(day, cal)!, quantSize: size)
                _ = (d.quantSummary(), d.quantBars.count, d.quantDates.count, d.quantLeft.count, d.reading(for: .studying)?.arcs.count, d.quantProblems.count, d.quantFirms(.init()).count)
            }
        }
    }

    /// The steps of a goal with what to open for each: a page, a PDF, a video, a problem, or a tab of Desk.
    func testTheStepsOfAGoal() throws {
        let plan = try plan("""
        {"weeks": [{"start": "2026-11-09", "items": [
          {"id": "a", "title": "Steps", "detail": "Not said when there are steps", "about": "Why", "steps": [
            {"do": "Watch", "links": [{"label": "One", "url": "https://www.youtube.com/watch?v=x", "minutes": 46}, {"label": "Two", "url": "https://youtu.be/y", "minutes": 0}, {"label": "Bad", "url": "file:///x"}]},
            {"do": "Read", "links": [{"label": "Paper", "url": "https://example.com/a.PDF?x=1"}, {"label": "Arxiv", "url": "https://arxiv.org/pdf/1706.03762"}, {"label": "Drive", "url": "https://example.com/file", "kind": "pdf"}, {"label": "Odd", "url": "https://example.com/b", "kind": "dance"}]},
            {"do": "Solve", "links": [{"label": "Sum", "url": "https://example.com/c", "kind": "problem"}]},
            {"do": "Apply", "links": [{"label": "Where", "tab": "internships"}, {"tab": "uni"}, {"label": "Nowhere", "tab": "nowhere"}]},
            {"links": [{"label": "Only a link", "url": "https://example.com/d"}]}, {"do": ""}, "text", null]},
          {"id": "b", "title": "A text", "detail": "What to do", "links": [{"label": "L", "url": "https://example.com/e"}]},
          {"id": "c", "title": "Both", "links": [{"label": "First", "url": "https://example.com/f"}], "steps": [{"do": "Go", "links": [{"label": "Second", "url": "https://example.com/g"}]}]}
        ]}], "phases": [{"name": "One", "weeks": [0, 0], "line": "Slowly"}, {"name": "Odd"}, {"weeks": [1, 2]}, {"name": "After", "weeks": [1]}],
         "daily": [{"text": "Sums", "links": [{"label": "Game", "url": "https://example.com/h"}]}]}
        """)
        let (a, b, c) = (plan.items[0], plan.items[1], plan.items[2])
        XCTAssertEqual(a.about, "Why")
        XCTAssertEqual(a.steps.map(\.text), ["Watch", "Read", "Solve", "Apply", "Open"])
        XCTAssertEqual(a.steps[0].links.map(\.kind), [.video, .video], "a file is no link Desk opens")
        XCTAssertEqual(a.steps[0].links.map(\.minutes), [46, nil])
        XCTAssertEqual(a.steps[1].links.map(\.kind), [.pdf, .pdf, .pdf, .page], "by the address where the plan does not say it, or says a word that is none")
        XCTAssertEqual(a.steps[2].links.map(\.kind), [.problem])
        XCTAssertEqual(a.steps[3].links.map(\.place), [.tab(.internships), .tab(.uni)])
        XCTAssertEqual(a.steps[3].links.map(\.label), ["Where", Tab.uni.title])
        XCTAssertEqual(a.steps[3].links.map(\.url), [nil, nil])
        XCTAssertEqual(b.steps, [.init(text: "What to do", links: b.links)], "an older plan has its text as the only step")
        XCTAssertEqual(b.links.map(\.label), ["L"])
        XCTAssertEqual(c.steps.map { $0.links.map(\.label) }, [["First", "Second"]], "links of the whole goal are there from its first step on")
        XCTAssertEqual(plan.phases, [.init(name: "One", line: "Slowly", from: 0, to: 0), .init(name: "After", from: 1, to: 1)])
        XCTAssertEqual(plan.later?.name, "After")
        XCTAssertEqual(plan.daily.first?.links.map(\.label), ["Game"])
        XCTAssertEqual(plan.skipped, 0)
        // What a link says beside its name.
        XCTAssertEqual(a.links.map(\.fact), ["46 min", "video", "PDF", "PDF", "PDF", "example.com", "example.com", "in Desk", "in Desk", "example.com"])
    }

    /// The weeks stand under the parts of the plan. A week that none of them names has no title.
    func testTheWeeksByTheirParts() throws {
        XCTAssertEqual(derived().quantParts.map { "\($0.phase?.name ?? "—") \($0.weeks.map(\.number))" }, ["The base [0, 1, 2, 3, 4]", "Speed [5, 6, 7, 8]", "Ready [9, 10, 11, 12, 13]"])
        var data = data
        data.quant?.phases = [.init(name: "Late", from: 12, to: 40), .init(name: "Turned round", from: 3, to: 1)]
        let parts = Derived(data: data, now: Date()).quantParts
        XCTAssertEqual(parts.map(\.phase?.name), [nil, "Turned round", nil, "Late"])
        XCTAssertEqual(parts.flatMap(\.weeks).count, 14, "none is lost")
        XCTAssertEqual(Derived(data: VaultData(), now: Date()).quantParts.count, 0)
    }

    /// A file that is missing or broken says which one and why. A vault without the plan says nothing.
    func testABrokenOrMissingFileSaysWhich() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("desk-quant-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent(VaultData.quantFolder), withIntermediateDirectories: true)
        func load() -> Derived { Derived(data: VaultData.load(VaultReader(root: folder)), now: Parse.day("2026-11-11", cal)!) }
        func write(_ text: String, _ path: String) throws { try text.write(to: folder.appendingPathComponent(path), atomically: true, encoding: .utf8) }

        XCTAssertEqual(load().quantProblems, [])
        XCTAssertFalse(load().shows(SectionID.quantWeek))
        XCTAssertNotNil(load().emptyState(for: .studying))

        try write("- [ ] One ^a\n", VaultData.quantProgressFile)
        XCTAssertEqual(load().quantProblems, ["Career/Quant/quant-plan.json is missing.", "Career/Quant/Quant test log.md is missing."])
        XCTAssertNil(load().emptyState(for: .studying), "the page says what is wrong")
        XCTAssertTrue(load().shows(SectionID.quantWeek))

        try write("| Date |\n", VaultData.quantLogFile)
        try write("{\"weeks\": [", VaultData.quantPlanFile)
        let problem = try XCTUnwrap(load().quantProblems.first)
        XCTAssertTrue(problem.hasPrefix("Career/Quant/quant-plan.json could not be read. "), problem)
        XCTAssertGreaterThan(problem.count, 60, "and why: \(problem)")
        XCTAssertNil(load().reading(for: .studying))

        try write("{\"weeks\": [{\"start\": \"2026-11-09\", \"items\": [{\"id\": \"a\", \"title\": \"One\"}, {\"id\": \"b\", \"title\": \"Two\"}, {\"title\": \"Three\"}]}]}", VaultData.quantPlanFile)
        try write("- [ ] One ^a\n- [x] One again ^a\n", VaultData.quantProgressFile)
        XCTAssertEqual(load().quantProblems, [
            "1 in Career/Quant/quant-plan.json left out: no id, name or start date, or an id used twice.",
            "1 item without a line in Career/Quant/Quant progress.md, so Desk cannot tick it.",
            "1 item with two lines or more in Career/Quant/Quant progress.md, so Desk cannot tick it.",
        ])
        XCTAssertFalse(load().isDone(.init(id: "a", title: "One", steps: [])), "of two lines for one item neither counts")
    }

    // MARK: The ticks

    func testEveryItemHasItsLine() throws {
        let ids = try XCTUnwrap(data.quant).items.map(\.id)
        XCTAssertEqual(ids.map { data.quantTicks.lines[$0] ?? 0 }, ids.map { _ in 1 })
        XCTAssertEqual(data.quantTicks.lines.count, ids.count, "and there is no line for something else")
        XCTAssertEqual(data.quantTicks.done, ["w00-a", "w00-b", "w00-c", "w00-d", "w01-a", "w01-c", "w01-d", "w01-e", "w02-a", "w02-c"])
    }

    func testACodeIsAWordAtTheEndOfItsLine() {
        XCTAssertEqual(Parse.lineCode("- [ ] Text ^w01-a"), "w01-a")
        XCTAssertEqual(Parse.lineCode("- [ ] Text ^w01-a  \r"), "w01-a")
        XCTAssertEqual(Parse.lineCode("- [ ] Text ^w01-ab"), "w01-ab")
        XCTAssertNil(Parse.lineCode("- [ ] Text ^w01-a and more"))
        XCTAssertNil(Parse.lineCode("- [ ] Text^w01-a"))
        XCTAssertNil(Parse.lineCode("- [ ] Text ^"))
        XCTAssertNil(Parse.lineCode("  "))
        // "^w01-a" is not the line of "^w01-ab".
        let ticks = Parse.quantTicks("- [x] One ^w01-ab\n- [ ] Two ^w01-a\n")
        XCTAssertEqual(ticks.done, ["w01-ab"])
    }

    /// The heart of it: whatever the item and the state, one byte of the note changes and it is the one inside that box.
    func testATickChangesExactlyOneCharacter() throws {
        let ids = try XCTUnwrap(data.quant).items.map(\.id), before = Array(note.utf8)
        for id in ids {
            let done = data.quantTicks.done.contains(id)
            let changed = try Parse.settingTick(in: note, code: id, done: !done).get(), after = Array(changed.utf8)
            XCTAssertEqual(after.count, before.count, id)
            let places = zip(before, after).enumerated().filter { $0.element.0 != $0.element.1 }.map(\.offset)
            XCTAssertEqual(places.count, 1, id)
            let place = try XCTUnwrap(places.first)
            XCTAssertEqual([before[place], after[place]], done ? [UInt8(ascii: "x"), UInt8(ascii: " ")] : [UInt8(ascii: " "), UInt8(ascii: "x")], id)
            XCTAssertEqual([before[place - 1], before[place + 1]], [UInt8(ascii: "["), UInt8(ascii: "]")], id)
            // It is the box of that line, and back again is the note as it was.
            XCTAssertEqual(Parse.quantTicks(changed).done, data.quantTicks.done.symmetricDifference([id]), id)
            XCTAssertEqual(try Parse.settingTick(in: changed, code: id, done: done).get(), note, id)
            XCTAssertEqual(try Parse.settingTick(in: note, code: id, done: done).get(), note, "a state it already has changes nothing")
        }
    }

    /// Line endings, tabs, spaces at the end, accents, emoji and a last line without an end all stay as they are.
    func testATickKeepsEveryOtherByte() throws {
        let odd = "# Año 1\r\n\r\n* [ ]  Café [x] and [ ] e\u{301} 👩‍🚀 ^a \t\r\n\t- [X] Dónde ^b\r\n- [ ] última ^c"
        let a = try Parse.settingTick(in: odd, code: "a", done: true).get()
        XCTAssertEqual(Array(a.utf8), Array(odd.replacingOccurrences(of: "* [ ]", with: "* [x]").utf8))
        let b = try Parse.settingTick(in: odd, code: "b", done: false).get()
        XCTAssertEqual(Array(b.utf8), Array(odd.replacingOccurrences(of: "- [X]", with: "- [ ]").utf8))
        let c = try Parse.settingTick(in: odd, code: "c", done: true).get()
        XCTAssertEqual(Array(c.utf8), Array(odd.replacingOccurrences(of: "- [ ] ú", with: "- [x] ú").utf8))
    }

    func testATickNeedsExactlyOneLineWithABox() {
        let text = "- [ ] One ^a\n- [ ] Twice ^b\n- [x] Twice ^b\nNo box ^c\n[ ] No bullet ^d\n"
        func problem(_ code: String) -> QuantTicks.Problem? {
            if case .failure(let problem) = Parse.settingTick(in: text, code: code, done: true) { problem } else { nil }
        }
        XCTAssertNil(problem("a"))
        XCTAssertEqual(problem("b"), .repeated("b", 2))
        XCTAssertEqual(problem("c"), .noBox("c"))
        XCTAssertEqual(problem("d"), .noBox("d"))
        XCTAssertEqual(problem("e"), .missing("e"))
        XCTAssertEqual(problem(""), .missing(""))
        for code in ["b", "c", "e"] { XCTAssertTrue(problem(code)?.message.contains("Career/Quant/Quant progress.md") == true) }
    }

    /// In Demo a tick shows at once and stays in memory. One that cannot be written says why.
    func testADemoTickStaysInMemory() throws {
        let store = Store(), files = [VaultData.quantProgressFile, VaultData.quantPlanFile, VaultData.quantLogFile].map(DemoVault.url.appendingPathComponent)
        let before = try files.map { try Data(contentsOf: $0) }
        let item = try XCTUnwrap(store.d.quant?.items.first { $0.id == "w02-b" })
        XCTAssertFalse(store.d.isDone(item))
        XCTAssertTrue(store.setQuant(item, done: true))
        XCTAssertTrue(store.d.isDone(item))
        XCTAssertTrue(store.setQuant(item, done: true), "asked twice, it is still ticked")
        XCTAssertTrue(store.d.isDone(item))
        XCTAssertTrue(store.setQuant(item, done: false))
        XCTAssertFalse(store.d.isDone(item))
        XCTAssertNil(store.banner)
        XCTAssertFalse(store.setQuant(.init(id: "w99-z", title: "Unknown", steps: []), done: true))
        XCTAssertEqual(store.banner, "Career/Quant/Quant progress.md has no line that ends in ^w99-z, so nothing was written.")
        XCTAssertEqual(try files.map { try Data(contentsOf: $0) }, before)
    }

    func testOnlyTheProgressNoteIsWritable() {
        for path in [VaultData.quantPlanFile, VaultData.quantLogFile, "Career/Quant/Quant plan.md", "Career/Quant/Quant progress.md.bak", "Career/Quant/../Quant progress.md", "career/quant/Quant plan.md"] {
            XCTAssertFalse(VaultWriter.isWritable(path, studyFile: nil), path)
        }
        XCTAssertTrue(VaultWriter.isWritable(VaultData.quantProgressFile, studyFile: nil))
        XCTAssertTrue(VaultWriter.isCommitted(VaultData.quantProgressFile))
    }

    // MARK: The week

    func testTheThreeSizesOfAWeek() throws {
        func week(_ size: QuantSize) throws -> [String] {
            let d = derived(size), week = try XCTUnwrap(d.quantWeek(d.quantNow))
            return d.quantItems(week).map { "\($0.id) \(d.hours($0) ?? 0)" }
        }
        XCTAssertEqual(try week(.full), ["w02-a 4.0", "w02-b 3.0", "w02-c 1.5", "w02-d 4.0", "w02-e 2.0", "w02-f 1.5"], "42: everything, the extra last")
        XCTAssertEqual(try week(.core), ["w02-a 4.0", "w02-b 3.0", "w02-c 1.5", "w02-d 4.0", "w02-e 2.0"], "28: no extra")
        XCTAssertEqual(try week(.low), ["w02-a 3.0", "w02-b 2.0", "w02-d 3.0", "w02-e 2.0"], "15: only what has hours for a short week, with those hours")
        XCTAssertEqual(derived(.full).quantSummary().map(\.text).joined(), "Quant this week: Expectation, and the first form. 2 of 6 done, 10 h 30 to go.")
        XCTAssertEqual(derived(.core).quantSummary().map(\.text).joined(), "Quant this week: Expectation, and the first form. 2 of 5 done, 9 h to go.")
        XCTAssertEqual(derived(.low).quantSummary(alone: true).map(\.text).joined(), "This week: Expectation, and the first form. 1 of 4 done, 7 h to go.")
        XCTAssertEqual(derived(note: try ticked(note, ["w02-b", "w02-d", "w02-e"])).quantSummary().map(\.text).joined(), "Quant: this week is done.")
    }

    /// The sentence under the title says what the week is about. A theme may end its own sentence, or be missing.
    func testTheSentenceOfTheWeek() throws {
        func said(_ theme: String) throws -> String {
            var data = data
            data.quant = try plan("""
            {"weeks": [{"start": "2026-11-09", "end": "2026-11-15", \(theme) "items": [{"id": "a", "title": "One", "hours": 2}, {"id": "b", "title": "Two"}]}]}
            """)
            return Derived(data: data, now: Parse.day("2026-11-11", cal)!).quantSummary().map(\.text).joined()
        }
        XCTAssertEqual(try said("\"theme\": \"Trees\","), "Quant this week: Trees. 0 of 2 done, 2 h to go.")
        XCTAssertEqual(try said("\"theme\": \"Does it hold?\","), "Quant this week: Does it hold? 0 of 2 done, 2 h to go.")
        XCTAssertEqual(try said("\"theme\": \"Trees. Then rest.\","), "Quant this week: Trees. Then rest. 0 of 2 done, 2 h to go.")
        XCTAssertEqual(try said(""), "Quant this week: 0 of 2 done, 2 h to go.")
    }

    /// What stands under the next step: what the goal is about, how long it takes and until when.
    func testTheContextOfAGoal() throws {
        let d = derived(on: afterTheExam), form = try XCTUnwrap(d.quantItem("w05-d")), chart = try XCTUnwrap(d.quantItem("w04-d")), theory = try XCTUnwrap(d.quantItem("w05-a"))
        XCTAssertEqual(d.about(form), form.about)
        XCTAssertNil(chart.about)
        XCTAssertEqual(d.about(chart), d.quant?.projects.first?.pitch, "a project's goal is about its project")
        XCTAssertNil(d.about(theory))
        // A goal that no step names says itself which project it belongs to.
        var data = data
        data.quant = try plan("""
        {"weeks": [{"start": "2026-11-09", "items": [{"id": "a", "title": "Project 2, step 1: read", "kind": "project"}, {"id": "b", "title": "Project 9: none", "kind": "project"},
                                                     {"id": "c", "title": "Read about Project 2", "kind": "study"}, {"id": "e", "title": "Tidy up", "kind": "project"}]}],
         "projects": [{"id": "p", "name": "One", "pitch": "The first."}, {"id": "q", "name": "Two", "pitch": "The second."}]}
        """)
        let other = Derived(data: data, now: Parse.day("2026-11-11", cal)!)
        XCTAssertEqual(try ["a", "b", "c", "e"].map { other.about(try XCTUnwrap(other.quantItem($0))) }, ["The second.", nil, nil, nil])
        XCTAssertNil(other.timing(try XCTUnwrap(other.quantItem("a"))))
        func timing(_ day: String, _ note: String? = nil) -> String? { derived(on: day, note: note).timing(form) }
        XCTAssertEqual(timing("2026-12-01"), "2 h 30, due 4 Dec, in 3 days")
        XCTAssertEqual(timing("2026-12-03"), "2 h 30, due 4 Dec, in 1 day")
        XCTAssertEqual(timing("2026-12-04"), "2 h 30, due 4 Dec, today")
        XCTAssertEqual(timing("2026-12-05"), "2 h 30, was due 4 Dec")
        XCTAssertEqual(timing("2026-12-01", try ticked(note, ["w05-d"])), "2 h 30, due 4 Dec")
        XCTAssertEqual(d.timing(theory), "4 h")
    }

    /// The parts of the plan: behind him, now, next and later. A click opens the week he is in, or the first of another part.
    func testTheParts() throws {
        func road(_ day: String) -> [Derived.QuantLeg] { derived(on: day).quantRoad }
        func places(_ day: String) -> [Derived.QuantLeg.Place] { road(day).map(\.place) }
        XCTAssertEqual(road("2026-12-16").map(\.phase.name), ["The base", "Speed", "Ready", "Interviews, then a decision"])
        XCTAssertEqual(road("2026-12-16").map { cal.isoDay($0.start) }, ["2026-10-26", "2026-11-30", "2026-12-28", "2027-02-01"], "the last begins when the weeks are over")
        XCTAssertEqual(road("2026-12-16").map { $0.end.map(cal.isoDay) }, ["2026-11-29", "2026-12-27", "2027-01-31", nil])
        XCTAssertEqual(road("2026-12-16").map(\.week), [0, 7, 9, 14])
        XCTAssertEqual(places("2026-10-01"), [.next, .later, .later, .later])
        XCTAssertEqual(places("2026-11-29"), [.now, .next, .later, .later], "its last day")
        XCTAssertEqual(places("2026-11-30"), [.past, .now, .next, .later])
        XCTAssertEqual(places("2027-01-31"), [.past, .past, .now, .next])
        XCTAssertEqual(places("2027-02-10"), [.past, .past, .past, .now])
        XCTAssertEqual(road("2027-02-10").last?.week, 14)
        XCTAssertEqual(data.quant?.goal, "One summer internship, decided by the end of March")
        // A plan without parts has no such block.
        data.quant?.phases = []
        XCTAssertEqual(road("2026-12-16").count, 0)
        XCTAssertFalse(derived().shows("quant.road"))
    }

    /// The choice is an app preference, and turning to another size keeps it.
    func testTheSizeIsRemembered() throws {
        let name = "desk-quant-\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = Preferences(defaults: defaults)
        prefs.wantsLive = false
        let store = Store(prefs: prefs)
        XCTAssertEqual(store.d.quantSize, .core)
        store.setQuantSize(.low)
        XCTAssertEqual(store.d.quantSize, .low)
        store.reload()
        XCTAssertEqual(store.d.quantSize, .low)
        XCTAssertEqual(Preferences(defaults: defaults).quantSize, .low)
        // So is what he opened or closed.
        XCTAssertEqual(Preferences(defaults: defaults).quantFolds, [:])
        store.prefs.quantFolds["wave 1"] = false
        XCTAssertEqual(Preferences(defaults: defaults).quantFolds, ["wave 1": false])
        store.quantFolds["wave 2"] = true
        XCTAssertEqual(store.quantFolds, ["wave 2": true])
        XCTAssertEqual(Preferences(defaults: defaults).quantFolds, ["wave 1": false], "what he opens in Demo is not kept")
        defaults.set("huge", forKey: "quantSize")
        XCTAssertEqual(Preferences(defaults: defaults).quantSize, .core)
    }

    func testWhichWeekIsNowAndWhatStandsOpen() throws {
        XCTAssertEqual(["2026-01-01", "2026-10-26", "2026-11-01", "2026-11-02", "2027-01-31", "2027-02-01", "2028-01-01"].map { derived(on: $0).quantNow }, [0, 0, 0, 1, 13, 14, 14])
        XCTAssertNil(derived().quantWeek(14))
        XCTAssertNil(derived().quantWeek(-1))
        XCTAssertEqual(derived(on: "2027-02-01").quantSummary().map(\.text).joined(), "Quant: the 14 weeks are over.")
        // The nearest deadline stands open, else the first one that is not ticked.
        let d = derived(), week = try XCTUnwrap(d.quantWeek(2))
        XCTAssertEqual(d.quantNext(week)?.id, "w02-e")
        XCTAssertEqual(derived(note: try ticked(note, ["w02-e"])).quantNext(week)?.id, "w02-b")
        XCTAssertNil(derived(note: try ticked(note, ["w02-b", "w02-d", "w02-e"])).quantNext(week))
        // The daily minutes are those of the day, and in another week those of its first day.
        XCTAssertEqual(d.quantDaily(week)?.text, "Ten flash cards, then redo one mistake from yesterday")
        XCTAssertEqual(d.quantDaily(try XCTUnwrap(d.quantWeek(9)))?.text, "Read one page aloud, then ten flash cards")
        XCTAssertEqual(d.quantDaily(week)?.links.map(\.label), ["Flash cards"])
        XCTAssertEqual(Derived.hoursWords(2.5), "2 h 30")
        XCTAssertEqual(Derived.hoursWords(4), "4 h")
        XCTAssertEqual(Derived.hoursWords(0.75), "45 min")
        XCTAssertEqual(Derived.hoursWords(0), "0 h")
    }

    /// The goal he is on: the one he last worked on until it is done, in whatever week, or else what the week asks for first.
    func testTheGoalOfNow() throws {
        let store = Store(demoDay: afterTheExam)
        var opened: [String] = []
        store.hand = { opened.append($0.absoluteString) }
        func item(_ id: String) throws -> QuantPlan.Item { try XCTUnwrap(store.d.quantItem(id)) }
        XCTAssertEqual(store.quantGoal?.id, "w05-d", "the nearest deadline")
        // A step or a link of another goal of this week, and he is on that one.
        store.setQuantStep(0, of: try item("w05-a"), done: true)
        XCTAssertEqual(store.quantGoal?.id, "w05-a")
        XCTAssertEqual(store.quantMarks.step(of: try item("w05-a")), 1)
        store.openQuant(try XCTUnwrap(item("w05-c").steps[0].links.first), of: try item("w05-c"))
        XCTAssertEqual(store.quantGoal?.id, "w05-c")
        XCTAssertEqual(opened, ["https://example.com/demo/quant/lecture-19"])
        // One that is done is only looked up again, also when its tick is taken back later.
        let done = try item("w01-c")
        XCTAssertTrue(store.d.isDone(done))
        store.openQuant(try XCTUnwrap(done.steps.flatMap(\.links).first), of: done)
        store.setQuantStep(0, of: done, done: true)
        store.setQuant(done, done: false)
        XCTAssertEqual(store.quantGoal?.id, "w05-c")
        store.setQuant(done, done: true)
        opened = Array(opened.prefix(1))
        // Something left behind counts too. A look into a week to come does not move him.
        store.setQuantStep(0, of: try item("w01-b"), done: true)
        XCTAssertEqual(store.quantGoal?.id, "w01-b")
        store.setQuant(try item("w01-b"), done: true)
        store.setQuantStep(0, of: try item("w09-b"), done: true)
        XCTAssertEqual(store.quantGoal?.id, "w05-d")
        // Unless he says so.
        store.workOn(try item("w09-b"))
        XCTAssertEqual(store.quantGoal?.id, "w09-b")
        XCTAssertTrue(store.setQuant(try item("w09-b"), done: true))
        XCTAssertEqual(store.quantGoal?.id, "w05-d", "done: back to what the week asks for")
        for id in ["w05-a", "w05-b", "w05-c", "w05-d", "w05-e"] { store.setQuant(try item(id), done: true) }
        XCTAssertNil(store.quantGoal, "the week is done")
        XCTAssertNil(store.banner)
    }

    /// The steps he ticked and the links he opened. In Demo they stay in memory; in his own Desk they are bookmarks of the app.
    func testTheMarksInsideAGoal() throws {
        let name = "desk-quant-\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = Preferences(defaults: defaults)
        prefs.wantsLive = false
        let store = Store(prefs: prefs)
        store.hand = { _ in }
        let item = try XCTUnwrap(store.d.quantItem("w01-c")), other = try XCTUnwrap(store.d.quantItem("w05-c"))
        XCTAssertEqual(store.quantMarks.next(1, of: item)?.label, "Pairs that add up")
        store.openQuant(item.steps[1].links[0], of: item)
        store.openQuant(item.steps[1].links[2], of: item)
        XCTAssertEqual(store.quantMarks.next(1, of: item)?.label, "Longest run", "the first he has not opened")
        XCTAssertTrue(store.quantMarks.isOpened(item.steps[1].links[2], of: item))
        XCTAssertFalse(store.quantMarks.isOpened(item.steps[1].links[2], of: other), "the same page can be asked for by two goals")
        XCTAssertEqual(store.quantMarks.step(of: item), 0)
        for step in item.steps.indices { store.setQuantStep(step, of: item, done: true) }
        XCTAssertNil(store.quantMarks.step(of: item))
        store.setQuantStep(1, of: item, done: false)
        XCTAssertEqual(store.quantMarks.step(of: item), 1)
        XCTAssertTrue(store.d.isDone(item) == data.quantTicks.done.contains("w01-c"), "the steps do not touch the goal's own tick")
        XCTAssertNil(defaults.data(forKey: "quantMarks"), "nothing of the demo is kept")
        // The same marks, written and read as his own Desk does.
        let kept = Preferences(defaults: defaults)
        XCTAssertNil(kept.quantMarks)
        kept.quantMarks = store.quantMarks
        XCTAssertEqual(Preferences(defaults: defaults).quantMarks, store.quantMarks)
        XCTAssertNil(store.quantMarks.goal, "that goal is done already")
        let now = try XCTUnwrap(store.quantGoal)
        store.setQuantStep(0, of: now, done: true)
        kept.quantMarks = store.quantMarks
        XCTAssertEqual(Preferences(defaults: defaults).quantMarks?.goal, now.id)
        defaults.set(Data("broken".utf8), forKey: "quantMarks")
        XCTAssertNil(Preferences(defaults: defaults).quantMarks)
    }

    /// The plan is revised under him. A step put in before the one he ticked, or taken out, leaves the tick where he made it.
    func testAStepIsKnownByItsWords() throws {
        var item = try XCTUnwrap(derived().quantItem("w01-c")), marks = QuantMarks()
        let first = item.steps[0]
        marks.set(0, of: item, done: true)
        item.steps.insert(.init(text: "Something new"), at: 0)
        XCTAssertEqual(item.steps.indices.map { marks.isDone($0, of: item) }.prefix(3), [false, true, false])
        item.steps.append(first)
        XCTAssertFalse(marks.isDone(item.steps.count - 1, of: item), "the same words twice are two steps")
        marks.set(item.steps.count - 1, of: item, done: true)
        marks.set(1, of: item, done: false)
        XCTAssertEqual(item.steps.indices.filter { marks.isDone($0, of: item) }, [item.steps.count - 1])
    }

    /// A link to one of Desk's own tabs goes there. Where that tab is off, it says so instead of doing nothing.
    func testALinkToATabOfDesk() throws {
        let store = Store(demoDay: afterTheExam), item = try XCTUnwrap(store.d.quantItem("w05-d"))
        store.hand = { XCTFail("no browser for \($0)") }
        store.tab = .studying
        store.guide = .goal("w05-d")
        store.openQuant(.init(label: "Internship apps", place: .tab(.internships)), of: item)
        XCTAssertEqual(store.tab, .internships)
        XCTAssertNil(store.guide)
        store.prefs.setShown(false, tab: .internships)
        store.show(.studying)
        store.openQuant(.init(label: "Internship apps", place: .tab(.internships)), of: item)
        XCTAssertEqual(store.tab, .studying)
        XCTAssertEqual(store.banner, "Internship apps is not one of your tabs now. Customise can bring it back.")
    }

    // MARK: What follows from the ticks

    func testStepsAndAlgorithmsFollowFromTheItems() throws {
        let d = derived(), bus = try XCTUnwrap(d.quant?.projects.first)
        XCTAssertEqual(bus.steps.map(d.isDone), [true, false, false, false])
        XCTAssertEqual(d.progress(bus).text, "1/4")
        // A step with two items needs both, and one without items is never done.
        let both = QuantPlan.Step(id: "s", title: "Both", items: ["w01-e", "w02-d"])
        XCTAssertFalse(d.isDone(both))
        XCTAssertTrue(derived(note: try ticked(note, ["w02-d"])).isDone(both))
        XCTAssertFalse(d.isDone(QuantPlan.Step(id: "s", title: "Empty")))
        // Three of the five core algorithms are ticked. The sixth is not core and does not count.
        func bar(_ d: Derived, _ title: String) -> String? { d.quantBars.first { $0.title == title }?.progress.text }
        XCTAssertEqual(bar(d, "Algorithms"), "3/5")
        XCTAssertEqual(bar(derived(note: try ticked(note, ["w09-d"])), "Algorithms"), "3/5")
        XCTAssertEqual(bar(derived(note: try ticked(note, ["w04-c"])), "Algorithms"), "4/5")
        XCTAssertEqual(bar(d, "Project steps"), "1/7")
    }

    func testABarForEverySubjectWithoutTheExtras() throws {
        let d = derived()
        XCTAssertEqual(d.quantBars.map { "\($0.title) \($0.progress.text)" }, [
            "Probability 3/12", "Statistics 0/5", "Coding 2/12", "Machine learning 0/3", "Algorithms 3/5", "Project steps 1/7", "Tests 0/3", "Applications 1/5",
        ])
        // Counted another way: everything that is neither an extra nor behind a derived bar is in one of the others.
        let counted = try XCTUnwrap(d.quant).items.filter { ![.extra, .project, .algorithm].contains($0.kind) }.count
        XCTAssertEqual(d.quantBars.filter { !["Algorithms", "Project steps"].contains($0.title) }.map(\.progress.total).reduce(0, +), counted)
        XCTAssertEqual(derived(.low).quantBars.map(\.progress), d.quantBars.map(\.progress), "the size of a week does not change how far he is")
    }

    /// What was skipped is in one closed list, by the size he chose, and this week is not in it yet.
    func testWhatWasLeftBehind() {
        XCTAssertEqual(derived().quantLeft.map(\.item.id), ["w01-b"])
        XCTAssertEqual(derived(.full).quantLeft.map(\.item.id), ["w00-e", "w01-b"])
        XCTAssertEqual(derived(.low).quantLeft.map(\.item.id), [])
        XCTAssertEqual(derived(on: "2026-11-16").quantLeft.map { "\($0.week.number) \($0.item.id)" }, ["1 w01-b", "2 w02-b", "2 w02-d", "2 w02-e"])
        XCTAssertEqual(derived(on: "2026-10-01").quantLeft.count, 0)
    }

    func testTheNextThreeDates() {
        XCTAssertEqual(derived().quantDates.map { "\($0.title) \($0.days)" }, ["Hollow Oak Trading closes 2", "Paperlight Research closes 9", "Gannet & Thistle closes 23"])
        XCTAssertEqual(derived(on: "2026-11-13").quantDates.first?.days, 0, "today counts")
        XCTAssertEqual(derived(on: "2026-11-14").quantDates.count, 3)
        XCTAssertEqual(derived(on: "2027-01-31").quantDates.count, 0)
        XCTAssertFalse(derived(on: "2027-01-31").shows("quant.dates"))
    }

    func testTheLastScoreOfEachTest() throws {
        XCTAssertEqual(data.quantScores.mapValues(\.text), ["A": "23", "B": "9 of 25"])
        XCTAssertEqual(data.quantScores["A"]?.date.map(cal.isoDay), "2026-11-07")
        let tests = try XCTUnwrap(data.quant).tests
        // By the day and not by the place in the table; a dash is no score; another table is no log.
        let log = "| Date | A Mental maths | B |\n|---|---|---|\n| 2026-11-20 | 40 | — |\n| 2026-11-07 | 23 | 9 |\n\n| Date | A |\n|---|---|\n| 2027-01-01 | 99 |\n"
        XCTAssertEqual(Parse.quantScores(log, tests: tests, cal).mapValues(\.text), ["A": "40", "B": "9"])
        // A first row that leaves out its last cells hides nothing of the rows below it.
        XCTAssertEqual(Parse.quantScores("| Date | A | B |\n|---|---|---|\n| 2026-11-07 | 23 |\n| 2026-11-14 | 25 | 9 |\n", tests: tests, cal).mapValues(\.text), ["A": "25", "B": "9"])
        XCTAssertEqual(Parse.quantScores("# Log\n\n| Date | A |\n|---|---|\n", tests: tests, cal), [:])
        XCTAssertEqual(Parse.quantScores("", tests: tests, cal), [:])
    }

    func testTheFirmsFilters() throws {
        let d = derived(), all = try XCTUnwrap(d.quant).firms
        XCTAssertEqual(d.quantFirms(.init()).count, 8)
        XCTAssertEqual(d.quantFirms(.init(place: "Zug")).map(\.name), ["Sable Fjord Capital", "Nine Ferns Systematic", "Cinder Loom AI"])
        XCTAssertEqual(d.quantFirms(.init(visa: .free)).count + d.quantFirms(.init(visa: .needed)).count, all.count)
        // One of them needs no visa in Amsterdam, and does in Zug.
        XCTAssertEqual(d.quantFirms(.init(place: "Zug", visa: .free)).map(\.name), [])
        XCTAssertEqual(d.quantFirms(.init(place: "Amsterdam", visa: .free, fit: 2)).map(\.name), ["Hollow Oak Trading", "Nine Ferns Systematic"])
        XCTAssertEqual(d.quantFirms(.init(place: "Amsterdam", visa: .free, fit: 3)).map(\.name), ["Hollow Oak Trading"])
        XCTAssertEqual(d.quantFirms(.init(fit: 4)).map(\.name), ["Paperlight Research", "Tin Lantern Labs"])
        XCTAssertEqual(all.compactMap(\.visaText).prefix(4), ["No visa needed", "No visa in Paris", "No visa needed", "Visa needed"])
        // Paris and London, no visa in Paris: the place he chose decides.
        let split = all[1].name
        XCTAssertTrue(d.quantFirms(.init(place: "Paris", visa: .free)).contains { $0.name == split })
        XCTAssertFalse(d.quantFirms(.init(place: "London", visa: .free)).contains { $0.name == split })
        XCTAssertTrue(d.quantFirms(.init(place: "London", visa: .needed)).contains { $0.name == split })
        XCTAssertTrue(d.quantFirms(.init(visa: .free)).contains { $0.name == split })
        // A place or a fit that the plan no longer has narrows nothing.
        XCTAssertEqual(d.valid(.init(place: "Atlantis", visa: .free, fit: 9)), .init(visa: .free))
        XCTAssertEqual(d.valid(.init(place: "Zug", fit: 4)), .init(place: "Zug", fit: 4))
        XCTAssertNil(all[2].note, "a dash is no note")
        XCTAssertNil(all[7].link)
    }

    func testTheNotesByTheirNames() {
        XCTAssertEqual(derived().quantNotes.map(\.title), ["Plan", "Library", "Test log", "Progress"])
        var data = data
        data.quantNotes = ["Career/Quant/Quant progress.md", "Career/Quant/Desk prompt - Quant tab.md", "Career/Quant/Interview questions.md", "Career/Quant/Quant zebra.md", "Career/Quant/Quant week by week.md", "Career/Quant/Quant plan.md"].map { QuantNote(path: $0) }
        XCTAssertEqual(Derived(data: data, now: Date()).quantNotes.map(\.title), ["Plan", "Week by week", "Progress", "Interview questions", "Zebra"])
    }

    // MARK: The page

    /// An exam that is ahead has the page and its gauge. When it is over the plan leads, and the exam is a line at the foot of the page.
    func testAnExamLeadsUntilItIsOver() throws {
        let before = derived(), after = derived(on: afterTheExam)
        XCTAssertTrue(before.examLeads)
        XCTAssertEqual(before.reading(for: .studying)?.face.title, "to the exam")
        XCTAssertEqual(before.studyingSummary.map(\.text).joined(), "This week: 2 of 7 done. Exam mode starts Mon 16 Nov.")
        XCTAssertFalse(after.examLeads)
        XCTAssertEqual(after.reading(for: .studying)?.face.title, "to Test 1")
        XCTAssertTrue(after.studyingSummary.map(\.text).joined().hasPrefix("Quant this week: Limits and big numbers. 0 of 5 done, "))
        func ids(_ slot: DeskSection.Slot, _ d: Derived) -> [String] { TabLayout.shown(.studying, prefs: nil, d).filter { $0.slot == slot }.map(\.id) }
        XCTAssertEqual(ids(.lead, after), ["quant.week"])
        XCTAssertEqual(ids(.side, after), ["quant.dates", "quant.road"])
        XCTAssertEqual(ids(.main, after), ["study.done"], "the rest of the plan is in the pop-up")
        XCTAssertEqual(ids(.rail, after), [])
        func under(_ d: Derived, _ prefs: TabPrefs? = nil) -> [String] { TabLayout.shown(.studying, prefs: prefs, d).filter { TabLayout.isUnder($0, on: .studying, d) }.map(\.id) }
        XCTAssertEqual(under(after), ["study.done"], "a part of its own, under all the rest")
        XCTAssertEqual(under(before), ["quant.week", "quant.dates", "quant.road"])
        XCTAssertEqual(under(after, TabPrefs(places: ["study.done": DeskSection.Slot.rail.key])), [], "where he put it, it stays")
        XCTAssertEqual(ids(.lead, before), ["study.parts", "quant.week"])
        XCTAssertFalse(ids(.rail, before).contains("study.done"), "an exam that is ahead leaves no empty column")
        // The cockpit names the dial by what it shows.
        XCTAssertEqual(TabLayout.gauges(before).first { $0.tab == .studying }?.title, "Days to the exam")
        XCTAssertEqual(TabLayout.gauges(after).first { $0.tab == .studying }?.title, "The quant weeks")
        // The cockpit's first dial stays with what has a deadline there.
        XCTAssertEqual(after.usualDials.first, .uni)
    }

    /// Opened, the exam is the study plan as it was: without the gauge and today's target, and without what he hid.
    func testTheExamOpensAsItWas() {
        XCTAssertEqual(TabLayout.exam(nil).map(\.id), ["study.parts", "study.plan", "study.lists", "study.review", "study.theory", "study.problems", "study.papers"])
        XCTAssertEqual(TabLayout.exam(TabPrefs(hidden: ["study.review", "study.plan"])).map(\.id), ["study.parts", "study.lists", "study.theory", "study.problems", "study.papers"])
        XCTAssertEqual(TabLayout.exam(TabPrefs(order: ["study.papers", "study.lists"])).map(\.id).suffix(5).prefix(2), ["study.papers", "study.lists"])
        // A paper he ticked without a date was done by the exam, not today.
        data.study?.papers[5].done = true
        XCTAssertEqual(derived(on: "2026-11-27").planChart?.done.last, 4)
        XCTAssertEqual(derived(on: afterTheExam).planChart?.done.last, 4)
        XCTAssertEqual(derived(on: afterTheExam).planChart?.done.dropLast().last, 3)
    }

    /// Without a quant plan everything is as it was.
    func testWithoutAPlanStudyingIsTheExam() {
        var data = data
        (data.quant, data.quantNotes) = (nil, [])
        let after = Derived(data: data, now: Parse.day(afterTheExam, cal)!)
        XCTAssertEqual(TabLayout.shown(.studying, prefs: nil, after).filter { $0.slot != .gauge }.map(\.id), ["study.done"])
        XCTAssertEqual(TabLayout.shown(.studying, prefs: nil, after).last?.slot, .main)
        XCTAssertNil(after.reading(for: .studying))
        XCTAssertEqual(after.studyingSummary.first?.text, "Exam done")
        let before = Derived(data: data, now: Parse.day(data.settings.demoToday, cal)!)
        XCTAssertFalse(TabLayout.shown(.studying, prefs: nil, before).contains { $0.id.hasPrefix(SectionID.quant) })
        data.study = nil
        XCTAssertNotNil(Derived(data: data, now: Date()).emptyState(for: .studying))
    }

    func testTheGaugeShowsTheWeeks() throws {
        let d = derived(on: afterTheExam), reading = try XCTUnwrap(d.reading(for: .studying))
        XCTAssertEqual(reading.face, .init(value: [.init(text: "18"), .init(text: "days", unit: true)], title: "to Test 1", note: "Sat 19 Dec"))
        XCTAssertEqual(reading.foot, "week 5 of 13")
        XCTAssertEqual(reading.steps, Derived.Progress(done: 0, total: 5))
        // One piece for each week, in order, without overlaps, and the pointer finds the week it is on.
        XCTAssertEqual(Set(reading.arcs.map(\.opens)).count, 14)
        for (one, next) in zip(reading.arcs, reading.arcs.dropFirst()) { XCTAssertLessThanOrEqual(one.end, next.start + 1e-9) }
        XCTAssertEqual(reading.arc(at: try XCTUnwrap(reading.needle))?.opens, .quantWeek(5))
        XCTAssertEqual(reading.arc(at: 0.02)?.face, .init(value: [.init(text: "Week", unit: true), .init(text: "0")], title: "Counting and first loops", note: "26 Oct to 1 Nov"))
        // Week 0 is done but for its extra, which does not count; week 1 misses one of five.
        XCTAssertEqual(reading.arcs.filter { $0.opens == .quantWeek(0) }.map(\.tone), [.bright])
        XCTAssertEqual(reading.arcs.filter { $0.opens == .quantWeek(1) }.map(\.tone), [.bright, .faint])
        XCTAssertEqual(reading.ticks.filter(\.long).count, 2, "the two days of the tests")
        XCTAssertEqual(reading.ticks.compactMap(\.text), ["Nov", "Dec", "Jan"])
        // On the day itself, after the last test, and after the last week.
        XCTAssertEqual(derived(on: "2026-12-19").reading(for: .studying)?.face.value, [.init(text: "Today")])
        XCTAssertEqual(derived(on: "2027-01-31").reading(for: .studying)?.face.title, "The second full test")
        let over = try XCTUnwrap(derived(on: "2027-02-10").reading(for: .studying))
        XCTAssertEqual(over.needle, 1)
        XCTAssertEqual(over.face.title, "left in the plan")
        XCTAssertNil(over.steps)
    }

    /// A click on a week of the gauge opens it in the pop-up, wherever the gauge stands. He stays on the tab he is on.
    func testAWeekOfTheGaugeOpensInThePopUp() {
        let store = Store(demoDay: afterTheExam)
        store.show(.today)
        store.showCockpit = true
        store.open(.quantWeek(8))
        XCTAssertEqual(store.guide, .weeks(8))
        XCTAssertEqual(store.tab, .today)
        XCTAssertFalse(store.showCockpit)
        XCTAssertFalse(store.inspectorOpen)
    }
}
