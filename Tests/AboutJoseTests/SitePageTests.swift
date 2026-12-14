import SwiftUI
import WebKit
import XCTest
@testable import AboutJose

/// The app shows the website's page: it loads whole, tells the app its chapter, and leaves only by safe links.
@MainActor
final class SitePageTests: XCTestCase {
    func testOnlyTheSitesOwnFilesAreServed() throws {
        let files = SiteFiles(root: Resources.site)
        XCTAssertNotNil(files.file(for: try XCTUnwrap(URL(string: "about-jose://site/index.html"))))
        XCTAssertNil(files.file(for: try XCTUnwrap(URL(string: "about-jose://site/../about/story.json"))))
        XCTAssertNil(files.file(for: try XCTUnwrap(URL(string: "about-jose://site/%2e%2e/about/story.json"))))
    }

    func testOnlyWebAndMailLinksOpenOutside() throws {
        XCTAssertTrue(SitePage.opensOutside(try XCTUnwrap(URL(string: "https://github.com"))))
        XCTAssertTrue(SitePage.opensOutside(try XCTUnwrap(URL(string: "mailto:a@b.com"))))
        XCTAssertFalse(SitePage.opensOutside(try XCTUnwrap(URL(string: "file:///etc/hosts"))))
    }

    func testThePageAndTheAppAgreeOnTheChapter() async throws {
        guard case .success(let story) = Resources.loadStory() else { return XCTFail("No story") }
        let reader = Reader(story: story)
        reader.asking = Asking { _, _ in throw CancellationError() }
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 1440, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SiteWindow().environment(reader))
        window.orderFrontRegardless()
        defer { window.close() }
        let page = try await web(in: window)
        let ready = "document.querySelectorAll('#rail button').length === 6 && !!document.querySelector('#look .tab')"
        for _ in 0..<100 where try await page.evaluateJavaScript(ready) as? Bool != true { try await Task.sleep(for: .milliseconds(100)) }
        let ask = try await page.evaluateJavaScript("document.querySelector('#look .tab')?.textContent") as? String
        XCTAssertEqual(ask, story.ask.button)
        let inApp = try await page.evaluateJavaScript("window.IN_APP === true && !document.getElementById('ask')") as? Bool
        XCTAssertEqual(inApp, true, "No chat inside the app")

        // The app asks for a chapter, and the page's rail is clicked (a window off screen draws no frames, so the scroll itself cannot be seen here).
        _ = try await page.evaluateJavaScript("window.went = -1; document.querySelectorAll('#rail button').forEach((b, i) => b.addEventListener('click', () => { window.went = i; })); 1")
        reader.chapter = .desk
        var went = -1
        for _ in 0..<60 where went != Chapter.desk.rawValue { try await Task.sleep(for: .milliseconds(100)); went = try await page.evaluateJavaScript("window.went") as? Int ?? -1 }
        XCTAssertEqual(went, Chapter.desk.rawValue)

        // The page's own button opens the panel.
        _ = try await page.evaluateJavaScript("document.querySelector('#look .tab').click()")
        for _ in 0..<20 where !reader.askOpen { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(reader.askOpen)
    }

    private func web(in window: NSWindow) async throws -> WKWebView {
        func search(_ view: NSView?) -> WKWebView? {
            guard let view else { return nil }
            return view as? WKWebView ?? view.subviews.lazy.compactMap(search).first
        }
        for _ in 0..<50 {
            if let found = search(window.contentView) { return found }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw CancellationError()
    }
}
