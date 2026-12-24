import XCTest
@testable import Desk

/// The pop-up with the whole quant plan: how his notes are read, which pages there are, where a link of a note leads, and what
/// opens in which browser.
@MainActor
final class GuideTests: XCTestCase {
    private let cal = DeskCalendar(timeZone: "Europe/Madrid")
    private lazy var data = VaultData.load(VaultReader(root: DemoVault.url))
    private lazy var d = Derived(data: data, now: Parse.day("2026-12-01T08:12:00+01:00", cal)!)
    private let library = "Career/Quant/Quant library.md", plan = "Career/Quant/Quant plan.md"

    // MARK: Reading a note

    func testANoteIsReadHeadingByHeading() {
        let note = Parse.note("""
        ---
        tags: x
        ---
        # Its own title

        Part of [[Quant plan]].
        A second line.

        ## First **part**
        ### Smaller
        - One
            - Inside
        \t- With a tab
        * Two
          goes on
        3. Three
        - [ ] Open ^w01-a
        - [x] Done ^w01-b
        ---
        > Said
        > by someone

        ## Second
        ```python
        a = [1]

        # no heading
        ```
        1984 was a year. -not a list
        #hashtag

        # Another title
        """)
        XCTAssertEqual(note.map(\.title), [nil, "First part", "Second"])
        XCTAssertEqual(note[0].blocks, [.text("Part of [[Quant plan]].\nA second line.")], "without its own title and what stands over it")
        XCTAssertEqual(note[1].blocks, [
            .heading(3, "Smaller"), .line(.dot, depth: 0, "One"), .line(.dot, depth: 1, "Inside"), .line(.dot, depth: 1, "With a tab"),
            .line(.dot, depth: 0, "Two\ngoes on"), .line(.number("3"), depth: 0, "Three"),
            .line(.box(false), depth: 0, "Open"), .line(.box(true), depth: 0, "Done"), .quote("Said\nby someone"),
        ], "the codes of the ticks are hidden")
        XCTAssertEqual(note[2].blocks, [.code("a = [1]\n\n# no heading"), .text("1984 was a year. -not a list\n#hashtag"), .heading(1, "Another title")])
        XCTAssertEqual(Parse.note(""), [])
        XCTAssertEqual(Parse.note("## Only a heading"), [.init(title: "Only a heading")])
        // One that is not closed, and one that ends in the middle of a table.
        XCTAssertEqual(Parse.note("```\nopen").first?.blocks, [.code("open")])
        XCTAssertEqual(Parse.note("| A |").first?.blocks, [.table(header: ["A"], rows: [])])
    }

    func testTablesOfANote() {
        func table(_ text: String) -> NoteBlock? { Parse.note(text).first?.blocks.first }
        XCTAssertEqual(table("| A | B |\n|---|:-:|\n| 1 | [[Note\\|name]] |\n| short |\n| 1 | 2 | 3 |\n|  | - |"),
                       .table(header: ["A", "B"], rows: [["1", "[[Note|name]]"], ["short", ""], ["1", "2"], ["", "-"]]), "every row has as many cells as the first")
        XCTAssertEqual(table("|---|---|\n"), .table(header: ["---", "---"], rows: []))
        XCTAssertEqual(table("| A | B |\n|---|---|\n\n| not | this |"), .table(header: ["A", "B"], rows: []), "an empty line ends it")
    }

    /// The columns share the page by what is in them. None gets less than its longest word, as long as there is room for that.
    func testTheColumnsOfATable() {
        typealias Wish = TableColumns.Wish
        func widths(_ wishes: [(CGFloat, CGFloat)], _ room: CGFloat) -> [CGFloat] { TableColumns.widths(wishes.map { Wish(line: $0.0, word: $0.1) }, room: room).map { $0.rounded() } }
        XCTAssertEqual(widths([(50, 20), (60, 30)], 500), [50, 60], "what fits stays as wide as it is")
        XCTAssertEqual(widths([(40, 40), (900, 60), (100, 60)], 500), [40, 360, 100], "the short ones first, the long one has the rest")
        let long = widths([(400, 50), (1600, 50)], 600)
        XCTAssertEqual(long.reduce(0, +), 600)
        XCTAssertEqual(long, [200, 400], "four times the text, twice the room")
        XCTAssertEqual(widths([(400, 260), (1600, 50)], 600), [260, 340], "a long word is not cut")
        XCTAssertEqual(widths([(400, 300), (1600, 300)], 300), [150, 150], "with no room for both, both give way")
        XCTAssertEqual(widths([], 300), [])
        XCTAssertEqual(widths([(0, 0), (100, 50)], 0).filter { $0 < 0 || !$0.isFinite }, [])
    }

