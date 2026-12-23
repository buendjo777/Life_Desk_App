import XCTest
import SwiftUI
import DeskKit
@testable import AboutJose

/// The story file, and the one thing snapshots cannot show: that the scroll view, the keys and the rail move together.
@MainActor
final class StoryTests: XCTestCase {
    private func story() throws -> Story {
        try Resources.loadStory().get()
    }

    func testTheStoryFileDecodesAndEveryChapterHasAName() throws {
        let story = try story()
        XCTAssertFalse(story.name.isEmpty)
        for chapter in Chapter.allCases { XCTAssertFalse(story.rail(chapter).isEmpty) }
        XCTAssertEqual(story.thesis.stations.map(\.kind), ["signal", "transform", "generator", "classifier"])
        // Every thesis figure the story names is in the repo.
        for name in story.thesis.transform.images + story.thesis.generator.epochs.map(\.file) {
            XCTAssertTrue(FileManager.default.fileExists(atPath: Resources.thesis(name).path), name)
        }
    }

    /// Links are https, or mailto with one plain address, and every Desk screen the story names exists in both schemes.
    func testLinksAreHttpsAndScreensExist() throws {
        let story = try story()
        XCTAssertNotNil(Web.url(story.thesis.repoUrl))
        XCTAssertNotNil(Web.url(story.desk.repoUrl))
        XCTAssertNil(Web.url("file:///etc/passwd"))
        XCTAssertNil(Web.url("http://example.com"))
        XCTAssertNil(Web.url("javascript:alert(1)"))
        XCTAssertNotNil(Web.url("mailto:someone@example.com"))
        XCTAssertNil(Web.url("mailto:someone@example.com?subject=Hi"))
        XCTAssertNil(Web.url("mailto:someone@example.com,other@example.com"))
        for contact in story.next.contact where !contact.url.isEmpty { XCTAssertNotNil(Web.url(contact.url), contact.label) }
        for file in story.desk.screens.compactMap(\.file) {
            for dark in [false, true] { XCTAssertTrue(FileManager.default.fileExists(atPath: Resources.screen(file, dark: dark).path), file) }
        }
        // Students and earnings stay out, invented ones too.
        XCTAssertEqual(story.desk.screens.filter { $0.file == nil }.map(\.label), ["Tutoring", "History"])
    }

    /// The web copy in docs/ carries the same words as the app. If this fails, run scripts/build-web.sh.
    func testTheWebCopyHasTheCurrentStory() throws {
        let root = Resources.story.deletingLastPathComponent().deletingLastPathComponent()
        let web = root.appendingPathComponent("docs/page/data.js")
        guard FileManager.default.fileExists(atPath: web.path) else { throw XCTSkip("docs/ has not been built") }
        let page = try String(contentsOf: web, encoding: .utf8)
        let words = try String(contentsOf: Resources.story, encoding: .utf8)
        XCTAssertTrue(page.contains(words), "docs/page/data.js is older than about/story.json")
        for palette in Palette.allCases { XCTAssertTrue(page.contains("\"\(palette.rawValue)\""), palette.rawValue) }
    }

    /// The 3D portfolio online is the one in web/world/. If this fails, run python3 scripts/worlds.py docs.
    func testTheWebsiteHasTheCurrentWorlds() throws {
        let root = Resources.story.deletingLastPathComponent().deletingLastPathComponent(), files = FileManager.default
        let made = root.appendingPathComponent("web/world"), live = root.appendingPathComponent("docs")
        guard files.fileExists(atPath: live.path) else { throw XCTSkip("docs/ has not been built") }
        for folder in ["", "pack", "shots"] {
            for name in try files.contentsOfDirectory(atPath: made.appendingPathComponent(folder).path) where name.hasSuffix(".js") || name.hasSuffix(".jpg") {
                let path = folder.isEmpty ? name : "\(folder)/\(name)"
                XCTAssertTrue(files.contentsEqual(atPath: made.appendingPathComponent(path).path, andPath: live.appendingPathComponent(path).path), "docs/\(path) is not the one in web/world/")
            }
        }
        // Every script a chapter asks for is there.
        for name in try files.contentsOfDirectory(atPath: live.path) where name.hasSuffix(".html") {
            let page = try String(contentsOf: live.appendingPathComponent(name), encoding: .utf8)
            for part in page.components(separatedBy: "src=\"").dropFirst() {
                let file = String(part.prefix { $0 != "\"" && $0 != "?" })
                XCTAssertTrue(files.fileExists(atPath: live.appendingPathComponent(file).path), "\(name) asks for \(file)")
            }
        }
    }

