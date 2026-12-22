import SwiftUI

/// The year as one dial: a ray for every day, clockwise from 1 January at the top. Three rings, outside in: spent, taught, trained.
/// The needle is today. The pointer reads any day; a click keeps it.
struct YearDial: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var lamp = Lamp()
    @State private var kept: Date?
    let size: CGFloat

    // Shares of the radius.
    static let months = 0.938, words = 0.45, needle = 0.465...0.905
    static func ring(_ ring: Derived.YearRing) -> ClosedRange<Double> {
        switch ring {
        case .spent: 0.725...0.89
        case .taught: 0.595...0.705
        case .trained: 0.475...0.575
        }
    }

    static func angle(_ place: Double) -> Angle { .degrees(place * 360 - 90) }

    var body: some View {
        let d = store.d, year = store.yearShown ?? d.thisYear, days = d.year(year)
        let gone = days.first.map { min(Double(days.count), Double(d.cal.days(from: $0.date, to: d.today)) + 0.5) } ?? 0
        ZStack {
            Circle().fill(LinearGradient(colors: t.dial, startPoint: .top, endPoint: .bottom))
                .overlay(Bezel(lamp: lamp))
                .shadow(color: .black.opacity(t.dialShadow), radius: t.shadowRadius, y: t.shadowY)
            // On opening, the needle runs through the year and leaves the days behind it.
            FilledIn(gone / Double(max(1, days.count))) { shown in
                ZStack {
                    YearRays(days: days, lit: Derived.YearRing.allCases.first { $0.id == store.pointed }, letters: Self.letters(d, year), shown: shown)
                    if year == d.thisYear {
                        Capsule().fill(t.focus)
                            .frame(width: size / 2 * (Self.needle.upperBound - Self.needle.lowerBound), height: t.sp2 + t.hairline)
                            .offset(x: size / 4 * (Self.needle.upperBound + Self.needle.lowerBound))
                            .rotationEffect(Self.angle(shown))
                            .shadow(color: t.focus.opacity(t.needleGlow), radius: t.sp6)
                    }
                }
            }
            .id(year)
            YearPointer(days: days, size: size)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let point): read(point, days)
            case .ended: store.yearDay = kept
            }
        }
        .onTapGesture { kept = kept == store.yearDay ? nil : store.yearDay }
        .onChange(of: year) { (kept, store.yearDay) = (nil, nil) }
        .onDisappear { store.yearDay = nil }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "The year \(year), day by day"))
        .accessibilityValue(Text(verbatim: d.cal.format(store.yearDay ?? d.today, "EEEE d MMMM")))
        .accessibilityAdjustableAction { step in
            let next = d.cal.add(days: step == .increment ? 1 : -1, to: store.yearDay ?? d.today)
            if days.contains(where: { $0.date == next && next <= d.today }) { store.yearDay = next }
        }
    }

    private func read(_ point: CGPoint, _ days: [Derived.LifeDay]) {
        let x = point.x - size / 2, y = point.y - size / 2
        if store.motion { lamp.angle = atan2(y, x) * 180 / .pi }
        guard hypot(x, y) >= size / 2 * Self.words, !days.isEmpty else { return store.yearDay = kept }
        let turn = (atan2(y, x) / (2 * .pi) + 1.25).truncatingRemainder(dividingBy: 1)
        let day = days[min(days.count - 1, Int(turn * Double(days.count)))].date
        // Days to come have nothing to say.
        let known = day <= store.d.today ? day : kept
        if store.yearDay != known { store.yearDay = known }
    }

    /// The months' first letters, in the middle of each month.
    private static func letters(_ d: Derived, _ year: Int) -> [String] {
        (1...12).compactMap { d.cal.date(year: year, month: $0, day: 1) }.map { String(d.cal.format($0, "LLLLL")) }
    }
}