    func testLinksBetweenNotes() throws {
        func target(_ text: String) throws -> String? {
            let linked = Parse.linkingNotes(text), open = try XCTUnwrap(linked.range(of: "](")), end = try XCTUnwrap(linked.lastIndex(of: ")"))
            return Parse.noteTarget(try XCTUnwrap(URL(string: String(linked[open.upperBound..<end]))))
        }
        XCTAssertEqual(Parse.linkingNotes("No links [here](https://example.com)"), "No links [here](https://example.com)")
        XCTAssertTrue(Parse.linkingNotes("See [[Quant plan]].").hasPrefix("See [Quant plan]("))
        XCTAssertTrue(Parse.linkingNotes("[[Quant tests#Mock interviews|mocks]]").hasPrefix("[mocks]("))
        XCTAssertEqual(try target("[[Quant tests#Mock interviews|mocks]]"), "Quant tests#Mock interviews")
        XCTAssertEqual(try target("[[Año (1) & más\\|x]]"), "Año (1) & más")
        XCTAssertNil(Parse.noteTarget(URL(string: "https://example.com/Quant%20plan")!))
        XCTAssertNil(Parse.noteTarget(URL(string: "file:///etc/hosts")!))
        XCTAssertEqual(Parse.noteTarget(URL(string: "Quant%20plan.md")!), "Quant plan.md")
    }

    // MARK: The pages

    func testThePagesOfThePopUp() {
        XCTAssertEqual(d.guidePages.map(\.title), ["Overview", "All weeks", "Progress", "Projects", "Tests", "Firms", "Library"], "each note stands once: as a page of Desk's own, or as it is")
        XCTAssertEqual(d.guidePages.map(\.page), [.note(plan), .weeks(nil), .progress, .projects, .tests, .firms, .note(library)])
        XCTAssertEqual(d.quantNotes(behind: .tests).map(\.title), ["Test log"])
        XCTAssertEqual(d.quantNotes(behind: .progress).map(\.title), ["Progress"])
        XCTAssertEqual(d.quantNotes(behind: .firms).count, 0)
        // Where he is in the list, whatever stands open on the page.
        XCTAssertEqual(d.guideEntry(.weeks(8)), .weeks(nil))
        XCTAssertEqual(d.guideEntry(.note(library, at: "Coding")), .note(library))
        XCTAssertEqual(d.guideEntry(.note("Career/Quant/Quant test log.md")), .tests, "the note behind a page")
        XCTAssertNil(d.guideEntry(.goal("w05-a")))
        XCTAssertNil(d.guideEntry(.note("gone.md")))
        // Without a plan that can be read, his notes are still there.
        var data = data
        data.quant = nil
        let bare = Derived(data: data, now: d.now)
        XCTAssertEqual(bare.guidePages.map(\.title), ["Overview", "Progress", "Tests", "Library"])
        XCTAssertEqual(bare.guidePages.map(\.page), [.note(plan), .note("Career/Quant/Quant progress.md"), .note("Career/Quant/Quant test log.md"), .note(library)])
        XCTAssertEqual(Derived(data: VaultData(), now: d.now).guidePages.count, 0)
    }

