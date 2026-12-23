import SwiftUI

// The quant plan on the Studying tab. Its values are worked out in `Derived+Quant`; the long lists are in `QuantLists`.
// The plan is Jose's own file, but every text is drawn verbatim.

/// His week in the plan: turn the weeks, choose their size, tick what is done.
struct QuantWeek: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, shown = store.quantWeek
        VStack(alignment: .leading, spacing: 0) {
            ForEach(d.studyingProblems, id: \.self) { QuantProblem(text: $0) }
            if let plan = d.quant, !plan.weeks.isEmpty {
                if let week = d.quantWeek(shown) {
                    header(week.theme ?? "Week \(week.number)", under: "Week \(week.number), \(d.cal.shortDay(week.start)) to \(d.cal.shortDay(week.end))", shown: shown, sizes: plan.hours)
                    rows(week)
                } else {
                    header(plan.later ?? "After the last week", under: [plan.autumn.first, plan.autumn.last].compactMap { $0?.title }.joined(separator: " to "), shown: shown, sizes: nil)
                    ForEach(plan.autumn) { QuantLine(label: $0.title, text: $0.text, wide: true) }
                }
            }
        }
    }

    private func header(_ title: String, under: String, shown: Int, sizes: [QuantSize: Int]?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(verbatim: title).style(\.section, \.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: t.sp8)
                if shown != store.d.quantNow {
                    Button("This week") { store.turnQuant(to: store.d.quantNow) }.buttonStyle(.deskSecondary).padding(.trailing, t.sp4)
                }
                IconButton(symbol: "chevron.left", label: "The week before") { store.turnQuant(to: shown - 1) }
                    .disabled(shown == 0).opacity(shown == 0 ? t.pastOpacity : 1)
                IconButton(symbol: "chevron.right", label: "The week after") { store.turnQuant(to: shown + 1) }
                    .disabled(shown == store.d.quantLast).opacity(shown == store.d.quantLast ? t.pastOpacity : 1)
            }
            .frame(minHeight: t.sp32)
            HStack(spacing: t.sp8) {
                Text(verbatim: under).style(\.small, \.inkMuted)
                Spacer(minLength: t.sp8)
                if let sizes {
                    CountedTabs(items: QuantSize.allCases.map { .init(id: $0, title: String(sizes[$0] ?? 0)) },
                                selection: Binding(get: { store.d.quantSize }, set: { store.setQuantSize($0) }))
                    Text(verbatim: "hours").style(\.small, \.inkMuted)
                }
            }
            .frame(minHeight: t.sp32)
            .padding(.bottom, t.sp6)
        }
    }

    @ViewBuilder private func rows(_ week: QuantPlan.Week) -> some View {
        let d = store.d, items = d.quantItems(week)
        if let daily = d.quantDaily(week) { QuantLine(label: "Every day", text: daily, note: d.quant?.dailyMinutes.map { "\($0) min" }) }
        ForEach(Array(week.dates.filter { $0.date == nil }.enumerated()), id: \.offset) { QuantLine(label: "", text: $0.element.text) }
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            // The group is named once, on its first row.
            let first = index == 0 || items[index - 1].kind.group != item.kind.group
            QuantRow(item: item, label: first ? item.kind.group.rawValue : "")
        }
        if items.isEmpty { QuantLine(label: "", text: "Nothing in a week of this size.") }
    }
}

/// A line of the plan without a tick: the daily 15 minutes, something with no exact day, a month of the autumn.
private struct QuantLine: View {
    @Environment(\.theme) private var t
    let label: String
    let text: String
    var note: String?
    var wide = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: label).style(\.small, \.inkMuted).frame(width: wide ? 2 * QuantRow.labels : QuantRow.labels + QuantRow.ticks, alignment: .leading)
            Text(verbatim: text).style(label.isEmpty ? \.small : \.body, label.isEmpty ? \.inkMuted : \.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: t.sp12)
            if let note { Text(verbatim: note).style(\.small, \.inkMuted) }
        }
        .padding(.vertical, t.sp10)
        .frame(minHeight: t.rowHeight - t.sp8)
        .background(RowPlate())
        .accessibilityElement(children: .combine)
    }
}

