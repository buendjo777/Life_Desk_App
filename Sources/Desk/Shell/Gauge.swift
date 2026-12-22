import SwiftUI

/// The one gauge, in the middle of every tab. The needle is today, what is lit is done.
/// It stays the same view from tab to tab, so the needle swings from one reading to the next.
/// The pointer reads any part of the band; a click opens what it stands for.
struct GaugeView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.motionOn) private var motionOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let reading: GaugeReading
    let size: CGFloat
    /// The needle runs across the whole scale once, when Desk opens; `nil` when that is over.
    @State private var sweep: Double?
    /// Where the light falls on the bezel, in degrees: it follows the pointer.
    @State private var light = Double(-118)
    /// The part of the band under the pointer.
    @State private var under: String?

    // Every part is a share of the radius, from the outside in.
    private enum Part {
        static let rim = 0.958, rimWidth = 0.022
        static let ticks = 0.905, short = 0.875, long = 0.845
        static let band = 0.755, bandWidth = 0.082
        static let words = 0.615
        static let needleFrom = 0.60, needleTo = 0.915
        static let middle = 1.02, foot = 0.735
    }

    private var radius: CGFloat { size / 2 }
    /// The type is set for one size and follows the gauge.
    private var scale: CGFloat { size / t.gauge }
    private var animated: Bool { motionOn && !reduceMotion }
    private var swing: Animation? { animated ? .spring(response: t.needleResponse, dampingFraction: t.needleDamping) : nil }
    private var quick: Animation? { animated ? .easeOut(duration: t.motion) : nil }

    var body: some View {
        let pointed = store.pointed.flatMap { id in reading.arcs.first { $0.id == id } }
        ZStack {
            face
            band(pointed)
            ticks(reading.ticks, hot: false).id(reading.id).transition(.opacity)
            if let steps = reading.steps { rim(steps) }
            if let needle = reading.needle { hand(at: sweep ?? needle).transition(.opacity) }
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
            .overlay(Circle().strokeBorder(AngularGradient(stops: [
                .init(color: t.bezelLight, location: 0), .init(color: t.bezelShade, location: 0.2), .init(color: t.bezelShade, location: 0.42),
                .init(color: t.bezelLight.opacity(0.45), location: 0.5), .init(color: t.bezelShade, location: 0.58), .init(color: t.bezelShade, location: 0.8),
                .init(color: t.bezelLight, location: 1),
            ], center: .center, angle: .degrees(light)), lineWidth: t.hairline + t.hairline / 2))
            .shadow(color: .black.opacity(t.dialShadow), radius: t.shadowRadius, y: t.shadowY)
    }

    /// A stretch of a ring, 0…1 along the scale.
    private func ring(_ share: Double, from: Double = 0, to: Double = 1) -> some Shape {
        Circle().trim(from: from * t.gaugeSweep / 360, to: to * t.gaugeSweep / 360).rotation(.degrees(t.gaugeStart)).size(width: size * share, height: size * share)
            .offset(x: radius * (1 - share), y: radius * (1 - share))
    }

    private func band(_ pointed: GaugeReading.Arc?) -> some View {
        let width = radius * Part.bandWidth
        // Neighbours keep a hair of dark between them, however short they are.
        let gap = 0.7 / t.gaugeSweep
        return ZStack {
            ring(Part.band).stroke(t.raised, lineWidth: width)
            if let red = reading.red { ring(Part.band, from: red).stroke(t.alert.opacity(t.dimInk), lineWidth: width) }
            ForEach(reading.arcs) { arc in
                let trim = min(gap, (arc.end - arc.start) / 4)
                ring(Part.band, from: arc.start + trim, to: arc.end - trim).stroke(color(arc, pointed: pointed), lineWidth: width)
            }
            if let mark = reading.mark {
                ring(Part.band, from: mark - 0.003, to: mark + 0.003).stroke(t.ink, lineWidth: width + t.sp6)
            }
        }
        .animation(swing, value: reading.arcs)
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
                ring(Part.rim, from: from, to: to).stroke(pieces > 1 && index < steps.done ? t.ink : t.inkFaint, lineWidth: width)
            }
            if pieces == 1 { ring(Part.rim, to: steps.fraction).stroke(t.ink, lineWidth: width) }
        }
        .animation(swing, value: steps)
        .transition(.opacity)
    }

    private func ticks(_ ticks: [GaugeReading.Tick], hot: Bool) -> some View {
        Canvas { context, canvas in
            let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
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
                    style.size *= scale
                    context.draw(Text(verbatim: text).font(style.font).foregroundStyle(hot ? t.focus : t.inkMuted), at: point(Part.words))
                }
            }
        }
    }

    /// The needle, and the light it leaves on the scale behind it.
    private func hand(at place: Double) -> some View {
        let angle = Angle.degrees(t.gaugeStart + t.gaugeSweep * place)
        let tail = Circle().fill(AngularGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 1 - t.gaugeTail / 360), .init(color: t.focus, location: 1)], center: .center))
        return ZStack {
            tail.rotationEffect(angle).mask { ring(Part.band).stroke(lineWidth: radius * Part.bandWidth) }.opacity(t.tailOpacity)
            ticks(reading.ticks.filter { !$0.long || $0.text == nil }.map { .init(at: $0.at, long: $0.long) }, hot: true).mask { tail.rotationEffect(angle) }
            Capsule().fill(t.focus)
                .frame(width: radius * (Part.needleTo - Part.needleFrom), height: t.sp2 + t.hairline)
                .offset(x: radius * (Part.needleTo + Part.needleFrom) / 2)
                .rotationEffect(angle)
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
        .offset(y: -radius * 0.03)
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
            if let line = reading.foot { Text(verbatim: line).style(\.small, \.inkMuted).lineLimit(1) }
        }
        .offset(y: radius * Part.foot)
        .allowsHitTesting(false)
    }

    // MARK: Behaviour

    /// The pointer over the dial, or `nil` when it has left: the light on the bezel turns with it, and the band under it speaks.
    /// A row may have the word already when the dial hears that the pointer is gone, so the dial takes back only its own.
    private func read(_ point: CGPoint?) {
        if let point { light = atan2(point.y - radius, point.x - radius) * 180 / .pi }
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
        guard animated, !store.ignited else { return }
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
