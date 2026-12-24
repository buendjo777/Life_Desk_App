import SwiftUI

// Small shared controls: chips, buttons, counted tabs, badges, progress bars, empty states.

/// A capsule chip, tinted with its accent. Status chips always say the status in words.
public struct Chip: View {
    @Environment(\.theme) private var t
    let text: String
    var accent: Accent = .neutral
    /// On a selected (focus) row the chip sits on a dark wash instead of a tint.
    var onAccent = false

    public init(text: String, accent: Accent = .neutral, onAccent: Bool = false) {
        self.text = text
        self.accent = accent
        self.onAccent = onAccent
    }

    public var body: some View {
        if t.isInstrument { lamp } else { capsule }
    }

    /// The instrument look: a warning lamp and its word. Neutral states have no lamp.
    private var lamp: some View {
        HStack(spacing: t.sp6) {
            if accent != .neutral, accent != .info {
                Circle().fill(onAccent ? t.onSelection : t.fill(accent)).frame(width: t.sp6, height: t.sp6)
            }
            Text(verbatim: text).style(\.chip, onAccent ? \.onSelection : accent == .neutral || accent == .info ? \.inkMuted : \.ink).lineLimit(1)
        }
        .fixedSize()
    }

    private var capsule: some View {
        Text(verbatim: text)
            .style(\.chip, onAccent ? \.onAccent : \.ink)
            .lineLimit(1)
            .padding(.horizontal, t.sp8 + t.hairline)
            .padding(.vertical, t.sp4)
            .background(onAccent ? t.onAccent.opacity(t.onAccentWash) : t.tint(accent), in: Capsule())
            .fixedSize()
    }
}

/// Primary: a `primary` capsule. Secondary: an outlined capsule.
public struct DeskButtonStyle: ButtonStyle {
    public enum Kind { case primary, secondary }
    @Environment(\.theme) private var t
    @Environment(\.isEnabled) private var isEnabled
    var kind: Kind = .primary

    public init(kind: Kind = .primary) { self.kind = kind }

    @ViewBuilder public func makeBody(configuration: Configuration) -> some View {
        if t.isInstrument { PlateButton(configuration: configuration, primary: kind == .primary) } else { capsule(configuration) }
    }

    private func capsule(_ configuration: Configuration) -> some View {
        configuration.label
            .style(\.smallStrong, kind == .primary ? \.onPrimary : \.ink)
            .lineLimit(1)
            .padding(.horizontal, t.sp16 - t.hairline)
            .padding(.vertical, t.sp8)
            .background(kind == .primary ? t.primary : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(kind == .primary ? .clear : t.line, lineWidth: t.hairline))
            .opacity(!isEnabled ? t.pastOpacity : configuration.isPressed ? t.captionOpacity : 1)
            .contentShape(Capsule())
    }
}

/// The instrument look's button: a small plate. The main one is solid; the others light up under the pointer.
private struct PlateButton: View {
    @Environment(\.theme) private var t
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inverted) private var inverted
    @State private var hovering = false
    let configuration: ButtonStyleConfiguration
    let primary: Bool

    private var plate: Color {
        if primary { return t.primary.opacity(hovering ? t.captionOpacity + t.onAccentWash : 1) }
        if inverted { return t.onSelection.opacity(hovering ? t.onAccentWash * 2 : t.onAccentWash) }
        return hovering ? t.line : t.raised
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.radiusNav)
        configuration.label
            .style(\.smallStrong, primary ? \.onPrimary : inverted ? \.onSelection : \.ink)
            .lineLimit(1)
            .padding(.horizontal, t.sp12)
            .padding(.vertical, t.sp6 + t.hairline)
            .background(plate, in: shape)
            .opacity(!isEnabled ? t.pastOpacity : configuration.isPressed ? t.captionOpacity : 1)
            .contentShape(shape)
            .onHover { hovering = $0 }
            .deskAnimation(hovering)
    }
}

public extension ButtonStyle where Self == DeskButtonStyle {
    static var deskPrimary: DeskButtonStyle { DeskButtonStyle(kind: .primary) }
    static var deskSecondary: DeskButtonStyle { DeskButtonStyle(kind: .secondary) }
}