    func testWhereALinkOfANoteLeads() {
        XCTAssertEqual(d.guidePage(named: "Quant library"), .note(library))
        XCTAssertEqual(d.guidePage(named: "Career/Quant/Quant library.md"), .note(library))
        XCTAssertEqual(d.guidePage(named: "quant LIBRARY#Coding"), .note(library, at: "Coding"))
        XCTAssertEqual(d.guidePage(named: "Quant library#coding"), .note(library, at: "Coding"), "by its own name, however the link writes it")
        XCTAssertEqual(d.guidePage(named: "Quant library#Gone"), .note(library), "a heading that is not there")
        XCTAssertEqual(d.guidePage(named: "Quant library#^block"), .note(library))
        XCTAssertEqual(d.guidePage(named: "Quant progress"), .progress, "Desk's own page: there it can be ticked")
        XCTAssertEqual(d.guidePage(named: "Quant progress#Week 1 Conditional probability, 2 Nov to 8 Nov"), .note("Career/Quant/Quant progress.md", at: "Week 1: Conditional probability, 2 Nov to 8 Nov"), "as Obsidian writes such a link, without the colon")
        XCTAssertNil(d.guidePage(named: "Groceries"))
        XCTAssertNil(d.guidePage(named: ""))

        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        var opened: [URL] = []
        store.hand = { opened.append($0) }
        store.guide = .note(plan)
        store.follow(URL(string: "\(Parse.noteScheme):Quant%20library%23Coding")!)
        XCTAssertEqual(store.guide, .note(library, at: "Coding"))
        // A part of the note it stands in, and nothing where no note is open.
        store.follow(URL(string: "\(Parse.noteScheme):%23Statistics")!)
        XCTAssertEqual(store.guide, .note(library, at: "Statistics"))
        store.guide = .projects
        store.follow(URL(string: "\(Parse.noteScheme):%23Statistics")!)
        XCTAssertEqual(store.guide, .projects)
        store.follow(URL(string: "https://example.com/a")!)
        store.follow(URL(string: "\(Parse.noteScheme):Groceries")!)
        XCTAssertEqual(opened.map(\.scheme), ["https", "obsidian"], "a note from elsewhere opens in Obsidian")
        XCTAssertTrue(opened[1].absoluteString.contains("Groceries"))
        for bad in ["file:///etc/hosts", "javascript:alert(1)", "mailto:a@example.com", "x-apple.systempreferences:a", "obsidian://open?vault=x"] { store.follow(URL(string: bad)!) }
        XCTAssertEqual(opened.count, 2, "nothing else is opened")
    }

    func testThePartALinkLeadsTo() {
        let note = "# Library\n## [Books](https://example.com/b)\n### The **free** ones\nOne\n## `numpy`, and [[Quant tests|the tests]]\nTwo\n## Books, again\nThree"
        let titles = Parse.note(note).compactMap(\.title)
        XCTAssertEqual(titles, ["Books", "numpy, and the tests", "Books, again"], "a title is drawn as it is, so it holds words alone")
        XCTAssertEqual(Parse.headings(note, level: 2), titles)
        XCTAssertEqual(Parse.part("books", of: note), "Books")
        XCTAssertEqual(Parse.part("The free ones", of: note), "Books", "the part that heading stands in")
        XCTAssertEqual(Parse.part("Books#The free ones", of: note), "Books")
        XCTAssertEqual(Parse.part("Books again", of: note), "Books, again")
        XCTAssertNil(Parse.part("Films", of: note))
    }

    func testRemarksAndListsOfNotes() {
        XCTAssertEqual(Parse.aside("*Written by hand, so \"I\" is me.*"), "Written by hand, so \"I\" is me.")
        XCTAssertEqual(Parse.aside("_Old._"), "Old.")
        for text in ["**Goal:** read", "*One* and *two*", "**All of it**", "Plain", "*", "**"] { XCTAssertNil(Parse.aside(text), text) }
        func index(_ text: String) -> Bool? { Parse.note("## Notes\n" + text).first?.isIndex }
        XCTAssertEqual(index("| Note | When |\n|---|---|\n| [[Tests]] | On the day |\n| [[A]] and [[B]] | Later |"), true)
        XCTAssertEqual(index("- What is done: [[Quant progress]].\n- Scores: [[Quant test log]]."), true)
        XCTAssertEqual(index("Read them all.\n\n- [[Quant progress]]"), false, "words of his own are always shown")
        XCTAssertEqual(index("| Test | How |\n|---|---|\n| Coding | [[Tests]] |"), false)
        XCTAssertEqual(index(""), false)
    }

