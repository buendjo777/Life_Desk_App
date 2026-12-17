import SwiftUI
import WebKit

/// The launch sequence (`web/intro.html`, shared with the web copy) in a web view over the pager.
/// The app hands it its words and the picture of a circuit board as data; its shader loads from beside it, never from the network.
/// It asks where the title's first word stands (`aim`), so its own word can land there, and says when that word leaves (`reveal`)
/// and when it is over (`done`); then StoryView removes it, so nothing keeps running.
/// Any click, key or scroll inside it skips to the end.
struct IntroScene: NSViewRepresentable {
    /// The page's own dark, so the window is dark from the first frame.
    static let night = Color(.sRGB, red: 0.016, green: 0.024, blue: 0.051)

    let intro: Story.Intro
    let picture: String?
    let title: () -> CGRect
    let reveal: () -> Void
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(title: title, reveal: reveal, done: done) }

    func makeNSView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "intro")
        let image = picture.flatMap { try? Data(contentsOf: Resources.picture($0)) }.map { "data:image/jpeg;base64,\($0.base64EncodedString())" } ?? ""
        let words = ["line": intro.line, "word": intro.word, "image": image]
        let json = (try? JSONSerialization.data(withJSONObject: words)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        controller.addUserScript(WKUserScript(source: "window.INTRO = \(json);", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        let view = WKWebView(frame: .zero, configuration: configuration)
        // Transparent, so the story shows through as the word leaves.
        view.setValue(false, forKey: "drawsBackground")
        view.setAccessibilityElement(false)
        let page = Resources.intro
        if image.isEmpty || !FileManager.default.fileExists(atPath: page.path) {
            DispatchQueue.main.async { context.coordinator.finish() }
        } else {
            view.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
            // Keys go to the page, so any key skips.
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "intro")
        view.stopLoading()
    }

    @MainActor final class Coordinator: NSObject, WKScriptMessageHandler {
        private let title: () -> CGRect
        private let reveal: () -> Void
        private let done: () -> Void
        private var revealed = false
        private var finished = false

        init(title: @escaping () -> CGRect, reveal: @escaping () -> Void, done: @escaping () -> Void) {
            self.title = title
            self.reveal = reveal
            self.done = done
        }

        func finish() {
            if !revealed { revealed = true; reveal() }
            if !finished { finished = true; done() }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if body["aim"] as? Bool == true {
                let place = title()
                if place.width > 0 {
                    message.webView?.evaluateJavaScript("window.postMessage({ title: [\(place.minX), \(place.minY), \(place.width), \(place.height)] }, '*')")
                }
            }
            if body["reveal"] as? Bool == true, !revealed { revealed = true; reveal() }
            if body["done"] as? Bool == true { finish() }
        }
    }
}