    func testTheTideRisesWithTheChapters() throws {
        let reader = Reader(story: try story())
        XCTAssertEqual(reader.progress, 0)
        reader.step(-1)
        XCTAssertEqual(reader.chapter, .opening)
        for _ in Chapter.allCases { reader.step(1) }
        XCTAssertEqual(reader.chapter, .next)
        XCTAssertEqual(reader.progress, 1)
        XCTAssertTrue(reader.isLast)
    }

    /// The carousel stops at both ends, and leaving the chapter closes an open bench.
    func testTheCarouselTurnsAndCloses() throws {
        let reader = Reader(story: try story())
        let count = reader.story.icai.projects.count
        XCTAssertEqual(count, 3)
        XCTAssertEqual(Set(reader.story.icai.projects.map(\.kind)), ["ultrasound", "biosignal", "balance"])
        for project in reader.story.icai.projects { XCTAssertEqual(project.bench.labels.count, project.bench.captions.count, project.kind) }
        for _ in 0..<5 { reader.turnProject(1) }
        XCTAssertEqual(reader.project, count - 1)
        for _ in 0..<5 { reader.turnProject(-1) }
        XCTAssertEqual(reader.project, 0)
        reader.chapter = .icai
        reader.projectOpen = true
        reader.chapter = .desk
        XCTAssertFalse(reader.projectOpen)
    }

    /// The balance toy: pushed with the loop on, it comes back upright; with the loop off, it falls.
    func testTheBalanceToyRecoversOnlyWithItsController() {
        func tilt(controller: Bool) -> Double {
            let model = BalanceModel()
            var now = Date(timeIntervalSinceReferenceDate: 0)
            model.advance(to: now, controller: controller, selfPush: false)
            model.push()
            for _ in 0..<240 {
                now += 1.0 / 60
                model.advance(to: now, controller: controller, selfPush: false)
            }
            return abs(model.tilt)
        }
        XCTAssertLessThan(tilt(controller: true), 0.05)
        XCTAssertGreaterThan(tilt(controller: false), 1.2)
    }

    /// The filters on the biosignal bench each take something out of the trace.
    func testEachFilterCleansTheTrace() {
        func roughness(_ filters: Set<Int>) -> Double {
            stride(from: 0.0, to: 3, by: 0.002).map { abs(BenchSignal.biosignal(filters: filters, at: $0) - BenchSignal.muscle(at: $0)) }.reduce(0, +)
        }
        XCTAssertEqual(roughness([0, 1, 2]), 0, accuracy: 1e-9)
        XCTAssertGreaterThan(roughness([]), roughness([0]))
        XCTAssertGreaterThan(roughness([0]), roughness([0, 1]))
        XCTAssertGreaterThan(roughness([0, 1]), roughness([0, 1, 2]))
    }

    /// The illustration: a normal rhythm is evenly spaced, atrial fibrillation is not.
    func testTheRhythmsDiffer() {
        func gaps(_ rhythm: Rhythm) -> [Double] {
            let spikes = rhythm.spikes(from: 0, to: 6)
            return zip(spikes.dropFirst(), spikes).map { (($0 - $1) * 100).rounded() / 100 }
        }
        XCTAssertEqual(Set(gaps(.normal)).count, 1)
        XCTAssertGreaterThan(Set(gaps(.af)).count, 4)
        XCTAssertGreaterThan(Rhythm.normal.value(at: 0), 0.9)
    }

