import SwiftUI

/// A stat card: a slab of glass with a title and figures. No ornament: its depth comes from light.
/// - a soft light on the glass that rests at the top corner and follows the pointer;
/// - a rim lit in the card's signal colour, which slides round the edge as the pointer moves;
/// - a shade towards the bottom, so the slab reads as thick.
public struct StatCard<Content: View>: View {
    @Environment(\.motionOn) private var motionOn
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The pointer's place over the card, -1…1 from its centre.
    @State private var pointer = CGSize.zero
    @State private var size = CGSize.zero
    let title: String
    var subtitle: String?
    let accent: Accent
    var tall = false
    @ViewBuilder var content: Content

    public init(title: String, subtitle: String? = nil, accent: Accent, tall: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.tall = tall
        self.content = content()
    }

    public var body: some View {
        if t.isInstrument { readout } else { slab }
    }

    /// The instrument look: no card. A hairline, the name, the figures.
    private var readout: some View {
        VStack(alignment: .leading, spacing: t.sp6) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                Text(verbatim: title).style(\.cardTitle, \.ink).lineLimit(1)
                if let subtitle { Text(verbatim: subtitle).style(\.small, \.inkMuted).lineLimit(1) }
            }
            content
        }
        .foregroundStyle(t.ink)
        .block()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    @ViewBuilder private var slab: some View {
        let outline = RoundedRectangle(cornerRadius: t.radiusCard)
        // Where the light falls, 0…1 across the card: the top corner at rest, the pointer on hover.
        let light = UnitPoint(x: t.lightRest.x + pointer.width * t.lightTravel, y: t.lightRest.y + pointer.height * t.lightTravel)
        VStack(alignment: .leading, spacing: t.sp16) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp10) {
                Text(verbatim: title).style(\.cardTitle).lineLimit(1)
                if let subtitle {
                    Text(verbatim: subtitle).style(\.small).opacity(t.captionOpacity).lineLimit(1)
                }
            }
            content
        }
        .foregroundStyle(t.on(accent))
        .padding(t.sp20)
        .frame(maxWidth: .infinity, minHeight: tall ? t.cardTall : t.cardShort, maxHeight: .infinity, alignment: .topLeading)
        .background(RadialGradient(colors: [t.cardLight, .clear], center: light, startRadius: 0, endRadius: max(size.width, size.height) * t.lightReach))
        .background(LinearGradient(colors: [.clear, t.cardShade], startPoint: .top, endPoint: .bottom))
        .background(LinearGradient(colors: t.wash(accent), startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(outline)
        .glass()
        // The rim: dark where the light is, lit in the signal colour on the far side.
        .overlay(outline.strokeBorder(
            LinearGradient(colors: [.clear, .clear, t.rim(accent)], startPoint: light,
                           endPoint: UnitPoint(x: 1 - light.x, y: 1 - light.y)), lineWidth: t.rimWidth))
        .onContinuousHover(coordinateSpace: .local) { phase in
            guard motionOn, !reduceMotion else { return }
            withAnimation(.spring(response: t.liftResponse, dampingFraction: t.liftDamping)) {
                switch phase {
                case .active(let point): pointer = CGSize(width: point.x / max(size.width, 1) * 2 - 1, height: point.y / max(size.height, 1) * 2 - 1)
                case .ended: pointer = .zero
                }
            }
        }
        .background(GeometryReader { proxy in Color.clear.onAppear { size = proxy.size }.onChange(of: proxy.size) { size = proxy.size } })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// A big number with an uppercase caption. Units ("d", "h", "km") are drawn smaller.
public struct Figure: View {
    public struct Part: Hashable {
        public let text: String
        public var unit = false

        public init(text: String, unit: Bool = false) {
            self.text = text
            self.unit = unit
        }
    }

    @Environment(\.theme) private var t
    let parts: [Part]
    let caption: String
    let captionStyle: KeyPath<Theme, TextStyle>

    public init(_ value: String, unit: String? = nil, caption: String, captionStyle: KeyPath<Theme, TextStyle> = \.caption) {
        parts = [Part(text: value)] + (unit.map { [Part(text: $0, unit: true)] } ?? [])
        self.caption = caption
        self.captionStyle = captionStyle
    }

    public init(parts: [Part], caption: String) {
        self.parts = parts
        self.caption = caption
        captionStyle = \.caption
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: t.isInstrument ? 0 : t.sp4 - t.hairline) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    // Digits roll to their new value when the number changes.
                    Text(verbatim: part.text).style(part.unit ? \.figureUnit : \.figure).contentTransition(.numericText())
                }
            }
            Text(verbatim: caption)
                .style(captionStyle)
                .opacity(t.captionOpacity)
                .lineSpacing(t.sp2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize()
        .deskAnimation(parts)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(parts.map(\.text).joined()) \(caption)"))
    }
}

