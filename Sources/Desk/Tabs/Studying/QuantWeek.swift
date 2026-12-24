import SwiftUI

// The quant plan on the Studying tab: what to do now, what comes after it this week, and the next dates. Everything else stands in
// the pop-up (`QuantGuide`). The values are worked out in `Derived+Quant`; the longer lists are in `QuantLists`.
// The plan is Jose's own file, but every text is drawn verbatim.

/// His week in the plan: the next step of the goal he is on, then the other goals.
struct QuantWeek: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: 0) {
            ForEach(d.studyingProblems, id: \.self) { QuantProblem(text: $0) }
            if let plan = d.quant, !plan.weeks.isEmpty {
                if let week = d.quantWeek(d.quantNow) {
                    if let goal = store.quantGoal { QuantNow(goal: goal) } else { QuantWeekDone(week: week) }
                    others(week, but: store.quantGoal)
                    daily(week)
                    after(week)
                } else {
                    SectionHeader(title: plan.later?.name ?? "After the last week")
                    ForEach(plan.autumn) { QuantMonth(line: $0) }
                }
            }
        }
        .deskAnimation(store.quantGoal?.id)
    }

    /// The rest of the week, what is still open first.
    @ViewBuilder private func others(_ week: QuantPlan.Week, but goal: QuantPlan.Item?) -> some View {
        let d = store.d, items = d.quantItems(week).filter { $0.id != goal?.id }
        let begun = week.start <= d.today
        SectionHeader(title: begun ? "Then this week" : "Then, from \(d.cal.shortDay(week.start))") {
            if let hours = d.quant?.hours {
                CountedMenu(items: QuantSize.allCases.map { .init(id: $0, title: "\(hours[$0] ?? 0) hours a week") }, quiet: true, selection: Binding(get: { store.d.quantSize }, set: { store.setQuantSize($0) }))
            }
        }
        .padding(.top, t.sp16)
        ForEach(items.filter { !d.isDone($0) } + items.filter(d.isDone)) { QuantRow(item: $0, saysWhen: true) }
        if items.isEmpty { EmptyState(line: goal == nil ? "Nothing in a week of this size." : "Nothing else in a week of this size.") }
        ForEach(Array(week.dates.filter { $0.date == nil }.enumerated()), id: \.offset) { QuantText(text: $0.element.text, muted: true).padding(.vertical, t.sp8) }
        let left = d.quantLeft.filter { $0.item.id != goal?.id }.count
        if left > 0 {
            Button { store.guide = .progress } label: {
                Text(verbatim: "\(Derived.plural(left, "goal")) left from earlier weeks").style(\.small, \.inkMuted).underline().padding(.vertical, t.sp8).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// The 15 minutes of every day, with what they are done on.
    @ViewBuilder private func daily(_ week: QuantPlan.Week) -> some View {
        if let daily = store.d.quantDaily(week) {
            VStack(alignment: .leading, spacing: t.sp8) {
                QuantText(text: "Every day\(store.d.quant?.dailyMinutes.map { ", \($0) min" } ?? ""): \(daily.text)", muted: true)
                QuantLinks(links: daily.links)
            }
            .padding(.vertical, t.sp12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(t.line).frame(height: t.hairline) }
        }
    }

    /// What the week after this one is about, to look at it before it begins.
    @ViewBuilder private func after(_ week: QuantPlan.Week) -> some View {
        let d = store.d
        if store.quantGoal != nil, let next = d.quantWeek(week.id + 1) {
            Button { store.guide = .weeks(next.id) } label: {
                Text(verbatim: "Week \(next.number), from \(d.cal.weekdayDay(next.start))" + (next.theme.map { ": \($0)" } ?? "")).style(\.small, \.inkMuted).underline().multilineTextAlignment(.leading)
                    .padding(.vertical, t.sp8).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// What to do now: the goal he is on, its next step in large type, and first of all the button that opens what the step needs.
private struct QuantNow: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let goal: QuantPlan.Item

    var body: some View {
        let marks = store.quantMarks, count = goal.steps.count, at = marks.step(of: goal)
        let open = goal.steps.indices.filter { !marks.isDone($0, of: goal) }, link = at.flatMap { marks.next($0, of: goal) }
        // A goal that is its own only step is not said twice.
        let step = at.map { goal.steps[$0].text } ?? "All steps are done", named = step != goal.title
        let earlier = store.d.quantWeek(of: goal.id).flatMap { $0.id == store.d.quantNow ? nil : $0.number }
        let after = open.first { $0 > (at ?? 0) }.map { goal.steps[$0].text }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                Circle().fill(t.focus).frame(width: t.dot, height: t.dot)
                Text(verbatim: (named ? "Now: \(goal.title)" : "Now") + (earlier.map { ", week \($0)" } ?? "")).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: step).style(\.headline, \.ink).fixedSize(horizontal: false, vertical: true).padding(.top, t.sp4)
            WrappingRow(spacing: t.sp6) {
                if let link { QuantLinkButton(link: link, primary: true) { store.openQuant(link, of: goal) } }
                // With one step left, that step is the goal.
                if open.count < 2 {
                    done("Goal done", primary: link == nil) { store.setQuant(goal, done: true) }
                } else if let at {
                    done("Step done", primary: link == nil) { store.setQuantStep(at, of: goal, done: true) }
                }
                if link == nil, let at, let last = goal.steps[at].links.last { QuantLinkButton(link: last, primary: false) { store.openQuant(last, of: goal) } }
                Button(count > 1 ? "All steps" : "More") { store.guide = .goal(goal.id) }.buttonStyle(.deskSecondary)
                if count > 1, let at { Text(verbatim: "Step \(at + 1) of \(count)").style(\.small, \.inkMuted).padding(.horizontal, t.sp6).padding(.vertical, t.sp8) }
            }
            .padding(.top, t.sp12)
            QuantFacts(facts: [("About", store.d.about(goal)), ("Next step", after), ("Done when", goal.doneWhen), ("Time", store.d.timing(goal))]).padding(.top, t.sp12)
        }
        .padding(.bottom, t.sp16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(t.line).frame(height: t.hairline) }
        .accessibilityElement(children: .contain)
    }

    private func done(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: "checkmark").labelStyle(TightLabel()) }.buttonStyle(DeskButtonStyle(kind: primary ? .primary : .secondary))
    }
}

/// Every goal of the week is ticked: what comes next, and when.
private struct QuantWeekDone: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let week: QuantPlan.Week

    var body: some View {
        let next = store.d.quantWeek(week.id + 1)
        VStack(alignment: .leading, spacing: t.sp12) {
            Text(verbatim: store.d.quantItems(week).isEmpty ? "Nothing this week" : "This week is done").style(\.headline, \.ink)
            if let next {
                QuantText(text: "Week \(next.number) starts on \(store.d.cal.shortDay(next.start))\(next.theme.map { ": \($0)" } ?? "")", muted: true)
                Button("Look at week \(next.number)") { store.guide = .weeks(next.id) }.buttonStyle(.deskSecondary)
            }
        }
        .padding(.bottom, t.sp16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(t.line).frame(height: t.hairline) }
    }
}