/// A 44 pt round `control` button with a symbol. Always carries a VoiceOver label.
public struct IconButton: View {
    @Environment(\.theme) private var t
    @Environment(\.liquidActive) private var liquidActive
    @Environment(\.motionOn) private var motionOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the button's work is doing: turning while it runs, then a tick for a moment.
    public enum Progress { case idle, busy, done }
    let symbol: String
    let label: String
    let progress: Progress
    let action: () -> Void

    @State private var started = Date()
    @State private var hovering = false

    public init(symbol: String, label: String, progress: Progress = .idle, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.progress = progress
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            let turning = progress == .busy && motionOn && !reduceMotion
            let icon = Image(systemName: progress == .done ? "checkmark" : symbol)
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: t.symbol, weight: .semibold))
                .foregroundStyle(progress == .done ? t.good : t.panelText)
                .animation(reduceMotion ? nil : .easeOut(duration: t.motion), value: progress)
            // The angle comes from the clock, not from a repeating animation: those kept turning after the work ended.
            TimelineView(.animation(paused: !turning)) { frame in
                icon.rotationEffect(.degrees(turning ? Self.angle(at: frame.date, since: started, turn: t.turn) : 0))
            }
                .onChange(of: turning, initial: true) { if turning { started = Date() } }
                .frame(width: t.iconButton, height: t.iconButton)
                .background(liquidActive || (t.isInstrument && !hovering) ? .clear : t.control, in: Circle())
                .overlay(Circle().strokeBorder(liquidActive || t.isInstrument ? .clear : t.panelBorder, lineWidth: t.hairline))
                .liquid(in: Circle())
                .onHover { hovering = $0 }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    /// Degrees turned after `since`, one full turn every `turn` seconds.
    static func angle(at now: Date, since start: Date, turn: Double) -> Double {
        max(0, now.timeIntervalSince(start)).truncatingRemainder(dividingBy: turn) / turn * 360
    }
}

/// Capsule tabs with counts, e.g. "Focus 3 · Due 4 · Leftovers 3".
public struct CountedTabs<ID: Hashable>: View {
    public struct Item: Identifiable {
        public let id: ID
        let title: String
        var count: Int?

        public init(id: ID, title: String, count: Int? = nil) {
            self.id = id
            self.title = title
            self.count = count
        }
    }

    @Environment(\.theme) private var t
    @Environment(\.liquidActive) private var liquidActive
    @Namespace private var drops
    let items: [Item]
    @Binding var selection: ID

    public init(items: [Item], selection: Binding<ID>) {
        self.items = items
        _selection = selection
    }

    public var body: some View {
        LiquidContainer(spacing: t.sp6) {
        HStack(spacing: t.isInstrument ? t.sp2 : t.sp6) {
            ForEach(items) { item in
                let active = item.id == selection
                Button {
                    selection = item.id
                } label: {
                    HStack(spacing: t.sp4) {
                        Text(verbatim: item.title)
                        if let count = item.count {
                            // A muted count is as pale as text may be.
                            Text(verbatim: String(count)).opacity(t.isInstrument && !active ? 1 : t.captionOpacity)
                        }
                    }
                    .style(\.chip, t.isInstrument ? (active ? \.ink : \.inkMuted) : active ? \.onPrimary : \.ink)
                    .padding(.horizontal, t.sp10)
                    .padding(.vertical, t.sp4 + t.hairline)
                    .background(active && !liquidActive ? (t.isInstrument ? t.raised : t.primary) : .clear, in: Capsule())
                    .overlay(Capsule().strokeBorder(active || t.isInstrument ? .clear : t.line, lineWidth: t.hairline))
                    // With Liquid Glass, the chosen tab is one tinted drop that slides to the next.
                    .modifier(TabDrop(active: active && liquidActive, tint: t.primary, namespace: drops))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: item.count.map { "\(item.title), \($0)" } ?? item.title))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        }
        .fixedSize()
        .deskAnimation(selection)
    }
}

/// The choice of `CountedTabs` where they do not fit: the chosen one, which opens the rest.
public struct CountedMenu<ID: Hashable>: View {
    @Environment(\.theme) private var t
    @Environment(\.offscreen) private var offscreen
    let items: [CountedTabs<ID>.Item]
    let quiet: Bool
    @Binding var selection: ID

    /// `quiet`: a setting beside something that matters more.
    public init(items: [CountedTabs<ID>.Item], quiet: Bool = false, selection: Binding<ID>) {
        self.items = items
        self.quiet = quiet
        _selection = selection
    }

