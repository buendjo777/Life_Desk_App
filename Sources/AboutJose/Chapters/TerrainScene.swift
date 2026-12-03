import SwiftUI
import WebKit
import DeskKit

/// The 3D scalogram scene (`web/terrain.html`, shared with the web copy) in a web view.
/// The app hands it the two pictures as data, so nothing loads from the network or from other files.
/// It stops drawing when the chapter is not being read, the window is in the background, or Reduce Motion is on.
struct TerrainScene: NSViewRepresentable {
    @Environment(\.motionOn) private var motionOn
    @Environment(\.sceneActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    let images: [String]
    let mix: Int
    let failed: () -> Void

    private var paused: Bool { !(motionOn && active && !reduceMotion && activeState != .inactive) }

    func makeCoordinator() -> Coordinator { Coordinator(failed: failed) }

    func makeNSView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "terrain")
        let pictures = images.map { name -> String in
            let data = (try? Data(contentsOf: Resources.thesis(name))) ?? Data()
            return "\"data:image/jpeg;base64,\(data.base64EncodedString())\""
        }
        controller.addUserScript(WKUserScript(source: "window.TERRAIN_IMAGES = [\(pictures.joined(separator: ","))];",
                                              injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.underPageBackgroundColor = NSColor(srgbRed: 0.016, green: 0.024, blue: 0.051, alpha: 1)
        view.setAccessibilityElement(false)
        context.coordinator.view = view
        context.coordinator.state = (mix, paused)
        if let html = try? String(contentsOf: Resources.terrain, encoding: .utf8), images.count == 2 {
            view.loadHTMLString(html, baseURL: nil)
        } else {
            DispatchQueue.main.async { failed() }
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.failed = failed
        context.coordinator.send(mix: mix, paused: paused)
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "terrain")
        view.stopLoading()
    }

    @MainActor final class Coordinator: NSObject, WKScriptMessageHandler {
        weak var view: WKWebView?
        var failed: () -> Void
        var state = (mix: 0, paused: true)
        private var ready = false

        init(failed: @escaping () -> Void) { self.failed = failed }

        func send(mix: Int, paused: Bool) {
            state = (mix, paused)
            guard ready else { return }
            view?.evaluateJavaScript("terrain({ mix: \(mix), paused: \(paused) })", completionHandler: nil)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if body["failed"] as? Bool == true { failed() }
            if body["ready"] as? Bool == true {
                ready = true
                send(mix: state.mix, paused: state.paused)
            }
        }
    }
}