/// "Done when", in his own words.
struct DoneWhen: View {
    @Environment(\.theme) private var t
    let text: String

    var body: some View {
        (Text(verbatim: "Done when: ").foregroundStyle(t.inkMuted) + Text(verbatim: text).foregroundStyle(t.ink)).style(\.small).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
    }
}

/// A month after the last week.
struct QuantMonth: View {
    @Environment(\.theme) private var t
    let line: QuantPlan.Line

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: line.title).style(\.small, \.inkMuted).frame(width: t.financeLabel + t.sp32, alignment: .leading)
            Text(verbatim: line.text).style(\.body, \.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, t.sp10)
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// One goal of the plan: its tick, what kind it is and until when, its hours. A click opens its page.
struct QuantRow: View {
    static let ticks: CGFloat = 26

    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    /// Bumped on each tick: the sparks play once.
    @State private var ticks = 0
    let item: QuantPlan.Item
    /// Said first on its second line: the week of what was left behind.
    var from: String?
    /// Says when the goal is done as well.
    var saysWhen = false

    var body: some View {
        let d = store.d, done = d.isDone(item)
        HStack(spacing: 0) {
            tick(done).frame(width: Self.ticks, alignment: .leading)
            Button { store.open(.quantItem(item.id)) } label: {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: t.hairline) {
                        Text(verbatim: item.title).style(\.rowTitle, done ? \.inkMuted : \.ink).strikethrough(done).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        second(done, d)
                    }
                    Spacer(minLength: t.sp16)
                    if let hours = d.hours(item) { FigureText(parts: Derived.hourParts(hours), style: \.rowFigure).foregroundStyle(done ? t.inkMuted : t.ink).fixedSize() }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Open \(item.title)"))
        }
        .padding(.vertical, t.sp6)
        .frame(minHeight: t.rowHeight - t.sp8)
        .background(RowPlate(hovering: hovering))
        .onHover { hovering = $0 }
    }

