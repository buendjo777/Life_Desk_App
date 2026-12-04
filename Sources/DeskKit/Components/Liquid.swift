import SwiftUI

// Apple's Liquid Glass, used only where an app switches it on (`liquidGlass`) and the system can draw it (`liquidActive`).
// Everywhere else these change nothing, and the caller's own look stays.

/// Liquid Glass in a shape. `interactive`: it responds to the pointer. `id` and `namespace` let one drop move between places.
struct LiquidSurface<S: Shape>: ViewModifier {
    @Environment(\.liquidActive) private var active
    let shape: S
    var tint: Color?
    var interactive = true
    var id: String?
    var namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if active, #available(macOS 26, *) {
            let base = tint.map { SwiftUI.Glass.regular.tint($0) } ?? SwiftUI.Glass.regular
            if let id, let namespace {
                content.glassEffect(base.interactive(interactive), in: shape).glassEffectID(id, in: namespace)
            } else {
                content.glassEffect(base.interactive(interactive), in: shape)
            }
        } else {
            content
        }
    }
}

/// Groups Liquid Glass shapes so neighbours merge like drops and a moving one morphs. Plain content where Liquid Glass is off.
public struct LiquidContainer<Content: View>: View {
    @Environment(\.liquidActive) private var active
    let spacing: CGFloat
    let content: Content

    public init(spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if active, #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

public extension View {
    /// Liquid Glass in `shape` where the app switched it on; unchanged elsewhere.
    func liquid<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = true, id: String? = nil, namespace: Namespace.ID? = nil) -> some View {
        modifier(LiquidSurface(shape: shape, tint: tint, interactive: interactive, id: id, namespace: namespace))
    }
}