    public var body: some View {
        let chosen = items.first { $0.id == selection }
        let face = HStack(spacing: t.sp4) {
            Text(verbatim: chosen?.title ?? "")
            if let count = chosen?.count { Text(verbatim: String(count)).opacity(t.captionOpacity) }
            Image(systemName: "chevron.down").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.inkMuted)
        }
        .style(\.chip, quiet ? \.inkMuted : \.ink)
        .contentShape(Rectangle())
        if offscreen {
            face
        } else {
            Menu {
                ForEach(items) { item in
                    let words = item.count.map { "\(item.title), \($0)" } ?? item.title
                    Button { selection = item.id } label: {
                        if item.id == selection { Label(words, systemImage: "checkmark") } else { Text(verbatim: words) }
                    }
                }
            } label: { face }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(Text(verbatim: "Showing \(chosen?.title ?? "nothing"). Change it"))
        }
    }
}

/// A round badge: a symbol or initials on an accent tint.
public struct Badge: View {
    public enum Content {
        case symbol(String)
        case initials(String)
    }

    @Environment(\.theme) private var t
    let content: Content
    var accent: Accent = .neutral
    var small = false
    /// On a selected (focus) row.
    var onAccent = false
    /// A category colour instead of an accent: the symbol in it, on its tint.
    var hue: Color?

    public init(content: Content, accent: Accent = .neutral, small: Bool = false, onAccent: Bool = false, hue: Color? = nil) {
        self.content = content
        self.accent = accent
        self.small = small
        self.onAccent = onAccent
        self.hue = hue
    }

    public var body: some View {
        let size = small ? t.badgeSmall : t.badge
        Group {
            switch content {
            case .symbol(let name):
                Image(systemName: name).font(.system(size: small ? t.symbolSmall + t.sp2 : t.symbol, weight: .medium))
            case .initials(let text):
                Text(verbatim: text).style(\.chip)
            }
        }
        .foregroundStyle(onAccent ? t.onSelection : hue ?? (t.isInstrument && accent != .good ? t.inkMuted : t.isInstrument ? t.good : t.ink))
        .frame(width: size, height: size)
        .background(ground, in: Circle())
        .accessibilityHidden(true)
    }
}

private extension Badge {
    /// Behind the symbol. The instrument look gives one only to initials.
    var ground: Color {
        if t.isInstrument, case .symbol = content { return .clear }
        if onAccent { return t.onSelection.opacity(t.onAccentWash) }
        return hue.map { $0.opacity(t.hueWash) } ?? t.tint(accent)
    }
}

/// An 8 pt capsule track with an accent fill.
public struct ProgressBar: View {
    @Environment(\.theme) private var t
    /// 0…1.
    let value: Double
    var accent: Accent = .good
    /// On an accent card the track and fill are drawn in the card's ink.
    var onCard = false

    public init(value: Double, accent: Accent = .good, onCard: Bool = false) {
        self.value = value
        self.accent = accent
        self.onCard = onCard
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(t.isInstrument ? (onCard ? t.onSelection.opacity(t.onAccentWash) : t.inkFaint) : onCard ? t.onAccent.opacity(t.onAccentWash + t.onAccentWash) : t.line)
                FilledIn(max(0, min(1, value))) { shown in
                    Capsule()
                        .fill(t.isInstrument ? (onCard ? t.onSelection : accent == .alert ? t.alert : t.ink) : onCard ? t.onAccent.opacity(t.onAccentBlock) : t.fill(accent))
                        .frame(width: shown * proxy.size.width)
                }
            }
        }
        .frame(height: t.track)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(Text(verbatim: "\(Int((value * 100).rounded())) percent"))
    }
}

/// A labelled progress bar: label on the left, value on the right.
public struct LabelledProgress: View {
    @Environment(\.theme) private var t
    let label: String
    let value: Double
    let valueText: String
    var accent: Accent = .good

    public init(label: String, value: Double, valueText: String, accent: Accent = .good) {
        self.label = label
        self.value = value
        self.valueText = valueText
        self.accent = accent
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: t.sp6) {
            HStack {
                Text(verbatim: label).style(\.smallStrong, \.ink)
                Spacer()
                Text(verbatim: valueText).style(\.small, \.inkMuted)
            }
            ProgressBar(value: value, accent: accent)
        }
    }
}