    private func tick(_ done: Bool) -> some View {
        Button {
            guard store.setQuant(item, done: !done) else { return }
            if !done, store.motion, !reduceMotion { ticks += 1 }
        } label: {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: t.symbol, weight: .medium))
                .foregroundStyle(done ? t.good : t.inkMuted)
                .symbolEffect(.bounce, value: ticks)
                .background(Sparks(trigger: ticks))
                .padding(.vertical, t.sp8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: done ? "Untick \(item.title)" : "Tick \(item.title)"))
    }

    private func second(_ done: Bool, _ d: Derived) -> some View {
        let marks = store.quantMarks, at = marks.step(of: item), left = item.deadline.map { d.cal.days(from: d.today, to: $0) }
        let due = done ? nil : item.deadline.map { "\((left ?? 0) < 0 ? "was due" : "due") \(d.cal.shortDay($0))" }
        let begun = !done && at != 0 ? "step \((at ?? item.steps.count - 1) + 1) of \(item.steps.count)" : nil
        return HStack(spacing: t.sp6) {
            // Never red: what is late is for him to pick up or to leave.
            if due != nil, let left, (0...7).contains(left) { Circle().fill(t.caution).frame(width: t.sp6, height: t.sp6) }
            let facts = Text(verbatim: [from, item.word, due, begun].compactMap { $0 }.joined(separator: ", ")).foregroundStyle(t.inkMuted)
            if saysWhen, !done, let when = item.doneWhen {
                (facts + Text(verbatim: ". Done when: ").foregroundStyle(t.inkMuted) + Text(verbatim: when).foregroundStyle(t.ink)).style(\.small).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            } else {
                facts.style(\.small)
            }
        }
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

/// What a link of the plan opens, at a glance: a video, a PDF, a problem, a page, or a tab of Desk.
extension QuantPlan.Link {
    var symbol: String {
        switch place {
        case .tab: return "macwindow"
        case .note: return "note.text"
        case .web: break
        }
        return switch kind {
        case .video: "play.rectangle"
        case .pdf: "doc.text"
        case .problem: "chevron.left.forwardslash.chevron.right"
        case .page: "globe"
        }
    }

    /// Its length, or what and where it is: "46 min", "PDF", "leetcode.com", "note".
    var fact: String {
        if let minutes { return Derived.hoursWords(Double(minutes) / 60) }
        if case .note = place { return "note" }
        guard case .web(let url) = place else { return "in Desk" }
        let host = url.host() ?? ""
        return switch kind {
        case .video: "video"
        case .pdf: "PDF"
        case .problem, .page: host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
    }
}

/// A link of the plan as a button: what it is, its name, and how long a video takes.
struct QuantLinkButton: View {
    @Environment(\.theme) private var t
    let link: QuantPlan.Link
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: t.sp6) {
                Image(systemName: link.symbol).font(.system(size: t.symbolSmall, weight: .semibold))
                Text(verbatim: link.label).truncationMode(.tail)
                if link.minutes != nil { Text(verbatim: link.fact).opacity(t.captionOpacity).fixedSize() }
            }
        }
        .buttonStyle(DeskButtonStyle(kind: primary ? .primary : .secondary))
        .accessibilityLabel(Text(verbatim: "Open \(link.label)"))
    }
}

/// Links as buttons, in as many rows as they need.
struct QuantLinks: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let links: [QuantPlan.Link]

    var body: some View {
        if !links.isEmpty {
            WrappingRow(spacing: t.sp6) { ForEach(Array(links.enumerated()), id: \.offset) { link in QuantLinkButton(link: link.element) { store.follow(link.element) } } }
        }
    }
}

