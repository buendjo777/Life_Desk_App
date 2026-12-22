import SwiftUI

/// The one gauge, in the middle of every tab. The needle is today; `GaugeReading` says what is lit.
/// It stays the same view from tab to tab, so the needle swings from one reading to the next.
/// The pointer reads any part of the band; a click opens what it stands for.
struct GaugeView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.motionOn) private var motionOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let reading: GaugeReading
    let size: CGFloat
    /// The needle makes its opening sweep each time this one appears (the cockpit), not once per launch.
    var wakes = false
    /// The needle runs across the whole scale once, when Desk opens; `nil` when that is over.
    @State private var sweep: Double?
    @State private var lamp = Lamp()
    /// The part of the band under the pointer.
    @State private var under: String?

    // Every part is a share of the radius, from the outside in.
    private enum Part {
        static let rim = 0.958, rimWidth = 0.022
        static let ticks = 0.905, short = 0.875, long = 0.845
        static let band = 0.755, bandWidth = 0.082
        /// The numbers end here, however wide they are: clear of the band and of the mark across it.
        static let words = 0.675
        static let needleFrom = 0.60, needleTo = 0.915
        static let middle = 1.02, lift = 0.03, foot = 0.735
    }

    private var radius: CGFloat { size / 2 }
    /// The type is set for one size and follows the gauge.
    private var scale: CGFloat { size / t.gauge }
    private var animated: Bool { motionOn && !reduceMotion }
    /// Where the needle stands: at the reading, or on its way across the scale at launch.
    private var place: Double? { reading.needle.map { sweep ?? $0 } }
    private var swing: Animation? { animated ? .spring(response: t.needleResponse, dampingFraction: t.needleDamping) : nil }
    private var quick: Animation? { animated ? .easeOut(duration: t.motion) : nil }

    var body: some View {
        let pointed = store.pointed.flatMap { id in reading.arcs.first { $0.id == id } }
        ZStack {
            face
            band(pointed)
            ticks(reading.ticks, hot: false).id(reading.id).transition(.opacity)
            if let steps = reading.steps { rim(steps) }
            if let place { hand(at: place).transition(.opacity) }
            middle(pointed?.face ?? reading.face)
            foot
        }
        .frame(width: size, height: size)
        .animation(quick, value: reading.id)
        .animation(quick, value: store.pointed)
        .contentShape(Circle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let point): read(point)
            case .ended: read(nil)
            }
        }
        .onTapGesture(coordinateSpace: .local) { point in if let item = arc(at: point)?.opens { store.open(item) } }
        .onAppear(perform: ignite)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: spoken))
    }

    // MARK: Layers

    private var face: some View {
        Circle()
            .fill(LinearGradient(colors: t.dial, startPoint: .top, endPoint: .bottom))
            .overlay(Bezel(lamp: lamp))
            .shadow(color: .black.opacity(t.dialShadow), radius: t.shadowRadius, y: t.shadowY)
    }

    /// A stretch of a ring, 0…1 along the scale.
    private func ring(_ share: Double, _ width: CGFloat, from: Double = 0, to: Double = 1) -> RingPiece {
        RingPiece(radius: radius * share, width: width, start: t.gaugeStart + t.gaugeSweep * from, end: t.gaugeStart + t.gaugeSweep * to)
    }

    private func band(_ pointed: GaugeReading.Arc?) -> some View {
        let width = radius * Part.bandWidth
        return ZStack {
            ring(Part.band, width).fill(t.raised)
            if let red = reading.red { ring(Part.band, width, from: red).fill(t.alert.opacity(t.dimInk)) }
            if let place { tail.rotationEffect(angle(place)).mask { unlit(width) }.opacity(t.tailOpacity).animation(swing, value: reading.needle) }
            ForEach(reading.arcs) { arc in piece(arc, width).fill(color(arc, pointed: pointed)) }
            if let mark = reading.mark { ring(Part.band, width + t.sp6, from: mark - 0.003, to: mark + 0.003).fill(t.ink) }
        }
        .animation(swing, value: reading.arcs)
    }

    /// Neighbours keep a hair of dark between them, however short they are.
    private func piece(_ arc: GaugeReading.Arc, _ width: CGFloat) -> RingPiece {
        let hair = min(0.7 / t.gaugeSweep, (arc.end - arc.start) / 4)
        return ring(Part.band, width, from: arc.start > 0 ? arc.start + hair : 0, to: arc.end < 1 ? arc.end - hair : 1)
    }

    /// The band without its arcs: the needle's light falls there only, so that what is lit keeps one colour.
    private func unlit(_ width: CGFloat) -> some View {
        ZStack {
            ring(Part.band, width).fill()
            ForEach(reading.arcs.filter { $0.tone != .free }) { arc in ring(Part.band, width + t.hairline, from: arc.start, to: arc.end).blendMode(.destinationOut) }
        }
        .compositingGroup()
    }

    private func color(_ arc: GaugeReading.Arc, pointed: GaugeReading.Arc?) -> Color {
        if let pointed {
            if pointed.id == arc.id { return arc.tone == .free ? t.inkFaint : arc.tone == .now ? t.focus : arc.tone == .alert ? t.alert : t.ink }
            return arc.tone == .free ? .clear : t.inkFaint
        }
        return switch arc.tone {
        case .bright: t.ink
        case .dim: t.ink.opacity(t.dimInk)
        case .faint: t.inkFaint
        case .free: .clear
        case .now: t.focus
        case .alert: t.alert
        }
    }

    /// One piece per piece of work; beyond sixty they would blur, so the rim becomes one arc.
    private func rim(_ steps: Derived.Progress) -> some View {
        let width = radius * Part.rimWidth
        let pieces = steps.total <= 60 ? steps.total : 1
        let gap = min(t.gaugeStepGap / t.gaugeSweep, 0.3 / Double(pieces)) / 2
        return ZStack {
            ForEach(0..<pieces, id: \.self) { index in
                let from = Double(index) / Double(pieces) + gap, to = Double(index + 1) / Double(pieces) - gap
                ring(Part.rim, width, from: from, to: to).fill(pieces > 1 && index < steps.done ? t.ink : t.inkFaint)
            }
            if pieces == 1 { ring(Part.rim, width, to: steps.fraction).fill(t.ink) }
        }
        .animation(swing, value: steps)
        .transition(.opacity)
    }

    private func ticks(_ ticks: [GaugeReading.Tick], hot: Bool) -> some View {
        Canvas { context, canvas in
            let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            let words = hot ? .null : wordsBox(context, centre: centre)
            for tick in ticks {
                let angle = (t.gaugeStart + t.gaugeSweep * tick.at) * .pi / 180
                func point(_ share: Double) -> CGPoint { CGPoint(x: centre.x + cos(angle) * radius * share, y: centre.y + sin(angle) * radius * share) }
                var line = Path()
                line.move(to: point(Part.ticks))
                line.addLine(to: point(tick.long ? Part.long : Part.short))
                let past = reading.red.map { tick.at > $0 } ?? false
                context.stroke(line, with: .color(hot ? t.focus : past ? t.alert : tick.long ? t.ink.opacity(t.captionOpacity) : t.ink.opacity(t.dimInk)),
                               lineWidth: tick.long ? t.hairline + t.hairline / 2 : t.hairline)
                if let text = tick.text {
                    var style = t.micro
                    style.size *= max(1, scale)
                    let word = context.resolve(Text(verbatim: text).font(style.font).foregroundStyle(t.inkMuted))
                    let box = word.measure(in: canvas)
                    let reach = radius * Part.words - (abs(cos(angle)) * box.width + abs(sin(angle)) * box.height) / 2
                    let spot = CGPoint(x: centre.x + cos(angle) * reach, y: centre.y + sin(angle) * reach)
                    // A number the needle would cross steps aside, and so does one that would touch the words in the middle of a small gauge.
                    let clear = (abs(sin(angle)) * box.width + abs(cos(angle)) * box.height) / 2 + t.sp4
                    if let needle = reading.needle, abs(needle - tick.at) * t.gaugeSweep * .pi / 180 * reach < clear { continue }
                    if words.intersects(CGRect(x: spot.x - box.width / 2, y: spot.y - box.height / 2, width: box.width, height: box.height)) { continue }
                    context.draw(word, at: spot)
                }
            }
        }
    }

    /// Where the resting words stand, line by line the way `middle` sets them, with a little air.
    private func wordsBox(_ context: GraphicsContext, centre: CGPoint) -> CGRect {
        let face = reading.face, room = CGSize(width: radius * Part.middle, height: size)
        func measure(_ text: String, _ style: TextStyle) -> CGSize { context.resolve(Text(verbatim: text).font(style.font)).measure(in: room) }
        var figure = t.bigFigure, unit = t.figureUnit
        figure.size *= scale * Self.fit(face.value)
        unit.size *= scale * Self.fit(face.value)
        let parts = face.value.map { measure($0.text, $0.unit ? unit : figure) }
        let lines = [CGSize(width: parts.map(\.width).reduce(0, +), height: parts.map(\.height).max() ?? 0), measure(face.title, t.smallStrong)] + (face.note.map { [measure($0, t.small)] } ?? [])
        let width = lines.map(\.width).max() ?? 0, height = lines.map(\.height).reduce(0, +)
        return CGRect(x: centre.x - width / 2, y: centre.y - radius * Part.lift - height / 2, width: width, height: height).insetBy(dx: -t.sp4, dy: 0)
    }

    private func angle(_ place: Double) -> Angle { .degrees(t.gaugeStart + t.gaugeSweep * place) }

    /// The light the needle leaves behind it.
    private var tail: some View {
        Circle().fill(AngularGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 1 - t.gaugeTail / 360), .init(color: t.focus, location: 1)], center: .center))
    }

    /// The needle, and its light on the ticks behind it.
    private func hand(at place: Double) -> some View {
        ZStack {
            ticks(reading.ticks.filter { !$0.long || $0.text == nil }.map { .init(at: $0.at, long: $0.long) }, hot: true).mask { tail.rotationEffect(angle(place)) }
            Capsule().fill(t.focus)
                .frame(width: radius * (Part.needleTo - Part.needleFrom), height: t.sp2 + t.hairline)
                .offset(x: radius * (Part.needleTo + Part.needleFrom) / 2)
                .rotationEffect(angle(place))
                .shadow(color: t.focus.opacity(t.needleGlow), radius: t.sp6)
        }
        .animation(swing, value: reading.needle)
        .allowsHitTesting(false)
    }

    private func middle(_ words: GaugeReading.Face) -> some View {
        VStack(spacing: t.sp2) {
            FigureText(parts: words.value, style: \.bigFigure, unit: \.figureUnit, scale: scale * Self.fit(words.value))
                .foregroundStyle(t.ink)
            // A hyphenated word stays whole: its line breaks before it.
            Text(verbatim: words.title.replacingOccurrences(of: "-", with: "\u{2011}")).style(\.smallStrong, \.ink).multilineTextAlignment(.center).lineLimit(2)
            if let note = words.note { Text(verbatim: note).style(\.small, \.inkMuted).lineLimit(1).minimumScaleFactor(t.tightScale) }
        }
        .frame(width: radius * Part.middle)
        .offset(y: -radius * Part.lift)
        .allowsHitTesting(false)
    }

    /// Long figures are set smaller, so that they stay clear of the scale's numbers.
    static func fit(_ value: [Figure.Part]) -> CGFloat {
        let length = value.reduce(0.0) { $0 + Double($1.text.count) * ($1.unit ? 0.45 : 1) }
        return length <= 3.5 ? 1 : max(0.5, 3.5 / length)
    }

    private var foot: some View {
        VStack(spacing: 0) {
            if let clock = reading.clock {
                FigureText(parts: [.init(text: clock)], style: \.readout, unit: \.figureUnit, scale: scale).foregroundStyle(t.focus)
            }
            if let line = reading.foot {
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: line).style(\.small, \.inkMuted).fixedSize()
                    Text(verbatim: reading.footShort ?? line).style(\.small, \.inkMuted).lineLimit(1).minimumScaleFactor(t.tightScale)
                }
                .frame(width: footWidth)
            }
        }
        .offset(y: radius * Part.foot)
        .allowsHitTesting(false)
    }

    /// From edge to edge of the dial where the line at the foot stands.
    private var footWidth: CGFloat {
        let below = radius * Part.foot + (t.readout.size * scale + t.small.size) * 0.6
        return max(0, 2 * (max(0, radius * radius - below * below)).squareRoot() - t.sp8)
    }

    // MARK: Behaviour

    /// The pointer over the dial, or `nil` when it has left: the light on the bezel turns with it, and the band under it speaks.
    /// A row may have the word already when the dial hears that the pointer is gone, so the dial takes back only its own.
    private func read(_ point: CGPoint?) {
        if let point, animated { lamp.angle = atan2(point.y - radius, point.x - radius) * 180 / .pi }
        let id = point.flatMap(arc(at:))?.id
        guard id != under else { return }
        if let under { store.point(under, false) }
        if let id { store.point(id, true) }
        under = id
    }

    /// The part of the band under a point of the dial. The inner half belongs to the figure.
    private func arc(at point: CGPoint) -> GaugeReading.Arc? {
        let x = point.x - radius, y = point.y - radius
        guard hypot(x, y) >= radius * Part.words else { return nil }
        // Clockwise from the start of the scale.
        let degrees = (atan2(y, x) * 180 / .pi - t.gaugeStart).truncatingRemainder(dividingBy: 360)
        return reading.arc(at: (degrees < 0 ? degrees + 360 : degrees) / t.gaugeSweep)
    }

    /// Once per launch, as a car does when it wakes: up to the end of the scale and back to the reading.
    private func ignite() {
        guard animated, wakes || !store.ignited else { return }
        store.ignited = true
        sweep = 0
        withAnimation(.easeInOut(duration: t.ignition)) { sweep = 1 } completion: {
            withAnimation(.spring(response: t.needleResponse, dampingFraction: t.needleDamping)) { sweep = nil }
        }
    }

    private var spoken: String {
        let words = [reading.face.value.map(\.text).joined(separator: " "), reading.face.title, reading.face.note].compactMap { $0 }.joined(separator: " ")
        return [words, reading.clock, reading.foot].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A piece of a ring around the middle, between two angles in degrees. It is filled, not a thick line: the end of a line came out ragged.
struct RingPiece: Shape {
    let radius: CGFloat
    let width: CGFloat
    var start: Double
    var end: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(start, end) }
        set { (start, end) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        return Path { path in
            guard end > start else { return }
            path.addArc(center: centre, radius: radius + width / 2, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
            path.addArc(center: centre, radius: radius - width / 2, startAngle: .degrees(end), endAngle: .degrees(start), clockwise: true)
            path.closeSubpath()
        }
    }
}

/// Where the light falls on the bezel, in degrees: it follows the pointer, unless motion is off.
@MainActor @Observable final class Lamp { var angle = -118.0 }

/// The gauge's edge, lit from one side. It is a view of its own, so that only this is drawn again as the light turns.
struct Bezel: View {
    @Environment(\.theme) private var t
    let lamp: Lamp

    var body: some View {
        Circle().strokeBorder(AngularGradient(stops: [
            .init(color: t.bezelLight, location: 0), .init(color: t.bezelShade, location: 0.2), .init(color: t.bezelShade, location: 0.42),
            .init(color: t.bezelLight.opacity(0.45), location: 0.5), .init(color: t.bezelShade, location: 0.58), .init(color: t.bezelShade, location: 0.8),
            .init(color: t.bezelLight, location: 1),
        ], center: .center, angle: .degrees(lamp.angle)), lineWidth: t.hairline + t.hairline / 2)
    }
}

/// A figure with its units drawn small: "1 h 48", "994 €". Digits roll to their new value.
struct FigureText: View {
    @Environment(\.theme) private var t
    let parts: [Figure.Part]
    var style: KeyPath<Theme, TextStyle> = \.readout
    var unit: KeyPath<Theme, TextStyle> = \.small
    var scale: CGFloat = 1

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: t.sp2 + t.hairline) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                let base = t[keyPath: part.unit ? unit : style]
                let sized = TextStyle(size: base.size * scale, weight: base.weight, tracking: base.tracking * scale, monoDigits: base.monoDigits, width: base.width)
                Text(verbatim: part.text).font(sized.font).tracking(sized.tracking).contentTransition(.numericText())
            }
        }
        .lineLimit(1)
        .deskAnimation(parts)
    }
}