/// The rays. A view of its own, so that the pointer does not draw a thousand lines again.
private struct YearRays: View, Animatable {
    @Environment(\.theme) private var t
    let days: [Derived.LifeDay]
    let lit: Derived.YearRing?
    let letters: [String]
    /// 0…1: how much of the year is drawn.
    var shown: Double
    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    var body: some View {
        Canvas { context, canvas in
            let radius = canvas.width / 2, centre = CGPoint(x: radius, y: radius), count = Double(max(1, days.count))
            func point(_ place: Double, _ share: Double) -> CGPoint {
                let angle = YearDial.angle(place).radians
                return CGPoint(x: centre.x + cos(angle) * radius * share, y: centre.y + sin(angle) * radius * share)
            }
            for ring in Derived.YearRing.allCases {
                let span = YearDial.ring(ring), length = span.upperBound - span.lowerBound
                // One huge day must not flatten the rest: the scale ends where nineteen of twenty days do.
                let values = days.map(ring.value).filter { $0 > 0 }.sorted(), top = values.isEmpty ? 1 : values[min(values.count - 1, values.count * 19 / 20)]
                var rays = Path(), rests = Path()
                for (index, day) in days.enumerated() {
                    let place = (Double(index) + 0.5) / count, value = ring.value(day)
                    guard place <= shown else { break }
                    // By the root, so that small days still differ from each other.
                    let long = value > 0 ? length * (0.08 + 0.92 * min(1, value / top).squareRoot()) : length * 0.05
                    var ray = Path()
                    ray.move(to: point(place, span.lowerBound))
                    ray.addLine(to: point(place, span.lowerBound + long))
                    if value > 0 { rays.addPath(ray) } else { rests.addPath(ray) }
                }
                let width = 2 * .pi * radius * span.lowerBound / count * 0.6
                context.stroke(rests, with: .color(t.inkFaint), lineWidth: width)
                context.stroke(rays, with: .color(lit == nil || lit == ring ? t.ink : t.ink.opacity(t.tintOpacity)), lineWidth: width)
            }
            for (index, letter) in letters.enumerated() {
                context.draw(Text(verbatim: letter).font(t.micro.font).foregroundStyle(t.inkMuted), at: point((Double(index) + 0.5) / 12, YearDial.months))
                var tick = Path()
                tick.move(to: point(Double(index) / 12, YearDial.months - 0.018))
                tick.addLine(to: point(Double(index) / 12, YearDial.months + 0.018))
                context.stroke(tick, with: .color(t.inkFaint), lineWidth: t.hairline)
            }
        }
    }
}

/// The hand at the day under the pointer, and the words in the middle.
private struct YearPointer: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let days: [Derived.LifeDay]
    let size: CGFloat

    var body: some View {
        let d = store.d, index = store.yearDay.flatMap { date in days.firstIndex { $0.date == date } }
        let gone = days.filter { $0.date <= d.today }.count
        ZStack {
            if let index {
                Capsule().fill(t.ink).frame(width: size / 2 * (0.905 - 0.465), height: t.hairline + t.hairline / 2)
                    .offset(x: size / 4 * (0.905 + 0.465))
                    .rotationEffect(YearDial.angle((Double(index) + 0.5) / Double(days.count)))
            }
            VStack(spacing: t.sp2) {
                let day = index.map { days[$0] }
                FigureText(parts: day.map { [.init(text: String(d.cal.day($0.date))), .init(text: d.cal.format($0.date, "MMM"), unit: true)] } ?? [.init(text: String(gone))],
                           style: \.bigFigure, unit: \.figureUnit, scale: size / t.gauge * 0.86).foregroundStyle(t.ink)
                Text(verbatim: day.map { d.cal.format($0.date, "EEEE") } ?? (gone == days.count ? "days, a full year" : "of \(days.count) days")).style(\.smallStrong, \.ink)
                Text(verbatim: day.map(words) ?? (gone == days.count ? "" : "\(days.count - gone) to go")).style(\.small, \.inkMuted).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(width: size * YearDial.words * 0.84)
        }
        .allowsHitTesting(false)
    }

    private func words(_ day: Derived.LifeDay) -> String {
        let parts = [day.spent > 0 ? store.d.money(day.spent.rounded()) : nil, day.taught > 0 ? "\(Derived.hoursText(day.taught)) taught" : nil,
                     day.trained > 0 ? "\(Derived.durationText(Int(day.trained * 3600))) trained" : nil].compactMap { $0 }
        return parts.isEmpty ? "Nothing recorded" : parts.joined(separator: ", ")
    }
}

