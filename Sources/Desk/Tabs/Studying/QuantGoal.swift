import SwiftUI

/// A goal's page in the pop-up: what it is, its steps in order with what to open for each, and when it is done.
struct QuantGoal: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let item: QuantPlan.Item

    var body: some View {
        let d = store.d, done = d.isDone(item), at = done ? nil : store.quantMarks.step(of: item), isNow = store.quantGoal?.id == item.id
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: item.title).style(\.headline, \.ink).fixedSize(horizontal: false, vertical: true).padding(.trailing, t.sp24).accessibilityAddTraits(.isHeader)
            facts(d, done, isNow).padding(.top, t.sp4)
            if let about = item.about { Text(verbatim: about).style(\.body, \.ink).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.top, t.sp12) }
            VStack(alignment: .leading, spacing: t.sp16) {
                ForEach(item.steps.indices, id: \.self) { QuantStep(item: item, index: $0, isDone: done || store.quantMarks.isDone($0, of: item), isNow: isNow && $0 == at, isWhole: done) }
            }
            .padding(.top, t.sp20)
            if let test = item.algorithmTest {
                VStack(alignment: .leading, spacing: t.sp4) {
                    Text(verbatim: "The test").style(\.smallStrong, \.ink)
                    QuantText(text: test)
                }
                .padding(.top, t.sp20)
            }
            end(done, ready: at == nil).padding(.top, t.sp24)
            more(d)
        }
    }

    /// "Probability, 5 h 30, due 10 Jan, in 17 days", and the way to put this goal first.
    private func facts(_ d: Derived, _ done: Bool, _ isNow: Bool) -> some View {
        let left = item.deadline.map { d.cal.days(from: d.today, to: $0) }
        let due = item.deadline.map { "\((left ?? 0) < 0 && !done ? "was due" : "due") \(d.cal.shortDay($0))" }
        let away = done ? nil : left.flatMap { $0 < 0 ? nil : $0 == 0 ? "today" : "in \(Derived.plural($0, "day"))" }
        return HStack(spacing: t.sp12) {
            HStack(spacing: t.sp6) {
                if !done, let left, (0...7).contains(left) { Circle().fill(t.caution).frame(width: t.sp6, height: t.sp6) }
                Text(verbatim: [item.word, d.hours(item).map(Derived.hoursWords), due, away].compactMap { $0 }.joined(separator: ", ")).style(\.small, \.inkMuted)
            }
            if !done, !isNow {
                Button("Do this one now") { store.workOn(item) }.buttonStyle(.deskSecondary).fixedSize().help("It then stands first on Studying")
            }
        }
        .frame(maxWidth: .infinity, minHeight: t.sp24, alignment: .leading)
    }

    private func end(_ done: Bool, ready: Bool) -> some View {
        let next = done ? following : nil
        return HStack(alignment: .firstTextBaseline, spacing: t.sp12) {
            Button { store.setQuant(item, done: !done) } label: { Label(done ? "Done" : "Goal done", systemImage: "checkmark").labelStyle(TightLabel()) }
                .buttonStyle(DeskButtonStyle(kind: ready && !done ? .primary : .secondary))
                .accessibilityLabel(Text(verbatim: done ? "Untick \(item.title)" : "Goal done"))
                .help(done ? "Click to take the tick away" : "Ticks this goal in Quant progress")
            if let next { Button("Next: \(next.title)") { store.guide = .goal(next.id) }.buttonStyle(.deskPrimary) }
            if !done, let when = item.doneWhen { DoneWhen(text: when) }
            Spacer(minLength: 0)
        }
        .padding(.top, t.sp16)
        .overlay(alignment: .top) { Rectangle().fill(t.line).frame(height: t.hairline) }
    }

    /// What is still open in the same week.
    private var following: QuantPlan.Item? {
        guard let week = store.d.quantWeek(of: item.id) else { return nil }
        if let goal = store.quantGoal, goal.id != item.id { return goal }
        return store.d.quantNext(week)
    }

    @ViewBuilder private func more(_ d: Derived) -> some View {
        let notes = d.quantNotes(about: item)
        if !notes.isEmpty {
            HStack(spacing: t.sp6) {
                Text(verbatim: "In your notes").style(\.small, \.inkMuted).padding(.trailing, t.sp6)
                ForEach(notes, id: \.title) { note in Button(note.title) { store.guide = note.page }.buttonStyle(.deskSecondary) }
            }
            .padding(.top, t.sp16)
        }
    }
}