    /// The goal he is on stands first in the list, as it does on the page behind it.
    func testTheOrderOfTheList() throws {
        let week = try XCTUnwrap(d.quantWeek(5)), ids = d.quantItems(week).map(\.id), last = try XCTUnwrap(ids.last)
        XCTAssertEqual(d.guideGoals(week, .projects, now: nil).map(\.id), ids)
        XCTAssertEqual(d.guideGoals(week, .projects, now: last).map(\.id), [last] + ids.dropLast())
        let other = try XCTUnwrap(d.quantWeek(4)?.items.first)
        XCTAssertEqual(d.guideGoals(week, .goal(other.id), now: nil).map(\.id), ids + [other.id], "the open one is in the list even when the week has no room for it")
    }

    /// A step can lead to one of his notes: to Desk's own page for it, or to Obsidian, where he can write in it.
    func testAStepThatLeadsToANote() throws {
        let item = try XCTUnwrap(d.quantItem("w05-e")), log = try XCTUnwrap(item.steps.flatMap(\.links).first { $0.label == "Test log" })
        XCTAssertEqual(log.place, .note("Quant test log"))
        XCTAssertEqual(log.fact, "note")
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        var opened: [URL] = []
        store.hand = { opened.append($0) }
        store.openQuant(log, of: item)
        XCTAssertEqual(opened.map(\.scheme), ["obsidian"])
        XCTAssertTrue(try XCTUnwrap(opened.first?.absoluteString.removingPercentEncoding).contains("Career/Quant/Quant test log"))
        XCTAssertNil(store.guide)
        store.follow(QuantPlan.Link(label: "Progress", place: .note("Quant progress")))
        XCTAssertEqual(store.guide, .progress)
        XCTAssertEqual(opened.count, 1)
    }

    /// What a goal's page names from his notes: the part of the library about its subject, and the page of its kind.
    func testTheNotesAboutAGoal() throws {
        func about(_ id: String) throws -> [String] { d.quantNotes(about: try XCTUnwrap(d.quantItem(id))).map { "\($0.title) \($0.page)" } }
        XCTAssertEqual(try about("w05-a"), ["Library: Probability \(GuidePage.note(library, at: "Probability"))"])
        XCTAssertEqual(try about("w05-d"), ["Firms \(GuidePage.firms)"])
        XCTAssertEqual(try about("w05-e"), ["Tests \(GuidePage.tests)"])
        XCTAssertEqual(try about("w04-d"), ["Projects \(GuidePage.projects)"])
        XCTAssertEqual(try about("w04-c"), [], "no note has a part on algorithms")
    }

    /// Every note of the demo reads into something, and what is linked in it leads somewhere.
    func testTheDemoNotesReadWhole() throws {
        for note in d.quantNotes {
            let sections = Parse.note(try XCTUnwrap(note.text))
            XCTAssertGreaterThan(sections.count, 0, note.path)
            for link in Parse.linkingNotes(note.text ?? "").components(separatedBy: "](\(Parse.noteScheme):").dropFirst() {
                let name = String(link.prefix { $0 != ")" })
                XCTAssertNotNil(d.guidePage(named: name.removingPercentEncoding ?? ""), "\(note.path): \(name)")
            }
        }
    }

    // MARK: The pop-up over the page

