import XCTest
import SwiftUI
@testable import Desk

/// Real mouse events sent to the real view tree in an offscreen window:
/// the things offscreen snapshots cannot show.
@MainActor
final class ClickTests: XCTestCase {
    private func makeWindow(_ store: Store) -> NSWindow {
        let size = Theme().designSize
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Far off screen and transparent: the window exists for hit-testing only.
        window.alphaValue = 0
        window.ignoresMouseEvents = false
        window.contentView = NSHostingView(rootView: RootView().environment(store).environment(\.colorScheme, .light))
        _ = NSApplication.shared
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        settle()
        return window
    }

    /// What VoiceOver hears in a window, and where it is, in design coordinates.
    private struct Heard { let role, words: String, frame: CGRect }

    private func heard(_ window: NSWindow) -> [Heard] {
        // SwiftUI describes a window only once somebody asks for it.
        NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: true), with: "AXEnhancedUserInterface" as NSString)
        settle()
        var found: [Heard] = []
        func walk(_ any: Any) {
            let object = any as AnyObject
            let frame = object.accessibilityFrame?() ?? .zero
            let words = [object.accessibilityLabel?() ?? nil, (any as? NSObject)?.value(forKey: "accessibilityValue") as? String].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
            found.append(Heard(role: (object.accessibilityRole?() ?? nil)?.rawValue ?? "", words: words,
                               frame: CGRect(x: frame.minX - window.frame.minX, y: window.frame.maxY - frame.maxY, width: frame.width, height: frame.height)))
            for child in (object.accessibilityChildren?() ?? nil) ?? [] { walk(child) }
        }
        if let view = window.contentView { walk(view) }
        return found
    }

    /// Where the row that begins with these words stands. Found by its words, so that a new block above it breaks no test about it.
    private func row(_ window: NSWindow, _ words: String, file: StaticString = #filePath, line: UInt = #line) throws -> CGRect {
        try XCTUnwrap(heard(window).first { $0.role == "AXButton" && $0.words.hasPrefix(words) }, "no row “\(words)”", file: file, line: line).frame
    }

    /// Clicks in the middle of the thing with these words.
    private func press(_ window: NSWindow, _ words: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let thing = heard(window).first(where: { $0.words == words }) else { return XCTFail("no “\(words)”", file: file, line: line) }
        click(window, x: thing.frame.midX, y: thing.frame.midY)
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    }

    /// Waits until something is so, as long as a busy Mac may need for it.
    private func settle(until done: () -> Bool) {
        for _ in 0..<25 where !done() { settle() }
        settle()
    }

    /// Clicks at a point given in design coordinates (origin top-left, as in the mockup).
    private func click(_ window: NSWindow, x: CGFloat, y: CGFloat) {
        let point = NSPoint(x: x, y: (window.contentView?.bounds.height ?? 0) - y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            if let event { window.sendEvent(event) }
        }
        settle()
    }

    /// The pointer is over the window.
    private var inside = false

    /// Moves the pointer to a point given in design coordinates, as the system reports it; with `nil` it leaves the window.
    private func move(_ window: NSWindow, to spot: CGPoint?) {
        // The tooltips keep an area of their own.
        guard let view = window.contentView, let area = view.trackingAreas.first(where: { $0.owner === view }) else { return XCTFail("no tracking area") }
        let point = spot.map { NSPoint(x: $0.x, y: view.bounds.height - $0.y) } ?? NSPoint(x: -10, y: -10), time = ProcessInfo.processInfo.systemUptime
        func crossing(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.enterExitEvent(with: type, location: point, modifierFlags: [], timestamp: time, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                   trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil)
        }
        if spot == nil {
            if let event = crossing(.mouseExited) { view.mouseExited(with: event) }
        } else {
            if !inside, let event = crossing(.mouseEntered) { view.mouseEntered(with: event) }
            if let event = NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [], timestamp: time, windowNumber: window.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { view.mouseMoved(with: event) }
        }
        inside = spot != nil
        settle()
    }

    /// Types with the keyboard, one key at a time, into whatever has it.
    private func type(_ window: NSWindow, _ text: String) {
        for character in text.map(String.init) {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, characters: character, charactersIgnoringModifiers: character, isARepeat: false,
                                             keyCode: character == " " ? 49 : character == "\r" ? 36 : character == "\u{1B}" ? 53 : 0)
                // Through the queue, so that it is the app's current event while it is handled.
                guard let event else { continue }
                NSApp.postEvent(event, atStart: true)
                if let queued = NSApp.nextEvent(matching: .any, until: nil, inMode: .default, dequeue: true) { window.sendEvent(queued) }
            }
        }
        settle()
    }

    /// Space and Return belong to the text field that has the keyboard, not to the row chosen on the page behind it.
    func testTypingInSearchLeavesThePageAlone() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        store.showSearch = true
        settle { window.firstResponder is NSTextView }
        XCTAssertTrue(window.firstResponder is NSTextView, "the field takes the keyboard, also right after a tick")
        let row = try XCTUnwrap(store.d.focus.first)
        XCTAssertEqual(store.selection, .row(row.id))
        type(window, "hanna w")
        XCTAssertEqual(store.query, "hanna w")
        XCTAssertFalse(store.d.isDone(row))
        type(window, "\r")
        XCTAssertFalse(store.showSearch, "Return opens the chosen result and the panel goes")
        XCTAssertNotEqual(store.selection, .row(row.id))
    }

    func testSpaceTicksAndReturnOpensTheChosenRow() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        let row = try XCTUnwrap(store.d.focus.first)
        type(window, " ")
        XCTAssertTrue(store.d.isDone(row))
        type(window, "\r")
        XCTAssertTrue(store.inspectorOpen)
        XCTAssertEqual(store.selection, .row(row.id))
        // Esc closes the details. After a visit to the search field the page's keys work again.
        type(window, "\u{1B}")
        XCTAssertFalse(store.inspectorOpen)
        store.showSearch = true
        settle { window.firstResponder is NSTextView }
        XCTAssertTrue(window.firstResponder is NSTextView, "the field takes the keyboard, also right after a tick")
        type(window, "a b\u{1B}")
        settle { !(window.firstResponder is NSTextView) }
        XCTAssertFalse(store.showSearch)
        XCTAssertTrue(store.query.isEmpty)
        type(window, " ")
        XCTAssertFalse(store.d.isDone(row))
    }

    func testClickingAnEmailRowOpensTheInspector() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        XCTAssertFalse(store.inspectorOpen)
        let first = try row(window, "Maya Chen")
        click(window, x: first.midX, y: first.midY)
        XCTAssertEqual(store.selection, .row("email-1"))
        XCTAssertTrue(store.inspectorOpen)
    }

    /// The details stand beside the row that was clicked, not on it, and their button closes them.
    func testTheDetailsLeaveTheirRowInSight() throws {
        let store = Store()
        store.tab = .uni
        let window = makeWindow(store)
        defer { window.close() }
        for card in store.d.uniCards.prefix(2) {
            let row = try XCTUnwrap(heard(window).first { $0.role == "AXButton" && $0.words.hasPrefix(card.school) }).frame
            click(window, x: row.minX + 40, y: row.midY)
            XCTAssertEqual(store.inspector, .uni(card.id))
            let close = try XCTUnwrap(heard(window).first { $0.words == "Close details" }).frame
            XCTAssertGreaterThan(close.minX, row.maxX, "right of the row")
        }
        press(window, "Close details")
        XCTAssertFalse(store.inspectorOpen)
        XCTAssertNotNil(store.selection, "the row stays chosen")
    }

    /// Two rows can stand for one thing. Only the one that was clicked is drawn open; a key or a search opens without one.
    func testTheClickedRowIsTheOpenOne() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        let rows = [try row(window, "Maya Chen"), try row(window, "Prof. Hanna Weber")]
        click(window, x: rows[0].midX, y: rows[0].midY)
        let first = try XCTUnwrap(store.openRow.id)
        click(window, x: rows[1].midX, y: rows[1].midY)
        XCTAssertNotEqual(try XCTUnwrap(store.openRow.id), first)
        type(window, "\u{1B}\r")
        XCTAssertTrue(store.inspectorOpen)
        XCTAssertNil(store.openRow.id)
    }

    /// ⌘F with the panel already open puts the cursor back in the field.
    func testFindBringsTheCursorBack() {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        store.search()
        settle { window.firstResponder is NSTextView }
        window.makeFirstResponder(nil)
        settle()
        XCTAssertFalse(window.firstResponder is NSTextView)
        store.search()
        settle { window.firstResponder is NSTextView }
        XCTAssertTrue(window.firstResponder is NSTextView)
    }

    /// Whatever can be pressed says what it does, on every tab, with the details, Customise or search open.
    func testEveryButtonHasWords() {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        func check(_ place: String) {
            let buttons = heard(window).filter { ["AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox"].contains($0.role) }
            XCTAssertGreaterThan(buttons.count, 10, place)
            XCTAssertEqual(buttons.filter { $0.words.isEmpty }.map { "\($0.role) at \($0.frame)" }, [], place)
        }
        for tab in store.visibleTabs + [.portfolio] {
            store.show(tab)
            settle()
            check(tab.title)
        }
        store.show(.today)
        store.open(.row("email-1"))
        settle()
        check("details")
        store.inspectorOpen = false
        store.showCustomise = true
        settle()
        check("Customise")
        store.showCustomise = false
        store.query = "a"
        store.search()
        settle()
        check("search")
    }

    /// A row that opens nothing is not announced as a button. One that opens is, with its status, though a menu stands in it.
    func testARowThatOnlySaysSomethingIsNotAButton() throws {
        let store = Store()
        store.tab = .system
        let window = makeWindow(store)
        defer { window.close() }
        let things = heard(window)
        XCTAssertNotEqual(try XCTUnwrap(things.first { $0.words.hasPrefix("sonnet, orchestrator") }).role, "AXButton")
        store.show(.uni)
        let contact = try XCTUnwrap(heard(window).first { $0.words.hasPrefix("Prof. Hanna Weber") })
        XCTAssertEqual(contact.role, "AXButton")
        XCTAssertTrue(contact.words.hasSuffix(", Replied"), contact.words)
        store.show(.internships)
        XCTAssertEqual(try XCTUnwrap(heard(window).first { $0.words.hasPrefix("Meridian Health AI, ") }).role, "AXButton")
    }

    func testATickInAnyRowCounts() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        // The second row came from an email and the third has a deadline: both tick like the first.
        for index in [1, 2] {
            let task = store.d.focus[index], y = try row(window, task.title).midY
            click(window, x: 54, y: y)
            XCTAssertTrue(store.d.isDone(task), task.title)
            click(window, x: 54, y: y)
            XCTAssertFalse(store.d.isDone(task), task.title)
        }
        XCTAssertFalse(store.inspectorOpen, "a tick opens nothing")
    }

    /// The next step of a programme can be ticked where it is listed, and the one after it takes its place.
    func testTickingANextStepBringsTheOneAfter() throws {
        let store = Store()
        store.tab = .uni
        let window = makeWindow(store)
        defer { window.close() }
        let before = store.d.uniCards[0]
        XCTAssertTrue(heard(window).contains { $0.role == "AXButton" && $0.words.hasPrefix(try! XCTUnwrap(before.next)) })
        click(window, x: 947, y: 129)
        let after = store.d.uniCards[0]
        XCTAssertEqual(after.progress.done, before.progress.done + 1)
        XCTAssertNotEqual(after.next, before.next)
    }

    /// Today's three: one click writes it or puts it off, and the next of its kind takes the place.
    func testTodaysThreeByHand() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        let before = store.moves
        for word in ["Applied", "Written", "Done"] { press(window, word) }
        XCTAssertEqual(store.dayMoves.done, before.map(\.id))
        XCTAssertEqual(store.data.targets?.first { "target.\($0.id)" == before[0].id }?.status, .applied)
        XCTAssertTrue(Set(store.moves.map(\.id)).isDisjoint(with: before.map(\.id)))
        let next = try XCTUnwrap(store.moves.first)
        press(window, "Skip")
        XCTAssertEqual(store.dayMoves.skipped, [next.id])
        XCTAssertFalse(store.moves.contains { $0.id == next.id })
    }

    /// One field: a question is answered from the files, "add …" writes a task, and neither gets in the way of the other.
    func testAskingAndAddingInFind() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        store.search()
        settle { window.firstResponder is NSTextView }
        type(window, "spent on eating out last month")
        XCTAssertTrue(heard(window).contains { $0.words.contains("259 €") })
        store.query = ""
        settle()
        type(window, "add call the lab tomorrow\r")
        XCTAssertFalse(store.showSearch)
        let task = try XCTUnwrap(store.data.tasks.first { $0.title == "call the lab" })
        XCTAssertEqual(task.due.map(store.cal.isoDay), "2026-11-12")
        XCTAssertFalse(task.done)
    }

    func testTheCockpitTheLookAndATabOfHisOwn() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        store.showCockpit = true
        settle()
        press(window, "Leave the cockpit")
        XCTAssertFalse(store.showCockpit)
        store.showCustomise = true
        settle()
        press(window, "Glass")
        XCTAssertEqual(store.prefs.look, .glass)
        press(window, "Instrument")
        XCTAssertEqual(store.prefs.look, .instrument)
        press(window, "New tab of my own")
        XCTAssertEqual(store.tab, .own1)
        store.showCustomise = false
        settle()
        // The empty tab offers the list itself (a menu, so the test takes the block as the menu does), and steps back once there is a block.
        XCTAssertTrue(heard(window).contains { $0.words == "Add a block" })
        store.prefs.place("study.target", at: .side, tab: .own1)
        settle()
        XCTAssertFalse(heard(window).contains { $0.words == "Add a block" })
        XCTAssertTrue(heard(window).contains { $0.words.hasPrefix("Today's target") })
    }

    /// The quant week: one next step with what it needs, then the next one, until the goal is done and another takes its place.
    func testTheNextStepOfTheQuantWeek() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        var opened: [URL] = []
        store.hand = { opened.append($0) }
        store.tab = .studying
        let window = makeWindow(store)
        defer { window.close() }
        func says(_ words: String) -> Bool { heard(window).contains { $0.words.contains(words) } }
        let form = try XCTUnwrap(store.d.quantItem("w05-d")), theory = try XCTUnwrap(store.d.quantItem("w05-a"))
        XCTAssertTrue(says("Now: \(form.title)"), "the nearest deadline first")
        XCTAssertTrue(says("Read what they ask for"))
        XCTAssertTrue(says("Step 1 of 3"))
        XCTAssertFalse(says("Tick \(form.title)"), "it does not stand in the list a second time")
        press(window, "Open Gannet & Thistle, interns")
        XCTAssertEqual(opened.map(\.absoluteString), ["https://example.com/demo/quant/gannet"])
        press(window, "Step done")
        XCTAssertTrue(says("Write the letter, 200 words"))
        XCTAssertFalse(says("Goal done"), "there is a step after this one")
        press(window, "Step done")
        XCTAssertTrue(says("Send the form"))
        XCTAssertFalse(says("Step done"), "the last step is the goal")
        XCTAssertTrue(says(try XCTUnwrap(form.doneWhen)))
        XCTAssertFalse(store.d.isDone(form))
        press(window, "Goal done")
        XCTAssertTrue(store.d.isDone(form))
        settle()
        XCTAssertTrue(says("Now: \(theory.title)"), "and the next one takes its place")
        XCTAssertTrue(says("Untick \(form.title)"), "the one that is done stands in the list")
        // A tick in the list, and another size of week.
        press(window, "Untick \(form.title)")
        XCTAssertFalse(store.d.isDone(form))
        store.setQuantSize(.full)
        settle()
        XCTAssertTrue(says("Read how another team forecasts trains"))
        // What was left behind is one line, and the pop-up has it.
        press(window, "\(store.d.quantLeft.count) goals left from earlier weeks")
        XCTAssertEqual(store.guide, .progress)
        let left = try XCTUnwrap(store.d.quantLeft.first).item
        press(window, "Tick \(left.title)")
        XCTAssertTrue(store.d.isDone(left))
        XCTAssertNil(store.banner)
    }

    /// A goal opens in the pop-up: its steps, what to open for each, the goal's own tick and the next goal. Then the pages beside it.
    func testThePopUpOfAGoal() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        var opened: [URL] = []
        store.hand = { opened.append($0) }
        store.tab = .studying
        let window = makeWindow(store)
        defer { window.close() }
        func says(_ words: String) -> Bool { heard(window).contains { $0.words.contains(words) } }
        let theory = try XCTUnwrap(store.d.quantItem("w05-a"))
        press(window, "Open \(theory.title)")
        XCTAssertEqual(store.guide, .goal(theory.id))
        XCTAssertFalse(says("Then this week"), "the page under it is out of reach")
        for step in theory.steps { XCTAssertTrue(says(step.text), step.text) }
        press(window, "Open Lecture 12: why averages settle, 46 min")
        XCTAssertEqual(opened.map(\.absoluteString), ["https://example.com/demo/quant/lecture-12"])
        XCTAssertTrue(says("Open Lecture 12: why averages settle, Opened"))
        press(window, "Tick step 1")
        XCTAssertEqual(store.quantMarks.step(of: theory), 1)
        XCTAssertEqual(store.quantGoal?.id, theory.id, "he is on this one now")
        press(window, "Untick step 1")
        XCTAssertEqual(store.quantMarks.step(of: theory), 0)
        // Space is for the page under it, and nothing there is in sight.
        let ticks = store.data.quantTicks
        store.selection = .quantItem("w05-b")
        type(window, " ")
        XCTAssertEqual(store.data.quantTicks, ticks)
        press(window, "Goal done")
        XCTAssertTrue(store.d.isDone(theory))
        press(window, "Next: Send the form to Gannet & Thistle")
        XCTAssertEqual(store.guide, .goal("w05-d"))
        // His notes, from the goal and from the list. A link in one leads to another.
        press(window, "Firms")
        XCTAssertEqual(store.guide, .firms)
        press(window, "Library")
        XCTAssertTrue(says("Look here when a goal is not enough"))
        XCTAssertFalse(says("Sheets 1 to 4 before the first test"), "a long note starts as a list of its parts")
        press(window, "Open all")
        XCTAssertTrue(says("Sheets 1 to 4 before the first test"))
        type(window, "\u{1B}")
        XCTAssertNil(store.guide, "Esc leaves it")
        XCTAssertTrue(says("Then this week"))
        // So does a click beside it, and one inside it does not.
        store.guide = .weeks(nil)
        settle()
        click(window, x: window.frame.width / 2, y: 120)
        XCTAssertNotNil(store.guide)
        click(window, x: 20, y: window.frame.height / 2)
        XCTAssertNil(store.guide)
        store.showSearch = true
        settle()
        click(window, x: 20, y: window.frame.height / 2)
        XCTAssertFalse(store.showSearch, "nor does the search stay")
    }

    /// The project he is on and the first wave stand open. What he closed or opened stays so when he comes back.
    func testAFoldStaysAsHeLeftIt() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        let window = makeWindow(store)
        defer { window.close() }
        func says(_ words: String) -> Bool { heard(window).contains { $0.words.contains(words) } }
        func turn(_ page: GuidePage, _ folds: String...) throws {
            store.guide = page
            settle()
            for title in folds {
                let button = try XCTUnwrap(heard(window).first { $0.role == "AXButton" && $0.words.hasPrefix(title) }, title).frame
                click(window, x: button.midX, y: button.midY)
            }
        }
        // A step of the first project, and a firm of the first wave and of the second.
        let step = "Two more columns", first = "Reads projects first, marks later.", second = "Two rounds of coding."
        try turn(.projects)
        XCTAssertTrue(says(step))
        try turn(.projects, "Bus delays")
        XCTAssertFalse(says(step))
        try turn(.firms)
        XCTAssertEqual([says(first), says(second)], [true, false])
        try turn(.firms, "Wave 1", "Wave 2")
        XCTAssertEqual([says(first), says(second)], [false, true])
        store.show(.today)
        settle()
        try turn(.firms)
        XCTAssertEqual([says(first), says(second)], [false, true], "as he left them")
        try turn(.projects)
        XCTAssertFalse(says(step))
    }

    /// A week of the gauge opens in the pop-up, among all the others and with its goals.
    func testAWeekOfTheGaugeAndAllTheOthers() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        store.tab = .studying
        let window = makeWindow(store)
        defer { window.close() }
        func says(_ words: String) -> Bool { heard(window).contains { $0.words.contains(words) } }
        let last = try XCTUnwrap(store.d.reading(for: .studying)?.arcs.last)
        XCTAssertEqual(last.opens, .quantWeek(13))
        click(window, x: spot(last).x, y: spot(last).y)
        XCTAssertEqual(store.guide, .weeks(13))
        for words in ["The base", "Counting and first loops", "The second full test", "Test 2: all four, in one morning", "Interviews, then a decision"] { XCTAssertTrue(says(words), words) }
        XCTAssertFalse(says("Tick Two mock rounds, 45 minutes each"), "one week stands open")
        press(window, "Open Test 2: all four, in one morning")
        XCTAssertEqual(store.guide, .goal("w13-c"))
        XCTAssertTrue(says("Week 13"), "the list beside it is that week's")
        press(window, "Do this one now")
        XCTAssertEqual(store.quantGoal?.id, "w13-c")
    }

    /// An exam that is over is the last line of the page. It opens into the study plan as it was, which comes into view by itself.
    func testTheFinishedExamAtTheFoot() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00"), name = "Strength of Materials", lecture = "Lecture 6 · Beam deflection · 110 min"
        store.tab = .studying
        let window = makeWindow(store)
        defer { window.close() }
        window.setContentSize(NSSize(width: 1100, height: 600))
        settle()
        func says(_ words: String) -> Bool { heard(window).contains { $0.words.contains(words) } }
        let line = try row(window, name)
        XCTAssertGreaterThan(line.minY, 600, "out of the way")
        XCTAssertEqual(heard(window).filter { $0.role == "AXButton" && $0.frame.minY > line.maxY }.map(\.words), [], "nothing stands under it")
        XCTAssertFalse(says(lecture))
        // With the motion on, as he has it: the page glides there. macOS moves nothing while the display sleeps.
        store.prefs.motion = CGDisplayIsAsleep(CGMainDisplayID()) == 0
        store.quantFolds[FinishedExam.fold] = true
        settle(until: { heard(window).first { $0.words.hasPrefix(name) }.map { $0.frame.minY < 200 } ?? false })
        XCTAssertLessThan(try row(window, name).minY, 200)
        XCTAssertTrue(says(lecture))
        XCTAssertTrue(says("Past papers"))
        // A click on the line closes it.
        let open = try row(window, name)
        click(window, x: open.midX, y: open.midY)
        XCTAssertEqual(store.quantFolds[FinishedExam.fold], false)
        XCTAssertFalse(says(lecture))
    }

    /// Under the week stands the next one, and beside it the parts of the plan. Each opens the pop-up at its weeks.
    func testWhatComesAfterThisWeek() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        store.tab = .studying
        let window = makeWindow(store)
        defer { window.close() }
        window.setContentSize(NSSize(width: 1440, height: 1100))
        settle()
        press(window, "Week 6, from Mon 7 Dec: Random walks")
        XCTAssertEqual(store.guide, .weeks(6))
        for (part, week) in [("The base", 0), ("Speed", 5), ("Ready", 9), ("Interviews, then a decision", 14)] {
            store.guide = nil
            settle()
            let place = try row(window, part)
            click(window, x: place.midX, y: place.midY)
            XCTAssertEqual(store.guide, .weeks(week), part)
        }
        // The name of the part is in sight, above its first week. The list on the left has names of its own.
        window.setContentSize(NSSize(width: 1100, height: 600))
        store.guide = .weeks(9)
        settle()
        func top(_ words: String) throws -> CGFloat { try XCTUnwrap(heard(window).first { $0.words.hasPrefix(words) && $0.frame.minX >= 300 }, words).frame.minY }
        XCTAssertTrue((0...300).contains(try top("Ready")))
        XCTAssertGreaterThan(try top("Week 9"), try top("Ready"))
    }

    /// In the smallest window a week far down the list, or a part of a long note, comes into view by itself.
    func testThePopUpOpensWhereItIsAskedTo() throws {
        let store = Store(demoDay: "2026-12-01T08:12:00+01:00")
        store.tab = .studying
        let window = makeWindow(store)
        defer { window.close() }
        window.setContentSize(NSSize(width: 1100, height: 600))
        settle()
        func top(_ words: String) throws -> CGFloat { try XCTUnwrap(heard(window).first { $0.role == "AXButton" && $0.words.hasPrefix(words) }, words).frame.minY }
        store.guide = .weeks(nil)
        settle()
        XCTAssertGreaterThan(try top("Week 13"), 600, "out of sight")
        store.guide = .weeks(13)
        settle()
        XCTAssertLessThan(try top("Week 13"), 450)
        XCTAssertLessThan(try top("Open Test 2: all four, in one morning"), 600)
        // The link in another note, to a part of this one.
        let note = "Career/Quant/Quant plan.md"
        store.guide = .note(note)
        settle()
        press(window, "Open all")
        XCTAssertGreaterThan(try top("What can go wrong"), 600)
        store.guide = .firms
        settle()
        store.follow(URL(string: "\(Parse.noteScheme):Quant%20plan%23What%20can%20go%20wrong")!)
        settle()
        XCTAssertLessThan(try top("What can go wrong"), 450)
    }

    /// The cockpit covers the page: nothing under it answers, and what is asked for on the page comes into view.
    func testTheCockpitCoversThePage() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        window.setContentSize(NSSize(width: 1100, height: 600))
        store.showCockpit = true
        settle()
        let all = heard(window)
        XCTAssertFalse(all.contains { $0.words.hasPrefix("Customise") }, "VoiceOver does not hear the page under it")
        for word in ["Applied", "Written", "Done"] {
            let button = try XCTUnwrap(all.first { $0.words == word }, word)
            XCTAssertLessThanOrEqual(button.frame.maxY, 600, "\(word) is in view in the smallest window")
        }
        let ticked = store.d.focus.map(store.d.isDone)
        type(window, " ")
        XCTAssertEqual(store.d.focus.map(store.d.isDone), ticked, "Space does not tick a row that is out of sight")
        type(window, "\u{1B}")
        XCTAssertFalse(store.showCockpit, "Esc leaves it")
        // On a busy Mac the page takes the keyboard back a moment later.
        settle(until: { !store.showCockpit })
        type(window, " ")
        XCTAssertNotEqual(store.d.focus.map(store.d.isDone), ticked, "and the page has the keyboard again")
        store.showCockpit = true
        store.search()
        XCTAssertEqual([store.showCockpit, store.showSearch], [false, true])
        settle { window.firstResponder is NSTextView }
        XCTAssertTrue(window.firstResponder is NSTextView, "the search field has the keyboard, not the page")
        store.showCockpit = true
        XCTAssertFalse(store.showSearch)
        store.showCustomise = true
        XCTAssertFalse(store.showCockpit)
        store.showCockpit = true
        store.open(store.moves[0].shows)
        XCTAssertEqual([store.showCockpit, store.inspector != nil], [false, true])
        store.showCockpit = true
        store.show(.uni)
        XCTAssertFalse(store.showCockpit)
    }

    /// A tab opens at its top, also when the page before it was scrolled down. The wheel does not reach a window off screen, so this scrolls from code;
    /// with the wheel, from the end of Finance to Today, it was tried in the app.
    func testATabOpensAtItsTop() throws {
        let store = Store()
        store.prefs.motion = true
        let window = makeWindow(store)
        defer { window.close() }
        window.setContentSize(NSSize(width: 1100, height: 600))
        settle()
        let page = try XCTUnwrap(scrollViews(in: window.contentView).max { $0.frame.width < $1.frame.width })
        let top = page.documentVisibleRect.minY
        for tab in [Tab.finance, .today, .year] {
            page.contentView.scroll(to: NSPoint(x: 0, y: max(0, (page.documentView?.frame.height ?? 0) - page.contentView.bounds.height)))
            page.reflectScrolledClipView(page.contentView)
            settle()
            XCTAssertGreaterThan(page.documentVisibleRect.minY, top + 50, "\(store.tab) can be scrolled")
            store.show(tab)
            settle { abs(page.documentVisibleRect.minY - top) < 1 }
            XCTAssertEqual(page.documentVisibleRect.minY, top, accuracy: 1, "\(tab)")
        }
    }

    /// The day under the pointer is the one on the page.
    func testThePointerReadsTheYear() throws {
        let store = Store()
        store.tab = .year
        let window = makeWindow(store)
        defer { window.close() }
        let dial = try XCTUnwrap(heard(window).first { $0.words.hasPrefix("The year 2026") }).frame
        for (across, down, day) in [(1.0, 0.0, "2026-04-02"), (0.0, 1.0, "2026-07-02")] {
            move(window, to: CGPoint(x: dial.midX + across * dial.width * 0.36, y: dial.midY + down * dial.height * 0.36))
            let pointed = try XCTUnwrap(store.yearDay), wanted = try XCTUnwrap(Parse.day(day, store.cal))
            XCTAssertLessThanOrEqual(abs(store.cal.days(from: wanted, to: pointed)), 2, day)
        }
        move(window, to: CGPoint(x: 20, y: 800))
        XCTAssertNil(store.yearDay)
    }

    /// In a narrow column the filters are one word beside the title, not a row under it.
    func testTheContactsFilterInANarrowWindow() throws {
        let store = Store()
        store.tab = .uni
        let window = makeWindow(store)
        defer { window.close() }
        XCTAssertTrue(heard(window).contains { $0.words.hasPrefix("Not contacted, ") }, "a wide window has room for all of them")
        window.setContentSize(NSSize(width: 1100, height: 600))
        settle()
        let all = heard(window)
        XCTAssertFalse(all.contains { $0.words.hasPrefix("Not contacted, ") })
        let title = try XCTUnwrap(all.first { $0.words == "Contacts" }).frame, filter = try XCTUnwrap(all.first { $0.words == "Showing All. Change it" }).frame
        XCTAssertEqual(title.midY, filter.midY, accuracy: 6)
        XCTAssertGreaterThan(filter.minX, title.maxX + 100)
    }

    func testATickInTheStepGrid() throws {
        let store = Store()
        store.tab = .uni
        let window = makeWindow(store)
        defer { window.close() }
        let card = store.d.uniCards[0], step = try XCTUnwrap(card.programme.items.last { !$0.done })
        let cell = try XCTUnwrap(heard(window).first { $0.words.hasPrefix("\(card.school): \(step.title)") }).frame
        click(window, x: cell.midX, y: cell.midY)
        // The last step is "Submitted": the card goes behind the open ones.
        let after = try XCTUnwrap(store.d.uniCards.first { $0.id == card.id })
        XCTAssertEqual(after.programme.items.first { $0.line == step.line }?.done, true)
        XCTAssertEqual(after.progress.done, card.progress.done + 1)
        XCTAssertNotEqual(store.d.uniCards[0].id, card.id)
    }

    func testAddingAProposalCanBeTakenBack() {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        let events = store.data.events.count
        press(window, "Add to calendar")
        XCTAssertEqual(store.d.toConfirm.count, 1)
        XCTAssertEqual(store.data.events.count, events + 1)
        press(window, "Undo")
        XCTAssertEqual(store.d.toConfirm.count, 2)
        XCTAssertEqual(store.data.events.count, events)
    }

    /// A section with nothing to show takes no room, not even the gap under it.
    func testAnEmptySectionLeavesNoHole() {
        func height(_ rows: [CGFloat]) -> CGFloat {
            NSHostingView(rootView: SectionRows(widths: rows.map { _ in TabLayout.rowWidth }, spacing: 40, rowSpacing: 44) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, height in Color.clear.frame(height: height) }
            }.frame(width: 900)).fittingSize.height
        }
        XCTAssertEqual(height([100, 100]), 244)
        XCTAssertEqual(height([100, 0, 100]), 244)
        XCTAssertEqual(height([0, 100]), 100)
    }

    private func scrollViews(in view: NSView?) -> [NSScrollView] {
        guard let view else { return [] }
        return ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
    }

    /// Customise: the eye hides a section of the tab, the arrow moves one, and Reset brings both back.
    func testHidingAndMovingASection() throws {
        let store = Store()
        store.tab = .system
        let window = makeWindow(store)
        defer { window.close() }
        store.showCustomise = true
        settle()
        // The sections are at the foot of the list.
        let list = try XCTUnwrap(scrollViews(in: window.contentView).min { $0.frame.width < $1.frame.width }), all = list.documentView?.frame.height ?? 0
        list.contentView.scroll(to: NSPoint(x: 0, y: max(0, all - list.contentView.bounds.height)))
        list.reflectScrolledClipView(list.contentView)
        settle()
        XCTAssertEqual(TabLayout.arranged(.system, .main, prefs: store.prefs.layouts["system"]).map(\.id), ["system.step", "system.history", "system.portfolio"])
        press(window, "Move Portfolio page up")
        XCTAssertEqual(TabLayout.arranged(.system, .main, prefs: store.prefs.layouts["system"]).map(\.id), ["system.step", "system.portfolio", "system.history"])
        press(window, "Hide Run history")
        XCTAssertEqual(TabLayout.arranged(.system, .main, prefs: store.prefs.layouts["system"]).map(\.id), ["system.step", "system.portfolio"])
        press(window, "Show Run history")
        press(window, "Reset layout")
        XCTAssertEqual(TabLayout.arranged(.system, .main, prefs: store.prefs.layouts["system"]).map(\.id), ["system.step", "system.history", "system.portfolio"])
    }

    func testClickingATabWordSwitchesTab() {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        // "Projects" in the bar across the top.
        click(window, x: 522, y: 26)
        XCTAssertEqual(store.tab, .projects)
    }

    /// The middle of an arc of the gauge, in design coordinates.
    private func spot(_ arc: GaugeReading.Arc) -> CGPoint {
        let t = Theme(look: .instrument), radius = PageGrid(CGSize(width: t.designSize.width, height: t.designSize.height - t.barHeight), t).gauge / 2
        let angle = (t.gaugeStart + t.gaugeSweep * (arc.start + arc.end) / 2) * .pi / 180
        return CGPoint(x: t.designSize.width / 2 + cos(angle) * radius * 0.755, y: t.barHeight + t.sp20 + radius + sin(angle) * radius * 0.755)
    }

    /// A date on the gauge opens what it stands for, without the pointer having moved over it first.
    func testClickingADateOnTheGaugeOpensIt() throws {
        let store = Store()
        store.tab = .uni
        let window = makeWindow(store)
        defer { window.close() }
        let arc = try XCTUnwrap(store.d.reading(for: .uni)?.arcs.last)
        click(window, x: spot(arc).x, y: spot(arc).y)
        XCTAssertEqual(store.selection, arc.opens)
        XCTAssertTrue(store.inspectorOpen)
    }

    /// The pointer reads a date on the gauge, or in the list beside it; away from both, the gauge has its own words again.
    func testThePointerReadsTheGauge() throws {
        let store = Store()
        store.tab = .uni
        let window = makeWindow(store)
        defer { window.close() }
        let arcs = try XCTUnwrap(store.d.reading(for: .uni)?.arcs), first = try XCTUnwrap(arcs.first), last = try XCTUnwrap(arcs.last)
        let row = CGPoint(x: 1200, y: 130), nowhere = CGPoint(x: 20, y: 800)
        move(window, to: spot(last))
        XCTAssertEqual(store.pointed, last.id)
        // Straight from the gauge to the first row: the row has the word.
        move(window, to: row)
        XCTAssertEqual(store.pointed, first.id)
        move(window, to: spot(last))
        XCTAssertEqual(store.pointed, last.id)
        move(window, to: nowhere)
        XCTAssertNil(store.pointed)
        move(window, to: spot(last))
        move(window, to: nil)
        XCTAssertNil(store.pointed)
    }

    func testDismissingAProposalIsAMemoryOnlyClickInDemo() throws {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        let file = DemoVault.url.appendingPathComponent(VaultData.decisionsFile)
        let before = try Data(contentsOf: file)
        XCTAssertEqual(store.d.toConfirm.count, 2)
        // "Dismiss" on the confirmation card in the right rail.
        click(window, x: 1111, y: 580)
        XCTAssertEqual(store.d.toConfirm.map(\.id), ["confirm-tick-pulsewave"])
        XCTAssertEqual(try Data(contentsOf: file), before, "Demo mode must never write to disk")
    }

    private func fields(in view: NSView?) -> [NSTextField] {
        guard let view else { return [] }
        return (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
    }

    /// A name typed for one student and not confirmed is saved to that student, never to the next one opened.
    func testAHalfTypedFieldStaysWithItsStudent() throws {
        let store = Store()
        store.tab = .tutoring
        let window = makeWindow(store)
        defer { window.close() }
        store.open(.student("AB"))
        settle()
        let parent = try XCTUnwrap(fields(in: window.contentView).first { $0.stringValue == "Marta" }, "the Parent field")
        XCTAssertTrue(window.makeFirstResponder(parent))
        settle()
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.selectAll(nil)
        editor.insertText("Marta Ruiz", replacementRange: editor.selectedRange())
        settle()
        store.open(.student("CD"))
        settle()
        XCTAssertEqual(store.data.tutoring.contacts["AB"]?.parent, "Marta Ruiz")
        XCTAssertEqual(store.data.tutoring.contacts["CD"]?.parent, "Javier")
    }
}
