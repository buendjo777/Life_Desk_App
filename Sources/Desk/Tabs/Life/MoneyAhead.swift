import SwiftUI

/// The balance day by day until the end of August, from an average month and the fixed costs. The scales change what if.
struct MoneyAhead: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var choice: Derived.Ahead.Choice?
    /// The day under the pointer, by its place in the line.
    @State private var over: Int?

    var body: some View {
        let d = store.d
        if let ahead = d.ahead {
            let line = d.balances(ahead, choice ?? ahead.usual), usual = choice.map { _ in d.balances(ahead, ahead.usual) }
            VStack(alignment: .leading, spacing: t.sp16) {
                SectionHeader(title: "Money ahead") {
                    PhraseText(phrases: caption(line), style: \.small).lineLimit(1)
                }
                // In a narrow column the scales go under the chart, so that the months keep their room.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: t.gutter) {
                        chart(line, usual).frame(minWidth: t.railWidth).frame(height: t.chartHeight + t.sp32 + t.sp20)
                        tuners(ahead).frame(width: t.tuners)
                    }
                    VStack(alignment: .leading, spacing: t.sp16) {
                        chart(line, usual).frame(height: t.chartHeight + t.sp32 + t.sp20)
                        tuners(ahead)
                    }
                }
                Text(verbatim: "Starts from today's balance. Fixed costs go out on their day; lessons are paid on the 5th for the month before.").style(\.small, \.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .deskAnimation(choice == nil)
        } else {
            VStack(alignment: .leading, spacing: t.rowGap) {
                SectionHeader(title: "Money ahead")
                EmptyState(line: "It needs a balance and one full month of payments.")
            }
        }
    }

    private func tuners(_ ahead: Derived.Ahead) -> some View {
        VStack(alignment: .leading, spacing: t.sp12) {
            Tuner(title: "Lessons a week", range: 0...max(12, ahead.usual.hours * 2), step: 0.5, usual: ahead.usual.hours,
                  text: { [.init(text: Derived.hoursText($0))] }, value: change(ahead, \.hours))
            Tuner(title: "Spending a month", range: 0...max(400, ahead.usual.spending * 2), step: 10, usual: ahead.usual.spending,
                  text: { [.init(text: store.d.money($0))] }, value: change(ahead, \.spending))
            Tuner(title: "Other money a month", range: 0...max(1500, ahead.usual.other * 2), step: 10, usual: ahead.usual.other,
                  text: { [.init(text: store.d.money($0))] }, value: change(ahead, \.other))
            if choice != nil { Button("As usual") { choice = nil }.buttonStyle(.deskSecondary) }
        }
    }

    private func change(_ ahead: Derived.Ahead, _ part: WritableKeyPath<Derived.Ahead.Choice, Double>) -> Binding<Double> {
        Binding { (choice ?? ahead.usual)[keyPath: part] } set: { value in
            var next = choice ?? ahead.usual
            next[keyPath: part] = value
            choice = next == ahead.usual ? nil : next
        }
    }

    private func caption(_ line: [(date: Date, balance: Double)]) -> [Derived.Phrase] {
        let d = store.d
        func words(_ day: (date: Date, balance: Double)) -> [Derived.Phrase] {
            [.init(text: d.cal.format(day.date, "d MMMM") + ": ", strong: false), .init(text: d.money(day.balance.rounded()), strong: true)]
        }
        if let over, line.indices.contains(over) { return words(line[over]) }
        guard let last = line.last, let low = line.min(by: { $0.balance < $1.balance }) else { return [] }
        if let empty = line.first(where: { $0.balance < 0 }) { return words(last) + [.init(text: ", below zero from \(d.cal.format(empty.date, "d MMMM"))", strong: true)] }
        return words(last) + [.init(text: ", never under \(d.money(low.balance.rounded(.down)))", strong: false)]
    }

    private func chart(_ line: [(date: Date, balance: Double)], _ usual: [(date: Date, balance: Double)]?) -> some View {
        let all = (line + (usual ?? [])).map(\.balance), high = max(all.max() ?? 1, 1), low = min(all.min() ?? 0, 0)
        let cal = store.d.cal, months = line.indices.filter { cal.day(line[$0].date) == 1 }
        return GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width, height: proxy.size.height - t.sp20), last = Double(max(1, line.count - 1))
            let place = { (index: Int, balance: Double) in
                CGPoint(x: Double(index) / last * size.width, y: (high - balance) / (high - low) * size.height)
            }
            ZStack(alignment: .topLeading) {
                Rectangle().fill(t.line).frame(height: t.hairline).offset(y: place(0, 0).y)
                if let usual { path(usual.map(\.balance), place).stroke(t.inkMuted, style: StrokeStyle(lineWidth: t.hairline, dash: [t.sp2, t.sp4])) }
                path(line.map(\.balance), place).stroke(t.ink, style: StrokeStyle(lineWidth: t.stroke, lineJoin: .round))
                // Below zero is the one alarm here.
                path(line.map(\.balance), place).stroke(t.alert, style: StrokeStyle(lineWidth: t.stroke, lineJoin: .round))
                    .mask(alignment: .topLeading) { Rectangle().offset(y: place(0, 0).y) }
                Capsule().fill(t.focus).frame(width: t.stroke, height: size.height).shadow(color: t.focus.opacity(t.needleGlow), radius: t.sp4)
                if let over, line.indices.contains(over) {
                    Circle().fill(t.ink).frame(width: t.sp8, height: t.sp8).position(place(over, line[over].balance))
                }
                ForEach(months, id: \.self) { index in
                    Text(verbatim: cal.format(line[index].date, "MMM")).style(\.micro, \.inkMuted).fixedSize().offset(x: place(index, 0).x, y: size.height + t.sp6)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): over = min(line.count - 1, max(0, Int((point.x / size.width * last).rounded())))
                case .ended: over = nil
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "Balance ahead. " + caption(line).map(\.text).joined()))
    }

    private func path(_ values: [Double], _ place: (Int, Double) -> CGPoint) -> Path {
        Path { path in path.addLines(values.enumerated().map { place($0, $1) }) }
    }
}