    /// It opens from whatever tab, closes what else floats there, and goes when he goes somewhere.
    func testThePopUpAndWhatElseFloats() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        store.hand = { _ in }
        store.open(.row(try XCTUnwrap(store.d.focus.first).id))
        XCTAssertTrue(store.inspectorOpen)
        store.open(.quantItem("w05-a"))
        XCTAssertEqual(store.guide, .goal("w05-a"))
        XCTAssertFalse(store.inspectorOpen)
        store.showCustomise = true
        XCTAssertNil(store.guide)
        store.guide = .progress
        XCTAssertFalse(store.showCustomise)
        store.showCockpit = true
        XCTAssertNil(store.guide)
        store.guide = .firms
        XCTAssertFalse(store.showCockpit)
        store.show(.year)
        XCTAssertNil(store.guide)
        store.guide = .tests
        store.open(.row(try XCTUnwrap(store.d.focus.first).id))
        XCTAssertNil(store.guide, "the details of a row are not under it")
        XCTAssertTrue(store.inspectorOpen)
        // The search goes over it and leaves it where it is.
        store.guide = .tests
        store.showSearch = true
        XCTAssertEqual(store.guide, .tests)
        // Ticking in it is written as anywhere else, and leaves it open.
        store.guide = .goal("w05-a")
        XCTAssertTrue(store.setQuant(try XCTUnwrap(store.d.quantItem("w05-a")), done: true))
        store.reload()
        XCTAssertEqual(store.guide, .goal("w05-a"))
    }

    /// What the pop-up holds is off on the page until he asks for it in Customise, where it then behaves like any other block.
    func testTheSpareBlocks() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        func shown() -> [String] { TabLayout.shown(.studying, prefs: store.prefs.layouts["studying"], store.d).map(\.id).filter { $0.hasPrefix(SectionID.quant) } }
        func block(_ id: String) throws -> DeskSection { try XCTUnwrap(TabLayout.ordered(.studying, prefs: store.prefs.layouts["studying"]).first { $0.id == id }) }
        XCTAssertEqual(shown(), ["quant.week", "quant.dates", "quant.road"])
        XCTAssertTrue(TabLayout.isOff(try block("quant.firms"), nil))
        let firms = try block("quant.firms")
        store.prefs.place(firms.id, at: firms.slot, tab: .studying)
        XCTAssertEqual(shown(), ["quant.week", "quant.dates", "quant.road", "quant.firms"])
        XCTAssertFalse(TabLayout.isOff(try block("quant.firms"), store.prefs.layouts["studying"]))
        XCTAssertFalse(try block("quant.firms").isMoved, "it stands where it was made for")
        // The eye hides it again, and shows it again.
        store.prefs.setHidden(true, section: firms.id, tab: .studying)
        XCTAssertEqual(shown(), ["quant.week", "quant.dates", "quant.road"])
        store.prefs.setHidden(false, section: firms.id, tab: .studying)
        XCTAssertEqual(shown(), ["quant.week", "quant.dates", "quant.road", "quant.firms"])
        // On a page of his own it is there because he put it there.
        store.prefs.ownTabs = [Tab.own1.rawValue: "Quant"]
        store.prefs.place("quant.tests", at: .main, tab: .own1)
        XCTAssertEqual(TabLayout.shown(.own1, prefs: store.prefs.layouts[Tab.own1.rawValue], store.d).map(\.id).filter { $0.hasPrefix(SectionID.quant) }, ["quant.tests"])
    }

    // MARK: The browser

    /// Web pages go to Chrome, whatever the Mac's own browser is. Every other link, and a Mac without Chrome, is the Mac's to decide.
    func testWebLinksGoToChrome() {
        let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app")
        for page in ["https://example.com/a.pdf", "http://example.com", "https://www.youtube.com/watch?v=x"] {
            XCTAssertEqual(Links.browser(for: URL(string: page)!, chrome: chrome), chrome, page)
            XCTAssertNil(Links.browser(for: URL(string: page)!, chrome: nil), page)
        }
        for other in ["obsidian://open?vault=x", "claude://code/new", "file:///tmp/a.html", "mailto:a@example.com"] {
            XCTAssertNil(Links.browser(for: URL(string: other)!, chrome: chrome), other)
        }
    }

    /// There is one way out for a link, so that Chrome is asked for every one of them.
    func testLinksLeaveInOnePlace() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Desk")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        let others = try files.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "Links.swift" }.filter {
            let text = try String(contentsOf: $0, encoding: .utf8)
            return text.contains("NSWorkspace.shared.open") || text.contains("Link(destination") || text.contains("Link(\"")
        }
        XCTAssertEqual(others.map(\.lastPathComponent), [])
    }
}