    /// The Desk demo: its camera glides without a jump and never leaves the screen, and whatever it clicks is in view.
    func testTheDeskDemoGlidesAndShowsWhatItClicks() throws {
        let desk = try story().desk
        let files = Set(desk.screens.compactMap(\.file))
        // One step per box of the diagram, and one for the line back.
        XCTAssertEqual(desk.demo.steps.count, desk.architecture.count + 1)
        for step in desk.demo.steps { XCTAssertTrue(files.contains(step.screen), step.screen) }
        var last = DemoShot(desk.demo.steps, time: 0).camera
        for frame in 1...Int(DemoShot.stepTime * 60) * desk.demo.steps.count * 2 {
            let shot = DemoShot(desk.demo.steps, time: Double(frame) / 60)
            for (now, before) in [(shot.camera.x, last.x), (shot.camera.y, last.y), (shot.camera.w, last.w)] {
                XCTAssertLessThan(abs(now - before), 0.04, "a jump at \(Double(frame) / 60) s")
            }
            XCTAssertGreaterThanOrEqual(min(shot.camera.x, shot.camera.y), -1e-9)
            XCTAssertLessThanOrEqual(max(shot.camera.x, shot.camera.y) + shot.camera.w, 1 + 1e-9)
            if shot.click > 0, shot.click < 1, let pointer = shot.pointer {
                let at = shot.camera.place(pointer, in: CGSize(width: 1, height: 1))
                XCTAssertTrue((0...1).contains(at.x) && (0...1).contains(at.y), "a click out of view at \(Double(frame) / 60) s")
            }
            last = shot.camera
        }
    }

    /// Stepping inside opens the screen the demo was on; its tabs go round; leaving the chapter closes it.
    func testSteppingInsideDesk() throws {
        let reader = Reader(story: try story(), chapter: .desk)
        reader.demo.jump(to: 2, part: 0.8)
        reader.openDesk()
        XCTAssertEqual(reader.story.desk.screens[reader.deskScreen].file, "today")
        reader.turnScreen(-1)
        XCTAssertEqual(reader.deskScreen, reader.story.desk.screens.count - 1)
        reader.turnScreen(1)
        XCTAssertEqual(reader.deskScreen, 0)
        reader.chapter = .thesis
        XCTAssertFalse(reader.deskOpen)
    }

    /// The demo runs only while its chapter is on screen and Desk is not open over it.
    func testTheDeskDemoPlaysOnlyWhileItIsWatched() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion keeps the demo still.")
        let reader = Reader(story: try story())
        let window = offscreen(reader)
        defer { window.close() }
        settle()
        XCTAssertFalse(reader.demo.playing)
        reader.chapter = .desk
        settle(1)
        XCTAssertTrue(reader.demo.playing)
        XCTAssertGreaterThan(reader.stage.width, 400, "the stage knows where it stands, for Desk to grow out of")
        reader.openDesk()
        settle(1)
        XCTAssertFalse(reader.demo.playing)
        reader.deskOpen = false
        settle()
        XCTAssertTrue(reader.demo.playing)
        reader.chapter = .tutoring
        settle()
        XCTAssertFalse(reader.demo.playing)
    }

    private func settle(_ seconds: Double = 0.6) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    /// The real view tree in a window nobody sees.
    private func offscreen(_ reader: Reader) -> NSWindow {
        let size = Theme().designSize
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = NSHostingView(rootView: StoryView().environment(reader).environment(\.colorScheme, .dark).environment(\.controlActiveState, .key))
        _ = NSApplication.shared
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        return window
    }

    /// The real view tree in an offscreen window: choosing a chapter scrolls to it, and scrolling changes the chapter.
    func testChoosingAChapterScrollsAndScrollingChoosesAChapter() throws {
        // SwiftUI animates the scroll on the display's refresh; with the display asleep the pager never moves.
        try XCTSkipIf(CGDisplayIsAsleep(CGMainDisplayID()) != 0, "The display is asleep: wake it to run this test.")
        let reader = Reader(story: try story())
        let window = offscreen(reader)
        defer { window.close() }
        settle()

        func find(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap(find).first
        }
        let scroll = try XCTUnwrap(window.contentView.flatMap(find), "the pager is a scroll view")
        let page = scroll.contentView.bounds.height
        XCTAssertEqual(page, Theme().designSize.height, accuracy: 1)
        XCTAssertEqual(scroll.documentView?.frame.height ?? 0, page * CGFloat(Chapter.allCases.count), accuracy: 1)

        // The rail, the keys and the menu all do this.
        reader.chapter = .desk
        settle(1.2)
        XCTAssertEqual(scroll.contentView.bounds.origin.y, page * CGFloat(Chapter.desk.rawValue), accuracy: 2)
        XCTAssertEqual(reader.chapter, .desk, "passing over Thesis on the way must not make it the chapter")

        // The trackpad does this.
        scroll.contentView.setBoundsOrigin(NSPoint(x: 0, y: page * CGFloat(Chapter.next.rawValue)))
        scroll.reflectScrolledClipView(scroll.contentView)
        settle(1.2)
        XCTAssertEqual(reader.chapter, .next)
    }
}