/// One step of a goal. Its number ticks it; under it stands what to open.
private struct QuantStep: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var hovering = false
    let item: QuantPlan.Item
    let index: Int
    let isDone: Bool
    let isNow: Bool
    /// The whole goal is done: its steps have no say of their own then.
    let isWhole: Bool

    var body: some View {
        let step = item.steps[index]
        HStack(alignment: .top, spacing: t.sp10) {
            Button { store.setQuantStep(index, of: item, done: !isDone) } label: { badge }.buttonStyle(.plain).disabled(isWhole)
                .onHover { hovering = $0 && !isWhole }
                .help(isWhole ? "" : isDone ? "Not done yet" : "This step is done")
                .accessibilityLabel(Text(verbatim: "\(isDone ? "Untick" : "Tick") step \(index + 1)"))
            VStack(alignment: .leading, spacing: t.sp4) {
                Text(verbatim: step.text).style(\.rowTitle, isDone ? \.inkMuted : \.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).frame(minHeight: t.stepBadge, alignment: .leading)
                if !step.links.isEmpty { QuantStepLinks(item: item, index: index, isNow: isNow).padding(.horizontal, -t.sp10) }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var badge: some View {
        ZStack {
            Circle().fill(isDone ? t.good : isNow ? t.focus : .clear)
            if !isDone, !isNow { Circle().strokeBorder(t.inkMuted, lineWidth: t.hairline * 1.5) }
            if isDone || hovering {
                Image(systemName: "checkmark").font(.system(size: t.symbolSmall - t.sp2, weight: .bold)).foregroundStyle(isDone || isNow ? t.onFocus : t.ink)
            } else {
                Text(verbatim: String(index + 1)).style(\.micro).foregroundStyle(isNow ? t.onFocus : t.inkMuted)
            }
        }
        .frame(width: t.stepBadge, height: t.stepBadge)
        .contentShape(Circle())
    }
}

/// What to open for a step, a line each. Of a long list the next ones show; the rest is a click away.
private struct QuantStepLinks: View {
    private static let shown = 5
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var all = false
    let item: QuantPlan.Item
    let index: Int
    let isNow: Bool

    var body: some View {
        let marks = store.quantMarks, links = item.steps[index].links, next = marks.next(index, of: item)
        // Two more than it would show are not worth hiding.
        let isLong = links.count > Self.shown + 2 && !all
        let from = isLong ? min(next.flatMap(links.firstIndex) ?? 0, links.count - Self.shown) : 0, to = isLong ? from + Self.shown : links.count
        VStack(alignment: .leading, spacing: 0) {
            if from > 0 { rest("\(from) before these", links[..<from]) }
            ForEach(Array(links[from..<to].enumerated()), id: \.offset) { _, link in
                QuantLinkLine(link: link, isOpened: marks.isOpened(link, of: item), isNext: isNow && link == next) { store.openQuant(link, of: item) }
            }
            if to < links.count { rest("\(links.count - to) more", links[to...]) }
            if all { Button { all = false } label: { quiet("Show fewer") }.buttonStyle(.plain) }
        }
    }

    private func rest(_ words: String, _ links: ArraySlice<QuantPlan.Link>) -> some View {
        let minutes = links.compactMap(\.minutes).reduce(0, +)
        return Button { all = true } label: { quiet(minutes > 0 ? "\(words), \(Derived.hoursWords(Double(minutes) / 60))" : words) }.buttonStyle(.plain)
    }

    private func quiet(_ words: String) -> some View {
        Text(verbatim: words).style(\.small, \.inkMuted).underline().padding(.horizontal, t.sp10).padding(.vertical, t.sp6).contentShape(Rectangle())
    }
}

/// A link as a line: what it is, its name, and its length or where it leads. One he opened says so.
private struct QuantLinkLine: View {
    @Environment(\.theme) private var t
    @State private var hovering = false
    let link: QuantPlan.Link
    let isOpened: Bool
    let isNext: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: t.sp8) {
                Image(systemName: link.symbol).font(.system(size: t.symbolSmall, weight: .medium)).foregroundStyle(t.inkMuted).frame(width: t.sp20)
                Text(verbatim: link.label).style(\.small, isOpened ? \.inkMuted : \.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: t.sp12)
                Text(verbatim: isOpened ? "opened" : link.fact).style(\.small, \.inkMuted).fixedSize()
            }
            .padding(.horizontal, t.sp10)
            .padding(.vertical, t.sp6)
            .background(isNext || hovering ? t.raised : .clear, in: RoundedRectangle(cornerRadius: t.radiusNav))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(Text(verbatim: "Open \(link.label)"))
        .accessibilityValue(Text(verbatim: isOpened ? "Opened" : link.fact))
    }
}
