import SwiftUI

// What an app tells the shared components about itself, through the environment.

private struct MotionOnKey: EnvironmentKey {
    static let defaultValue = true
}

private struct OffscreenKey: EnvironmentKey {
    static let defaultValue = false
}

private struct LiquidGlassKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// Hover lift, entrances and fill-ins play. An app sets it to false in snapshots or when the reader switches motion off.
    var motionOn: Bool {
        get { self[MotionOnKey.self] }
        set { self[MotionOnKey.self] = newValue }
    }

    /// The view is being drawn to an image, where scroll views cannot be drawn.
    var offscreen: Bool {
        get { self[OffscreenKey.self] }
        set { self[OffscreenKey.self] = newValue }
    }

    /// Use Apple's Liquid Glass (macOS 26) where a component offers it. Off by default, so Desk and every snapshot keep today's glass;
    /// AboutJose turns it on. Even when on, it is never drawn offscreen (`ImageRenderer` cannot draw it).
    var liquidGlass: Bool {
        get { self[LiquidGlassKey.self] }
        set { self[LiquidGlassKey.self] = newValue }
    }

    /// Liquid Glass is on, the view is on screen and the system can draw it.
    var liquidActive: Bool {
        guard liquidGlass, !offscreen else { return false }
        if #available(macOS 26, *) { return true }
        return false
    }
}

/// Draws a view to a PNG at twice its size, without a window. Both apps make their snapshots with it.
@MainActor
public enum Snapshot {
    public static func render(_ view: some View, scheme: ColorScheme, size: CGSize = Theme().designSize, to url: URL) throws {
        // `SNAPSHOT_SIZE=960x600` draws every snapshot at another window size, to check small windows.
        let size = ProcessInfo.processInfo.environment["SNAPSHOT_SIZE"].flatMap(Self.size) ?? size
        let renderer = ImageRenderer(
            content: view
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, scheme)
        )
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: url)
    }

    private static func size(_ text: String) -> CGSize? {
        let parts = text.split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }
}
