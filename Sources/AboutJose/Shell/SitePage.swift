import SwiftUI
import UniformTypeIdentifiers
import WebKit
import DeskKit

/// The window: the website's page version (`docs/page/`, bundled as `site/`), so the app and the website are always the same story.
/// Over it, the one thing the website does not have: "Ask the story".
struct SiteWindow: View {
    @Environment(Reader.self) private var reader
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let t = Theme(scheme: scheme, palette: reader.palette, solid: reduceTransparency || contrast == .increased)
        ZStack {
            SitePage(reader: reader, chapter: reader.chapter, askOpen: reader.askOpen)
                .accessibilityHidden(reader.askOpen)
            if reader.askOpen, let asking = reader.asking {
                AskPanel(asking: asking).transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: t.entrance), value: reader.askOpen)
        // The intro's own dark, so the window is dark from the first frame.
        .background(IntroScene.night)
        .ignoresSafeArea()
        .environment(\.theme, t)
        .environment(\.liquidGlass, true)
        .preferredColorScheme(reader.appearance.scheme)
    }
}

/// The page in a web view. Its files come from the app through a scheme of its own, never from the network; links open in the browser.
struct SitePage: NSViewRepresentable {
    let reader: Reader
    let chapter: Chapter
    let askOpen: Bool

    static let scheme = "about-jose"

    func makeCoordinator() -> Coordinator { Coordinator(reader: reader) }

    func makeNSView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "app")
        // The page leaves its chat and its visitor counter off when it sees this.
        controller.addUserScript(WKUserScript(source: "window.IN_APP = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.addUserScript(WKUserScript(source: Self.bridge(ask: reader.asking == nil ? nil : reader.story.ask.button), injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.setURLSchemeHandler(SiteFiles(root: Resources.site), forURLScheme: Self.scheme)
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        if let page = URL(string: "\(Self.scheme)://site/index.html") { view.load(URLRequest(url: page)) }
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        // Asked for from the Chapter menu or from an answer: the page goes there as if its rail had been clicked.
        if chapter != context.coordinator.shown {
            context.coordinator.shown = chapter
            view.evaluateJavaScript("document.querySelectorAll('#rail button')[\(chapter.rawValue)]?.click()")
        }
        // The keys go back to the story when the panel closes.
        if context.coordinator.asked, !askOpen { view.window?.makeFirstResponder(view) }
        context.coordinator.asked = askOpen
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "app")
        view.stopLoading()
    }

    /// Tells the app which chapter is on screen, and adds the "Ask the story" button beside the look controls.
    static func bridge(ask: String?) -> String {
        let label = ask.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) } ?? "null"
        return """
        (() => {
          const app = (message) => webkit.messageHandlers.app.postMessage(message);
          const rail = [...document.querySelectorAll("#rail button")];
          const tell = () => { const at = rail.findIndex((b) => b.getAttribute("aria-current") === "true"); if (at >= 0) app({ chapter: at }); };
          new MutationObserver(tell).observe(document.getElementById("rail"), { subtree: true, attributes: true, attributeFilter: ["aria-current"] });
          const label = \(label), look = document.getElementById("look");
          if (!label || !look) return;
          const button = document.createElement("button");
          button.type = "button"; button.className = "tab"; button.textContent = label; button.style.marginRight = "8px";
          button.onclick = () => app({ ask: true, palette: localStorage.getItem("palette"), scheme: localStorage.getItem("scheme") });
          look.prepend(button);
        })();
        """
    }

    /// What may leave the app: web pages and an email to write.
    static func opensOutside(_ url: URL) -> Bool { ["https", "mailto"].contains(url.scheme ?? "") }

    @MainActor final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        private let reader: Reader
        /// The chapter the page is on, as far as the app knows.
        var shown: Chapter
        var asked = false

        init(reader: Reader) {
            self.reader = reader
            shown = reader.chapter
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if let at = body["chapter"] as? Int, let chapter = Chapter(rawValue: at), chapter != shown {
                shown = chapter
                reader.chapter = chapter
            }
            if body["ask"] as? Bool == true {
                // The panel wears the colours chosen on the page.
                reader.palette = (body["palette"] as? String).flatMap(Palette.init(rawValue:)) ?? reader.palette
                reader.appearance = (body["scheme"] as? String).flatMap(Appearance.init(rawValue:)) ?? .system
                reader.askOpen = true
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if url.scheme == SitePage.scheme { return .allow }
            if action.navigationType == .linkActivated, SitePage.opensOutside(url) { NSWorkspace.shared.open(url) }
            return .cancel
        }

        /// A link that asks for a new window.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url, SitePage.opensOutside(url) { NSWorkspace.shared.open(url) }
            return nil
        }
    }
}

/// Hands the page its own files, and nothing outside their folder.
final class SiteFiles: NSObject, WKURLSchemeHandler {
    private let root: URL

    init(root: URL) { self.root = root.standardizedFileURL }

    func file(for url: URL) -> URL? {
        let file = root.appendingPathComponent(url.path).standardizedFileURL
        return file.path.hasPrefix(root.path + "/") ? file : nil
    }

    static func type(of file: URL) -> String {
        if file.pathExtension == "js" { return "text/javascript" }
        return UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, let file = file(for: url), let data = try? Data(contentsOf: file),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": Self.type(of: file), "Content-Length": String(data.count)]) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