/// What is wrong with one of the files.
private struct QuantProblem: View {
    @Environment(\.theme) private var t
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
            Circle().fill(t.caution).frame(width: t.sp6, height: t.sp6)
            QuantText(text: text)
        }
        .padding(.bottom, t.sp10)
        .accessibilityElement(children: .combine)
    }
}

/// One item of the plan. A click opens it in place: its detail, when it is done, what an algorithm must pass, its links.
struct QuantRow: View {
    static let labels: CGFloat = 66
    static let ticks: CGFloat = 26

    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    /// Bumped on each tick: the sparks play once.
    @State private var ticks = 0
    let item: QuantPlan.Item
    let label: String

    var body: some View {
        let d = store.d, done = d.isDone(item), isOpen = store.quantStanding.contains(item.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: label).style(\.small, \.inkMuted).frame(width: Self.labels, alignment: .leading)
                tick(done).frame(width: Self.ticks, alignment: .leading)
                VStack(alignment: .leading, spacing: t.sp2) {
                    Text(verbatim: item.title).style(\.rowTitle, done ? \.inkMuted : \.ink).strikethrough(done).fixedSize(horizontal: false, vertical: true)
                    second(done, isOpen, d)
                }
                Spacer(minLength: t.sp16)
                if let hours = d.hours(item) { FigureText(parts: Derived.hourParts(hours), style: \.rowFigure).foregroundStyle(done ? t.inkMuted : t.ink) }
                Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: t.symbolSmall - t.sp2, weight: .bold)).foregroundStyle(t.inkMuted)
                    .frame(width: t.sp20, alignment: .trailing)
            }
            .padding(.vertical, t.sp8)
            .frame(minHeight: isOpen ? 0 : t.rowHeight)
            .contentShape(Rectangle())
            .onTapGesture(perform: toggle)
            if isOpen { details.padding(.leading, Self.labels + Self.ticks).padding(.bottom, t.sp12) }
        }
        .background(RowPlate(hovering: isOpen || hovering || store.selection == .quantItem(item.id)))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: item.title))
        .accessibilityAction(named: Text(verbatim: isOpen ? "Close" : "Open"), toggle)
    }

    /// Opens or closes it. The row he clicked is the chosen one, as everywhere: Space ticks it.
    private func toggle() {
        store.selection = .quantItem(item.id)
        store.turnQuantRow(item.id)
    }

    private func tick(_ done: Bool) -> some View {
        Button {
            store.selection = .quantItem(item.id)
            guard store.setQuant(item, done: !done) else { return }
            if !done, store.motion, !reduceMotion { ticks += 1 }
        } label: {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: t.symbol, weight: .medium))
                .foregroundStyle(done ? t.good : t.inkMuted)
                .symbolEffect(.bounce, value: ticks)
                .background(Sparks(trigger: ticks))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: done ? "Untick \(item.title)" : "Tick \(item.title)"))
    }

    /// The deadline first, then a line of what it is. Open, the text below says the rest.
    @ViewBuilder private func second(_ done: Bool, _ isOpen: Bool, _ d: Derived) -> some View {
        let text = isOpen ? nil : item.detail ?? item.algorithmTest ?? item.doneWhen
        let due = done ? nil : item.deadline
        if due != nil || text != nil {
            HStack(spacing: t.sp8) {
                if let due {
                    HStack(spacing: t.sp6) {
                        // Never red: what is late is for him to pick up or to leave.
                        let left = d.cal.days(from: d.today, to: due)
                        if (0...7).contains(left) { Circle().fill(t.caution).frame(width: t.sp6, height: t.sp6) }
                        Text(verbatim: "\(left < 0 ? "Was due" : "Due") \(d.cal.shortDay(due))").style(\.smallStrong, \.ink)
                    }
                    .fixedSize()
                }
                if let text { Text(verbatim: text).style(\.small, \.inkMuted).lineLimit(1).truncationMode(.tail) }
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: t.sp8) {
            if let detail = item.detail { QuantText(text: detail, muted: true) }
            QuantFacts(facts: [("Test", item.algorithmTest), ("Done when", item.doneWhen)])
            QuantLinks(links: item.links)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A few facts, each behind its name. One that is missing takes no room.
struct QuantFacts: View {
    @Environment(\.theme) private var t
    let facts: [(name: String, text: String?)]
    /// Room for the longest name.
    var names: CGFloat = 76

    var body: some View {
        let known = facts.compactMap { fact in fact.text.map { (fact.name, $0) } }
        if !known.isEmpty {
            VStack(alignment: .leading, spacing: t.sp4) {
                ForEach(known, id: \.0) { name, text in
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(verbatim: name).style(\.small, \.inkMuted).fixedSize().frame(width: names, alignment: .leading)
                        QuantText(text: text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Links as buttons, in as many rows as they need. They open in the browser.
struct QuantLinks: View {
    @Environment(\.theme) private var t
    let links: [QuantPlan.Link]

    var body: some View {
        if !links.isEmpty {
            WrappingRow(spacing: t.sp6) { ForEach(Array(links.enumerated()), id: \.offset) { LinkButton(title: $0.element.label, url: $0.element.url) } }
        }
    }
}

/// Views side by side, going on in a new row when one is full.
struct WrappingRow: Layout {
    let spacing: CGFloat

    private func places(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0, wide: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { (x, y, tall) = (0, y + tall + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            (tall, wide) = (max(tall, size.height), max(wide, x - spacing))
        }
        return (points, CGSize(width: wide, height: y + tall))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { places(proposal.width ?? .infinity, subviews).size }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, places(bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

/// The next five days the plan names.
struct QuantDates: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, dates = d.quantDates
        if !dates.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Next dates")
                ForEach(dates) { day in
                    HStack(spacing: t.sp12) {
                        VStack(alignment: .leading, spacing: t.sp2) {
                            Text(verbatim: day.title).style(\.rowTitle, \.ink).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: t.sp6) {
                                if day.days <= 7 { Circle().fill(t.caution).frame(width: t.sp6, height: t.sp6) }
                                Text(verbatim: d.cal.weekdayDay(day.date)).style(\.small, \.inkMuted)
                            }
                        }
                        Spacer(minLength: 0)
                        FigureText(parts: day.days == 0 ? [.init(text: "Today")] : [.init(text: String(day.days)), .init(text: day.days == 1 ? "day" : "days", unit: true)]).fixedSize()
                    }
                    .padding(.vertical, t.sp8)
                    .frame(minHeight: t.rowHeight)
                    .background(RowPlate())
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// How far every subject is, and what was left behind in earlier weeks: closed, and never in red.
struct QuantProgress: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, bars = d.quantBars, left = d.quantLeft
        if !bars.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Progress")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: t.sp32, alignment: .top)], alignment: .leading, spacing: 0) {
                    ForEach(bars, id: \.title) { bar in
                        Readout(title: bar.title, value: [.init(text: String(bar.progress.done)), .init(text: "of \(bar.progress.total)", unit: true)], share: bar.progress.fraction)
                    }
                }
                if !left.isEmpty {
                    QuantFold(id: "left", title: "Left behind", count: left.count) {
                        ForEach(left, id: \.item.id) { week, item in QuantRow(item: item, label: "Week \(week.number)") }
                    }
                }
            }
        }
    }
}

/// A line that opens in place. Closed unless `standing`, until he clicks it: then it stays as he left it.
struct QuantFold<Content: View>: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var hovering = false
    /// What it is remembered by.
    let id: String
    let title: String
    var under: String?
    var count: Int?
    var note: String?
    /// How it stands until he clicks it.
    var standing = false
    @ViewBuilder var content: Content

    var body: some View {
        let open = store.prefs.quantFolds[id] ?? standing
        VStack(alignment: .leading, spacing: 0) {
            Button { store.prefs.quantFolds[id] = !open } label: {
                HStack(spacing: t.sp12) {
                    VStack(alignment: .leading, spacing: t.sp2) {
                        Text(verbatim: title).style(\.rowTitle, \.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        if let under { Text(verbatim: under).style(\.small, \.inkMuted) }
                    }
                    if let count { Text(verbatim: String(count)).style(\.small, \.inkMuted) }
                    Spacer(minLength: 0)
                    if let note { Text(verbatim: note).style(\.small, \.inkMuted) }
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: t.symbolSmall - t.sp2, weight: .bold)).foregroundStyle(t.inkMuted)
                }
                .padding(.vertical, t.sp8)
                .frame(minHeight: t.rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(RowPlate(hovering: hovering))
            .onHover { hovering = $0 }
            .accessibilityValue(Text(verbatim: open ? "Open" : "Closed"))
            if open { content }
        }
    }
}