/// The three rings with the year's totals. A row under the pointer lights its ring.
struct YearTotalsList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, year = store.yearShown ?? d.thisYear, days = d.year(year)
        VStack(alignment: .leading, spacing: t.isInstrument ? 0 : t.rowGap) {
            HStack(spacing: t.sp4) {
                Text(verbatim: String(year)).style(\.section, \.ink)
                Spacer(minLength: 0)
                IconButton(symbol: "chevron.left", label: "The year before") { store.yearShown = year - 1 }.disabled(year <= d.firstYear)
                IconButton(symbol: "chevron.right", label: "The year after") { store.yearShown = year + 1 == d.thisYear ? nil : year + 1 }.disabled(year >= d.thisYear)
            }
            .padding(.bottom, t.sp6)
            ForEach(Derived.YearRing.allCases) { ring in
                // A few lessons in the note have no date: the year's hours come from the months, as in History.
                let total = ring == .taught ? d.earnings(inYear: String(year)).hours : days.map(ring.value).reduce(0, +), best = days.max { ring.value($0) < ring.value($1) }
                Readout(title: ring.rawValue, note: ring.place + (total > 0 ? best.map { ", most on \(d.cal.format($0.date, "d MMMM"))" } ?? "" : ""),
                        value: ring == .spent ? [.init(text: d.money(total.rounded()))] : [.init(text: String(Int(total.rounded()))), .init(text: "h", unit: true)],
                        lit: store.pointed == ring.id)
                    .onHover { store.point(ring.id, $0) }
            }
        }
    }
}

/// Everything known about the day under the pointer, or today.
struct YearDayList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, date = store.yearDay ?? d.today, lines = d.dayLines(date), shown = lines.prefix(t.listRows)
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: d.cal.isSameDay(date, d.today) ? "Today" : d.cal.format(date, "EEE d MMMM"))
            if lines.isEmpty { EmptyState(line: "Nothing recorded.", hint: store.yearDay == nil ? "Point at a day on the dial." : nil) }
            ForEach(Array(shown.enumerated()), id: \.offset) { _, line in
                ListRow(leading: .symbol(line.symbol, .neutral), title: line.title) { _ in Text(verbatim: line.value).style(\.small, \.inkMuted) }
            }
            if lines.count > shown.count { Text(verbatim: "+ \(lines.count - shown.count) more").style(\.small, \.inkMuted).padding(.top, t.sp6) }
        }
    }
}

/// What goes with what: only differences that are large and very unlikely to be chance, with the days behind them.
struct PatternList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let patterns = store.d.patterns
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "What goes with what") {
                Text(verbatim: "Last twelve months, day by day").style(\.small, \.inkMuted)
            }
            if patterns.isEmpty { EmptyState(line: "Nothing clear yet.", hint: "It takes two months of days, and a difference that chance hardly makes.") }
            ForEach(patterns) { pattern in
                HStack(alignment: .center, spacing: t.gutter) {
                    PhraseText(phrases: pattern.text).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: t.sp4) {
                        bar(pattern.with, "\(pattern.days.with) such days", pattern.share, bright: true)
                        bar(pattern.without, "\(pattern.days.without) others", pattern.other, bright: false)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.bottom, t.sp12)
                .block()
                .accessibilityElement(children: .combine)
            }
            if !patterns.isEmpty { Text(verbatim: "It shows what comes together, not why.").style(\.small, \.inkMuted) }
        }
    }

    private func bar(_ value: String, _ days: String, _ share: Double, bright: Bool) -> some View {
        HStack(spacing: t.sp10) {
            GeometryReader { proxy in
                FilledIn(share) { shown in Capsule().fill(bright ? t.ink : t.ink.opacity(t.dimInk)).frame(width: max(t.sp2, proxy.size.width * shown), height: t.sp6) }
                    .frame(maxHeight: .infinity)
            }
            .frame(height: t.sp16)
            Text(verbatim: value).style(\.smallStrong, bright ? \.ink : \.inkMuted).frame(width: t.patternValue, alignment: .trailing)
            Text(verbatim: days).style(\.small, \.inkMuted).frame(width: t.patternDays, alignment: .leading)
        }
        .lineLimit(1)
    }
}