/// A neutral card on `surface`, for content that is not a colour-block stat.
public struct SurfaceCard<Content: View>: View {
    @Environment(\.theme) private var t
    @ViewBuilder var content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        if t.isInstrument {
            content.block()
        } else {
            content
                .padding(t.sp20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .glass()
        }
    }
}

/// What sits at the left of a list row.
public enum RowLeading {
    case symbol(String, Accent)
    case initials(String, Accent)
    /// A symbol in a category colour.
    case hue(String, Color)
    /// A tick circle; tapping it calls `toggle`.
    case tick(done: Bool, toggle: (() -> Void)?)
    /// Nothing: the title starts at the edge.
    case plain
}

/// Behind a row in the instrument look: a hairline on top and, under the pointer or when the row is chosen, a plate.
/// The text keeps to the column's edge and the plate reaches a little past it.
public struct RowPlate: View {
    @Environment(\.theme) private var t
    let selected: Bool
    let hovering: Bool

    public init(selected: Bool = false, hovering: Bool = false) {
        self.selected = selected
        self.hovering = hovering
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(t.line).frame(height: t.hairline).frame(maxHeight: .infinity, alignment: .top)
            RoundedRectangle(cornerRadius: t.radiusRow).fill(selected ? t.selection : hovering ? t.raised : .clear).padding(.horizontal, -t.sp10)
        }
        .detailsStandBeside(selected)
    }
}

