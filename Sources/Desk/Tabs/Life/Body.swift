import SwiftUI

/// How rested he is: last night's signs against his own usual range. The words come from counting them, nothing more.
struct ReadinessList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: t.isInstrument ? 0 : t.rowGap) {
            if let ready = store.d.readiness {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: ready.line).style(\.section, \.ink)
                    Text(verbatim: ready.detail).style(\.small, \.inkMuted)
                }
                .padding(.bottom, t.sp10)
                ForEach(ready.signs) { sign in
                    VStack(alignment: .leading, spacing: t.sp6) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: sign.id).style(\.rowTitle, \.ink)
                                Text(verbatim: sign.note).style(\.small, sign.good ? \.inkMuted : \.ink)
                            }
                            Spacer(minLength: t.sp8)
                            FigureText(parts: sign.value).foregroundStyle(t.ink)
                        }
                        .lineLimit(1)
                        scale(sign)
                    }
                    .padding(.bottom, t.sp12)
                    .block()
                    .accessibilityElement(children: .combine)
                }
            } else if !store.d.data.body.isEmpty {
                EmptyState(line: "No night yet from your watch.", hint: "It comes with the next sync of Garmin Connect.")
            }
        }
    }

    /// The last month from end to end: the usual range as a band, last night as the hand.
    private func scale(_ sign: Derived.Sign) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(t.line).frame(height: t.hairline)
                Capsule().fill(t.inkFaint).frame(width: max(t.sp4, width * (sign.usual.upperBound - sign.usual.lowerBound)), height: t.sp4).offset(x: width * sign.usual.lowerBound)
                Capsule().fill(sign.good ? t.ink : t.alert).frame(width: t.sp2 + t.hairline, height: t.sp12).offset(x: (width - t.sp4) * sign.place)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: t.sp12)
        .accessibilityHidden(true)
    }
}

/// The last two weeks of nights, from going to bed to getting up.
struct NightsChart: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var over: Date?

    var body: some View {
        let d = store.d, nights = d.nights()
        if !nights.isEmpty {
            // Hours after noon: midnight is 12.
            let from = (nights.map(\.from).min() ?? 10).rounded(.down), to = (nights.map(\.to).max() ?? 20).rounded(.up)
            let usual = nights.map(\.from).sorted()[nights.count / 2], height = t.chartHeight + t.sp32
            VStack(alignment: .leading, spacing: t.sp12) {
                SectionHeader(title: "Nights") {
                    Text(verbatim: caption(nights)).style(\.small, over == nil ? \.inkMuted : \.ink).lineLimit(1)
                }
                HStack(alignment: .top, spacing: t.sp12) {
                    ZStack(alignment: .topTrailing) {
                        ForEach(Array(stride(from: Int(from), through: Int(to), by: 2)), id: \.self) { hour in
                            Text(verbatim: String(format: "%02d", (hour + 12) % 24)).style(\.micro, \.inkMuted).offset(y: (Double(hour) - from) / (to - from) * height - t.sp6)
                        }
                    }
                    .frame(width: t.sp20, height: height, alignment: .topTrailing)
                    HStack(alignment: .top, spacing: t.sp4) {
                        ForEach(nights, id: \.date) { night in
                            let now = night.date == nights.last?.date, bright = now || over == night.date
                            VStack(spacing: t.sp6) {
                                ZStack(alignment: .top) {
                                    Color.clear
                                    Capsule().fill(now ? t.focus : t.ink.opacity(bright ? 1 : t.dimInk))
                                        .frame(width: t.sp12, height: (night.to - night.from) / (to - from) * height)
                                        .offset(y: (night.from - from) / (to - from) * height)
                                }
                                .frame(height: height)
                                Text(verbatim: d.cal.format(night.date, "EEEEE")).style(\.micro, bright ? \.ink : \.inkMuted)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            .onHover { on in
                                if on { over = night.date } else if over == night.date { over = nil }
                            }
                            .accessibilityElement()
                            .accessibilityLabel(Text(verbatim: words(night)))
                        }
                    }
                    .background(alignment: .top) {
                        Rectangle().fill(t.line).frame(height: t.hairline).offset(y: (usual - from) / (to - from) * height)
                    }
                }
            }
            .deskAnimation(over)
        }
    }

    private func clock(_ hours: Double) -> String {
        let minutes = Int((hours * 60).rounded()) + 12 * 60
        return String(format: "%02d:%02d", minutes / 60 % 24, minutes % 60)
    }

    private func words(_ night: (date: Date, from: Double, to: Double, slept: Int, score: Int?)) -> String {
        "\(store.d.cal.weekdayDay(night.date)): \(clock(night.from)) to \(clock(night.to)), slept \(Derived.durationText(night.slept))" + (night.score.map { ", score \($0)" } ?? "")
    }

    private func caption(_ nights: [(date: Date, from: Double, to: Double, slept: Int, score: Int?)]) -> String {
        if let night = nights.first(where: { $0.date == over }) { return words(night) }
        let slept = nights.map(\.slept).reduce(0, +) / nights.count
        return "On average \(Derived.durationText(slept)), usually to bed at \(clock(nights.map(\.from).sorted()[nights.count / 2]))"
    }
}