/// One muted line plus a hint, e.g. "No exam set — add one in desk/settings.json."
public struct EmptyState: View {
    @Environment(\.theme) private var t
    let line: String
    var hint: String?

    public init(line: String, hint: String? = nil) {
        self.line = line
        self.hint = hint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: t.sp4) {
            Text(verbatim: line).style(\.body, \.inkMuted)
            if let hint {
                Text(verbatim: hint).style(\.small, \.inkMuted)
            }
        }
        .padding(.horizontal, t.isInstrument ? 0 : t.sp12)
        .padding(.vertical, t.sp12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(t.isInstrument ? .clear : t.surface.opacity(t.pastOpacity), in: RoundedRectangle(cornerRadius: t.radiusRow))
        .overlay(alignment: .top) { if t.isInstrument { Rectangle().fill(t.line).frame(height: t.hairline) } }
    }
}

/// A section title with optional controls on the right.
public struct SectionHeader<Trailing: View>: View {
    @Environment(\.theme) private var t
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    public init(title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        // Side by side when it fits; when the controls are too wide (Comfortable), they drop under the title.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp10) {
                titles
                Spacer(minLength: t.sp8)
                trailing
            }
            VStack(alignment: .leading, spacing: t.sp8) {
                HStack(alignment: .firstTextBaseline, spacing: t.sp10) { titles }
                trailing
            }
        }
        .frame(maxWidth: .infinity, minHeight: t.sp32, alignment: .leading)
    }

    @ViewBuilder private var titles: some View {
        Text(verbatim: title).style(\.section, \.ink).lineLimit(1).fixedSize()
        if let subtitle {
            Text(verbatim: subtitle).style(\.small, \.inkMuted).lineLimit(1)
        }
    }
}

public extension SectionHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A scroll view on screen; plain content in offscreen snapshots, where scroll views cannot be drawn.
public struct Scroller<Content: View>: View {
    @Environment(\.offscreen) private var offscreen
    @ViewBuilder var content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        if offscreen {
            // As tall as a scroll view: what it is given, or all of its content when nothing limits it.
            content.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
        } else {
            ScrollView(.vertical, showsIndicators: false) { content }
        }
    }
}

/// A raised panel: the inspector, confirm cards, popovers. The only surfaces with a soft shadow.
struct RaisedPanel: ViewModifier {
    @Environment(\.theme) private var t
    var radius: CGFloat?
    var shadow = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? t.radiusPanel)
        // A panel with a shadow floats over other content, so it is opaque; the rest are glass.
        // Only the plate throws the shadow: on the whole panel, every word in it would throw its own.
        content
            .background {
                shape.fill(shadow ? t.floating : t.isInstrument ? t.surface : t.raised)
                    .shadow(color: .black.opacity(shadow ? t.shadowOpacity : 0), radius: shadow ? t.shadowRadius : 0, y: shadow ? t.shadowY : 0)
            }
            .overlay {
                if t.isInstrument {
                    shape.strokeBorder(shadow ? t.line : .clear, lineWidth: t.hairline)
                } else {
                    shape.strokeBorder(LinearGradient(colors: [t.glassEdge, t.line], startPoint: .top, endPoint: .bottom), lineWidth: t.hairline)
                }
            }
    }
}

public extension View {
    func raisedPanel(radius: CGFloat? = nil, shadow: Bool = false) -> some View {
        modifier(RaisedPanel(radius: radius, shadow: shadow))
    }
}

/// The page under an open panel, stepped back. A click on it closes the panel; for the keyboard and VoiceOver there are Escape and the cross.
/// A button and not a tap: the desk takes the keyboard as a whole, and inside a view that does, a tap on a plain colour goes unheard.
public struct SteppedBack: View {
    private struct Still: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label }
    }

    @Environment(\.theme) private var t
    private let close: () -> Void

    public init(close: @escaping () -> Void) { self.close = close }

    public var body: some View {
        Button(action: close) { t.canvas.opacity(t.captionOpacity).contentShape(Rectangle()) }
            .buttonStyle(Still()).focusable(false).accessibilityHidden(true)
    }
}

/// The chosen tab's drop of Liquid Glass, shared by every tab so it moves between them.
private struct TabDrop: ViewModifier {
    let active: Bool
    let tint: Color
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if active {
            content.liquid(in: Capsule(), tint: tint, id: "chosen", namespace: namespace)
        } else {
            content
        }
    }
}