/// A list row: icon badge, semibold title, muted subtitle, chip on the right.
/// It brightens under the pointer; the selected row is washed with the accent and edged in it.
public struct ListRow<Trailing: View>: View {
    @Environment(\.theme) private var t
    @State private var hovering = false
    /// Counts ticks: each one pops.
    @State private var ticks = 0
    @Environment(\.motionOn) private var motionOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.selectionOpen) private var selectionOpen
    @Environment(\.openRow) private var openRow
    @State private var me = UUID()
    let leading: RowLeading
    let title: String
    var subtitle: String?
    var selected = false
    /// Lit from elsewhere, as if the pointer were on it.
    var lit = false
    var done = false
    /// Over or no longer possible: the title steps back too.
    var faded = false
    var action: (() -> Void)?
    @ViewBuilder var trailing: (_ selected: Bool) -> Trailing

    public init(leading: RowLeading, title: String, subtitle: String? = nil, selected: Bool = false, lit: Bool = false, done: Bool = false, faded: Bool = false,
                action: (() -> Void)? = nil, @ViewBuilder trailing: @escaping (_ selected: Bool) -> Trailing) {
        self.leading = leading
        self.title = title
        self.subtitle = subtitle
        self.selected = selected
        self.lit = lit
        self.done = done
        self.faded = faded
        self.action = action
        self.trailing = trailing
    }

    /// Drawn inverted: chosen, and in the instrument look also open. Of two rows for one thing, the one that was clicked.
    private var strong: Bool { selected && (!t.isInstrument || (selectionOpen && (openRow?.id ?? me) == me)) }
    private var titleColor: KeyPath<Theme, Color> { strong ? \.onSelection : t.isInstrument && (done || faded) ? \.inkMuted : \.ink }

    public var body: some View {
        HStack(spacing: t.sp10 + t.hairline) {
            leadingView
            VStack(alignment: .leading, spacing: t.sp2) {
                Text(verbatim: title)
                    .style(\.rowTitle, titleColor)
                    .strikethrough(done)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .style(\.small, strong ? \.onSelection : \.inkMuted)
                        .opacity(strong ? t.captionOpacity : 1)
                        .lineLimit(1)
                }
            }
            .opacity(done && !t.isInstrument ? t.pastOpacity : 1)
            Spacer(minLength: t.sp4)
            trailing(strong).environment(\.inverted, strong)
        }
        .padding(.leading, t.isInstrument ? 0 : t.sp8 + t.hairline)
        .padding(.trailing, t.isInstrument ? 0 : t.sp12)
        .frame(height: t.rowHeight)
        .background { plate }
        .contentShape(RoundedRectangle(cornerRadius: t.radiusRow))
        .onHover { hovering = $0 }
        .deskAnimation(hovering)
        .onTapGesture {
            guard let action else { return }
            action()
            openRow?.id = me
        }
        .deskAnimation(selected)
        .accessibilityElement(children: .combine)
        .button(action, selected: selected)
    }

    @ViewBuilder private var plate: some View {
        let shape = RoundedRectangle(cornerRadius: t.radiusRow)
        if t.isInstrument {
            RowPlate(selected: strong, hovering: selected || lit || (hovering && action != nil))
        } else {
            shape.fill(selected ? t.selection : hovering && action != nil ? t.raised : t.surface)
                .overlay(shape.strokeBorder(selected ? t.focus : .clear, lineWidth: t.hairline))
        }
    }

    @ViewBuilder private var leadingView: some View {
        switch leading {
        case .plain: EmptyView()
        case .symbol(let name, let accent):
            Badge(content: .symbol(name), accent: accent, onAccent: strong)
        case .initials(let text, let accent):
            Badge(content: .initials(text), accent: accent, onAccent: strong)
        case .hue(let name, let color):
            Badge(content: .symbol(name), onAccent: strong, hue: color)
        case .tick(let isDone, let toggle):
            Button {
                if !isDone, motionOn, !reduceMotion { ticks += 1 }
                toggle?()
            } label: {
                Badge(content: .symbol(isDone ? "checkmark.circle.fill" : "circle"), accent: isDone ? .good : .neutral, onAccent: strong)
                    .symbolEffect(.bounce, value: ticks)
                    .background(Sparks(trigger: ticks))
            }
            .buttonStyle(.plain)
            .disabled(toggle == nil)
            .accessibilityLabel(Text(verbatim: isDone ? "Untick \(title)" : "Tick \(title)"))
        }
    }
}

private extension View {
    /// For VoiceOver, a row that opens something is a button; one that only says something is text.
    @ViewBuilder func button(_ action: (() -> Void)?, selected: Bool) -> some View {
        if let action {
            accessibilityAction(.default, action).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        } else {
            self
        }
    }
}

public extension ListRow where Trailing == EmptyView {
    init(leading: RowLeading, title: String, subtitle: String? = nil, selected: Bool = false, lit: Bool = false, done: Bool = false, action: (() -> Void)? = nil) {
        self.init(leading: leading, title: title, subtitle: subtitle, selected: selected, lit: lit, done: done, action: action) { _ in EmptyView() }
    }
}

/// Initials for a badge: "Maya Chen · Corvid MedTech" → "MC".
public func initials(of name: String) -> String {
    let words = name.split(whereSeparator: { !$0.isLetter && $0 != "." })
        .filter { !["Prof.", "Dr.", "Mr.", "Ms.", "Mrs."].contains(String($0)) }
    return words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
}