/// A symbol close to its word.
struct TightLabel: LabelStyle {
    @Environment(\.theme) private var t

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: t.sp6) {
            configuration.icon.font(.system(size: t.symbolSmall - t.hairline, weight: .bold))
            configuration.title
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

/// The next three days the plan names, and the way into the whole of it.
struct QuantDates: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, dates = d.quantDates
        VStack(alignment: .leading, spacing: 0) {
            ForEach(dates) { day in
                HStack(spacing: t.sp12) {
                    VStack(alignment: .leading, spacing: t.hairline) {
                        Text(verbatim: day.title).style(\.rowTitle, \.ink).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: t.sp6) {
                            if day.days <= 7 { Circle().fill(t.caution).frame(width: t.sp6, height: t.sp6) }
                            Text(verbatim: d.cal.weekdayDay(day.date)).style(\.small, \.inkMuted)
                        }
                    }
                    Spacer(minLength: 0)
                    FigureText(parts: day.days == 0 ? [.init(text: "Today")] : [.init(text: String(day.days)), .init(text: day.days == 1 ? "day" : "days", unit: true)]).fixedSize()
                }
                .padding(.vertical, t.sp6)
                .frame(minHeight: t.rowHeight - t.sp8)
                .background(RowPlate())
                .accessibilityElement(children: .combine)
            }
            if let first = d.guidePages.first {
                Button("Plan and notes") { store.guide = first.page }.buttonStyle(.deskSecondary).padding(.top, t.sp12)
            }
        }
    }
}

/// The parts of the plan from first to last: where he is, what this part and the next are for, and when the others begin.
/// A click opens the weeks of a part.
struct QuantRoad: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let road = store.d.quantRoad
        if !road.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "The plan")
                if let goal = store.d.quant?.goal { QuantText(text: goal, muted: true).padding(.bottom, t.sp10) }
                ForEach(road) { QuantLegLine(leg: $0) }
            }
        }
    }
}

private struct QuantLegLine: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var hovering = false
    let leg: Derived.QuantLeg

    var body: some View {
        let now = leg.place == .now, cal = store.d.cal, day = now ? leg.end.map { "to \(cal.shortDay($0))" } : cal.shortDay(leg.start)
        Button { store.guide = .weeks(leg.week) } label: {
            VStack(alignment: .leading, spacing: t.sp2) {
                HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                    if now { Circle().fill(t.focus).frame(width: t.dot, height: t.dot) }
                    Text(verbatim: leg.phase.name).style(\.rowTitle, leg.place == .past ? \.inkMuted : \.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: t.sp8)
                    if let day { Text(verbatim: day).style(\.small, \.inkMuted).fixedSize() }
                }
                if now || leg.place == .next, let line = leg.phase.line { Text(verbatim: line).style(\.small, \.inkMuted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.vertical, t.sp8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(RowPlate(hovering: hovering))
        .onHover { hovering = $0 }
        .accessibilityValue(Text(verbatim: now ? "Now" : ""))
    }
}

/// How far every subject is, and what was left behind in earlier weeks: closed, and never in red.
struct QuantProgress: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.isGuide) private var isGuide

    var body: some View {
        let d = store.d, bars = d.quantBars, left = d.quantLeft
        if !bars.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                QuantHeader(title: "Progress", page: .progress)
                if isGuide, !left.isEmpty { leftBehind(left).padding(.bottom, t.sp24) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: t.sp32, alignment: .top)], alignment: .leading, spacing: 0) {
                    ForEach(bars, id: \.title) { bar in
                        Readout(title: bar.title, value: [.init(text: String(bar.progress.done)), .init(text: "of \(bar.progress.total)", unit: true)], share: bar.progress.fraction)
                    }
                }
                if !isGuide, !left.isEmpty { leftBehind(left) }
            }
        }
    }

    private func leftBehind(_ left: [(week: QuantPlan.Week, item: QuantPlan.Item)]) -> some View {
        QuantFold(id: isGuide ? "left in the pop-up" : "left", title: "Left from earlier weeks", count: left.count, standing: isGuide) {
            ForEach(left, id: \.item.id) { week, item in QuantRow(item: item, from: "Week \(week.number)") }
        }
    }
}

/// A line that opens in place. Closed unless `standing`, until he clicks it: then it stays as he left it.
struct QuantFold<Content: View>: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.isGuide) private var isGuide
    @State private var hovering = false
    /// What it is remembered by.
    let id: String
    let title: String
    var under: String?
    /// Said while the pointer rests on the line.
    var hint = ""
    var count: Int?
    var note: String?
    /// How it stands until he clicks it.
    var standing = false
    @ViewBuilder var content: Content

    var body: some View {
        let open = store.quantFolds[id] ?? standing
        VStack(alignment: .leading, spacing: 0) {
            Button { store.quantFolds[id] = !open } label: {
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
                // The pop-up is there to read, and its lists are long.
                .frame(minHeight: isGuide ? t.rowHeight - t.sp12 : t.rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(RowPlate(hovering: hovering))
            .onHover { hovering = $0 }
            .help(hint)
            .accessibilityValue(Text(verbatim: open ? "Open" : "Closed"))
            if open { content }
        }
    }
}