/// A value on a scale with a hand to drag. (The system's slider has its own colours, and pictures cannot show it.)
struct Tuner: View {
    @Environment(\.theme) private var t
    let title: String
    let range: ClosedRange<Double>
    let step: Double
    /// Marked on the scale.
    let usual: Double
    let text: (Double) -> [Figure.Part]
    @Binding var value: Double

    private func share(_ value: Double) -> Double { min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound))) }

    private func set(_ raw: Double) {
        let next = min(range.upperBound, max(range.lowerBound, (raw / step).rounded() * step))
        if next != value { value = next }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).style(\.small, \.inkMuted)
                Spacer(minLength: t.sp8)
                FigureText(parts: text(value), style: \.rowFigure).foregroundStyle(t.ink)
            }
            GeometryReader { proxy in
                let width = proxy.size.width, height = proxy.size.height
                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in
                        for index in 0...30 {
                            let x = min(width - t.hairline / 2, max(t.hairline / 2, width * Double(index) / 30)), long = index % 5 == 0
                            var tick = Path()
                            tick.move(to: CGPoint(x: x, y: height))
                            tick.addLine(to: CGPoint(x: x, y: height - (long ? t.sp10 : t.sp6)))
                            context.stroke(tick, with: .color(Double(index) / 30 <= share(value) ? t.ink.opacity(t.captionOpacity) : t.inkFaint), lineWidth: t.hairline)
                        }
                    }
                    Circle().fill(t.inkMuted).frame(width: t.sp4, height: t.sp4).offset(x: width * share(usual) - t.sp2).help("As usual")
                    Capsule().fill(t.ink).frame(width: t.sp2 + t.hairline, height: height).offset(x: width * share(value) - (t.sp2 + t.hairline) / 2)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { set(range.lowerBound + $0.location.x / width * (range.upperBound - range.lowerBound)) })
            }
            .frame(height: t.sp20)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: text(value).map(\.text).joined(separator: " ")))
        .accessibilityAdjustableAction { set(value + ($0 == .increment ? step : -step)) }
    }
}
