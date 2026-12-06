import SwiftUI
import AppKit

public extension View {
    /// The window opens inside the screen's free area, clear of the menu bar and the Dock, however big its default or saved size.
    func fitsScreen() -> some View {
        background(WindowFit())
    }
}

private struct WindowFit: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { FitView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class FitView: NSView {
        private var fitted = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, !fitted else { return }
            fitted = true
            // After SwiftUI has placed the window at its default or restored frame.
            DispatchQueue.main.async { [weak self] in self?.fit() }
        }

        private func fit() {
            guard let window, let free = (window.screen ?? NSScreen.main)?.visibleFrame,
                  !window.styleMask.contains(.fullScreen), !free.contains(window.frame)
            else { return }
            let size = CGSize(width: min(window.frame.width, free.width), height: min(window.frame.height, free.height))
            let origin = CGPoint(x: free.midX - size.width / 2, y: free.midY - size.height / 2)
            window.setFrame(CGRect(origin: origin, size: size), display: true)
        }
    }
}
