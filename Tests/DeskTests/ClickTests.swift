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
        guard let view = window.contentView, let area = view.trackingAreas.first else { return }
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
        settle()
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
        settle()
        type(window, "a b\u{1B}")
        settle { !(window.firstResponder is NSTextView) }
        XCTAssertFalse(store.showSearch)
        XCTAssertTrue(store.query.isEmpty)
        type(window, " ")
        XCTAssertFalse(store.d.isDone(row))
    }

    func testClickingAnEmailRowOpensTheInspector() {
        let store = Store()
        let window = makeWindow(store)
        defer { window.close() }
        XCTAssertFalse(store.inspectorOpen)
        // The first row of "Important emails" in the 1440×900 design.
        click(window, x: 600, y: 505)
        XCTAssertEqual(store.selection, .row("email-1"))
        XCTAssertTrue(store.inspectorOpen)
    }

    /// The inspector grows out of the click, and slides in from the side when a key opened it.
    func testTheInspectorKnowsWhereTheClickWas() throws {
        let store = Store(), point = NSPoint(x: 857, y: 205)
        let click = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                                     context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        store.open(.row("email-1"), by: click)
        XCTAssertTrue(store.inspectorOpen)
        XCTAssertEqual(store.openedFrom, point)
        let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                                 characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        store.open(.row("email-1"), by: key)
        XCTAssertNil(store.openedFrom)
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
        store.open(.student("AB"), by: nil)
        settle()
        let parent = try XCTUnwrap(fields(in: window.contentView).first { $0.stringValue == "Marta" }, "the Parent field")
        XCTAssertTrue(window.makeFirstResponder(parent))
        settle()
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.selectAll(nil)
        editor.insertText("Marta Ruiz", replacementRange: editor.selectedRange())
        settle()
        store.open(.student("CD"), by: nil)
        settle()
        XCTAssertEqual(store.data.tutoring.contacts["AB"]?.parent, "Marta Ruiz")
        XCTAssertEqual(store.data.tutoring.contacts["CD"]?.parent, "Javier")
    }
}
