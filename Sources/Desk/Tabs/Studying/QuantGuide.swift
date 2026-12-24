import SwiftUI

/// The pop-up that holds the whole quant plan: his goals and the pages of the plan on the left, the chosen one on the right.
/// Escape, the cross and a click beside it close it.
struct QuantGuide: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let page: GuidePage

    var body: some View {
        ZStack {
            SteppedBack { store.guide = nil }
            HStack(spacing: 0) {
                GuideList(page: page).frame(width: t.guideList).background(t.raised.opacity(t.pastOpacity))
                VStack(spacing: 0) {
                    // What went wrong with a tick would stand behind the pop-up.
                    if let banner = store.banner { BannerView(message: banner).padding([.horizontal, .top], t.sp12).padding(.trailing, t.sp32) }
                    GuideBody(page: page)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) { IconButton(symbol: "xmark", label: "Close") { store.guide = nil }.padding(t.sp20 - t.sp2) }
            }
            .frame(maxWidth: t.guideMax.width, maxHeight: t.guideMax.height)
            .clipShape(RoundedRectangle(cornerRadius: t.radiusPanel))
            .raisedPanel(shadow: true)
            .padding(.top, t.barHeight - t.sp6)
            .padding(.horizontal, t.margin)
            .padding(.bottom, t.sp20)
        }
        .environment(\.isGuide, true)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("The quant plan")
    }
}

private struct IsGuideKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// A block of the plan stands in the pop-up, not on a page: its title leads the page there.
    var isGuide: Bool {
        get { self[IsGuideKey.self] }
        set { self[IsGuideKey.self] = newValue }
    }
}

/// The title of a part of the plan. In the pop-up it is the page's title, with the notes the part comes from beside it.
struct QuantHeader<Trailing: View>: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.isGuide) private var isGuide
    let title: String
    var subtitle: String?
    let page: GuidePage
    @ViewBuilder var trailing: Trailing

    var body: some View {
        if isGuide {
            VStack(alignment: .leading, spacing: t.sp10) {
                GuideTitle(title: title, under: subtitle) {
                    ForEach(store.d.quantNotes(behind: page), id: \.path) { note in
                        Button(note.title == page.notes.first ? "Read the note" : note.title) { store.guide = .note(note.path) }.buttonStyle(.deskSecondary)
                    }
                }
                trailing
            }
            .padding(.bottom, t.sp12)
        } else {
            SectionHeader(title: title, subtitle: subtitle) { trailing }
        }
    }
}

extension QuantHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, page: GuidePage) { self.init(title: title, subtitle: subtitle, page: page) { EmptyView() } }
}

/// The first line of a page of the pop-up. The cross stands on the same line, in the margin.
private struct GuideTitle<Trailing: View>: View {
    @Environment(\.theme) private var t
    let title: String
    var under: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: t.sp6) {
            VStack(alignment: .leading, spacing: t.sp4) {
                Text(verbatim: title).style(\.headline, \.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let under { Text(verbatim: under).style(\.small, \.inkMuted) }
            }
            Spacer(minLength: t.sp12)
            trailing
        }
    }
}

// MARK: The list

/// The goals of the week the open page belongs to, and the other pages.
private struct GuideList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let page: GuidePage

    private var week: QuantPlan.Week? {
        if case .goal(let id) = page { return store.d.quantWeek(of: id) }
        return store.d.quantWeek(store.d.quantNow)
    }

    var body: some View {
        let d = store.d, goal = store.quantGoal, entry = d.guideEntry(page)
        Scroller {
            VStack(alignment: .leading, spacing: 0) {
                if let week {
                    title(week.id == d.quantNow ? "This week" : "Week \(week.number)")
                    ForEach(d.guideGoals(week, page, now: goal?.id)) { item in
                        GuideLine(title: item.title, mark: d.isDone(item) ? .done : item.id == goal?.id ? .now : nil, isOn: page == .goal(item.id)) { store.guide = .goal(item.id) }
                    }
                }
                title("Plan and notes").padding(.top, week == nil ? 0 : t.sp16)
                ForEach(d.guidePages, id: \.page) { line in GuideLine(title: line.title, isOn: line.page == entry) { store.guide = line.page } }
            }
            .padding(.horizontal, t.sp10)
            .padding(.vertical, t.sp16)
        }
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).style(\.small, \.inkMuted).padding(.horizontal, t.sp8).padding(.bottom, t.sp4).accessibilityAddTraits(.isHeader)
    }
}

/// A line of the pop-up's list.
private struct GuideLine: View {
    enum Mark { case done, now }
    @Environment(\.theme) private var t
    @State private var hovering = false
    let title: String
    var mark: Mark?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                Text(verbatim: title).style(\.nav, mark == .done ? \.inkMuted : \.ink).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                switch mark {
                case .done: Image(systemName: "checkmark").font(.system(size: t.symbolSmall - t.sp2, weight: .bold)).foregroundStyle(t.good)
                case .now: Circle().fill(t.focus).frame(width: t.dot, height: t.dot)
                case nil: EmptyView()
                }
            }
            .padding(.horizontal, t.sp8)
            .padding(.vertical, t.sp4)
            .background(isOn || hovering ? t.raised : .clear, in: RoundedRectangle(cornerRadius: t.radiusNav))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityValue(Text(verbatim: mark == .done ? "Done" : mark == .now ? "Now" : ""))
    }
}

extension Derived {
    /// The goals the list names: the one he is on first, as on the page behind, then the others of the week at its size, and the open
    /// one even when it is an extra.
    func guideGoals(_ week: QuantPlan.Week, _ page: GuidePage, now: String?) -> [QuantPlan.Item] {
        var items = quantItems(week)
        if case .goal(let id) = page, !items.contains(where: { $0.id == id }), let open = quantItem(id) { items.append(open) }
        return items.filter { $0.id == now } + items.filter { $0.id != now }
    }
}

// MARK: The page

private struct GuideBody: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let page: GuidePage

    var body: some View {
        ScrollViewReader { scroll in
            Scroller {
                content
                    .frame(maxWidth: t.guideText, alignment: .leading)
                    .padding(.horizontal, t.sp24 + t.sp4)
                    .padding(.vertical, t.sp20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Another page starts at its top; the same one stays where it is while something on it opens.
            .id(page.place)
            .onChange(of: page, initial: true) {
                guard let spot = page.spot else { return }
                DispatchQueue.main.async { scroll.scrollTo(spot, anchor: .top) }
            }
        }
    }

    @ViewBuilder private var content: some View {
        let d = store.d
        switch page {
        case .goal(let id):
            if let item = d.quantItem(id) { QuantGoal(item: item) } else { EmptyState(line: "This goal is no longer in the plan.") }
        case .weeks(let open): QuantWeeks(open: open)
        case .progress:
            VStack(alignment: .leading, spacing: t.sectionGap) { QuantProgress(); QuantKnow() }
        case .projects: QuantProjects()
        case .tests: QuantTests()
        case .firms:
            VStack(alignment: .leading, spacing: t.sectionGap) { QuantFirms(); QuantOffers() }
        case .note(let path, let heading):
            if let note = d.quantNotes.first(where: { $0.path == path }) { QuantNotePage(note: note, heading: heading) } else { EmptyState(line: "\(path) is no longer there.") }
        }
    }
}

extension GuidePage {
    /// What stays the same while something on the page opens.
    var place: GuidePage {
        switch self {
        case .weeks: .weeks(nil)
        case .note(let path, _): .note(path)
        default: self
        }
    }

    /// Where the page opens, when that is not its top.
    var spot: String? {
        switch self {
        case .weeks(let week?): "week \(week)"
        case .note(_, let heading?): "heading \(heading)"
        default: nil
        }
    }
}

/// Every week of the plan by its parts. One of them stands open, with its goals.
private struct QuantWeeks: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let open: Int?

    var body: some View {
        let d = store.d, weeks = d.quant?.weeks ?? []
        let span = weeks.first.map { "\(d.cal.format($0.start, "d MMM yyyy")) to \(d.cal.format(weeks[weeks.count - 1].end, "d MMM yyyy"))" }
        VStack(alignment: .leading, spacing: 0) {
            QuantHeader(title: "All weeks", subtitle: span, page: .weeks(nil))
            ForEach(Array(d.quantParts.enumerated()), id: \.offset) { index, part in
                // The first week of a part opens at the name of the part.
                let first = part.phase == nil ? nil : part.weeks.first?.id
                if let phase = part.phase, let first { heading(phase, first: index == 0).id("week \(first)") }
                ForEach(part.weeks) { row($0, d, spot: $0.id == first ? "line \($0.id)" : "week \($0.id)") }
            }
            if let autumn = d.quant?.autumn, !autumn.isEmpty {
                if let phase = d.quant?.later { heading(phase, first: false).id("week \(weeks.count)") }
                ForEach(autumn) { QuantMonth(line: $0) }
            }
        }
    }

    private func heading(_ phase: QuantPlan.Phase, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: t.sp2) {
            Text(verbatim: phase.name).style(\.section, \.ink)
            if let line = phase.line { QuantText(text: line, muted: true) }
        }
        .padding(.top, first ? t.sp4 : t.sp24)
        .padding(.bottom, t.sp8)
    }

    @ViewBuilder private func row(_ week: QuantPlan.Week, _ d: Derived, spot: String) -> some View {
        let isOpen = open == week.id, progress = d.progress(week), now = week.id == d.quantNow
        WeekLine(week: week, progress: progress, now: now, isOpen: isOpen) { store.guide = .weeks(isOpen ? nil : week.id) }.id(spot)
        if isOpen {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(week.dates.enumerated()), id: \.offset) { _, day in
                    QuantText(text: [day.date.map(d.cal.weekdayDay), day.text].compactMap { $0 }.joined(separator: ": "), muted: true).padding(.bottom, t.sp8)
                }
                ForEach(d.quantItems(week)) { QuantRow(item: $0) }
                if d.quantItems(week).isEmpty { QuantText(text: "Nothing in a week of this size.", muted: true) }
            }
            .padding(.leading, WeekLine.names)
            .padding(.bottom, t.sp16)
        }
    }
}

/// A week in the list of all: its number, what it is about, when it starts and how much of it is done.
private struct WeekLine: View {
    static let names: CGFloat = 64
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var hovering = false
    let week: QuantPlan.Week
    let progress: Derived.Progress
    let now: Bool
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        let past = week.id < store.d.quantNow
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                HStack(spacing: t.sp6) {
                    if now { Circle().fill(t.focus).frame(width: t.dot, height: t.dot) }
                    Text(verbatim: now ? "Now" : "Week \(week.number)").style(now ? \.smallStrong : \.small, now ? \.ink : \.inkMuted)
                }
                .frame(width: Self.names, alignment: .leading)
                Text(verbatim: week.theme ?? "Week \(week.number)").style(\.rowTitle, past ? \.inkMuted : \.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: t.sp12)
                Text(verbatim: store.d.cal.shortDay(week.start)).style(\.small, \.inkMuted).fixedSize()
                Text(verbatim: "\(progress.done) of \(progress.total)").style(\.small, progress.done > 0 ? \.ink : \.inkMuted).fixedSize().frame(width: t.sp32 + t.sp20, alignment: .trailing)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: t.symbolSmall - t.sp2, weight: .bold)).foregroundStyle(t.inkMuted).frame(width: t.sp24, alignment: .trailing)
            }
            .padding(.vertical, t.sp8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(RowPlate(hovering: hovering))
        .onHover { hovering = $0 }
        .accessibilityValue(Text(verbatim: isOpen ? "Open" : "Closed"))
    }
}

/// One of his notes, whole. A long one is folded at its headings, so that it starts as a list of what is in it.
private struct QuantNotePage: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let note: QuantNote
    let heading: String?

    var body: some View {
        // The overview is there to be read: its first parts stand open, and the list of notes is the one beside it already.
        let isOverview = note.title == "Plan"
        let sections = Parse.note(note.text ?? "").filter { !(isOverview && $0.isIndex) }
        let titles = sections.compactMap(\.title), folded = titles.count > 3, standing = isOverview ? Set(titles.prefix(2)) : []
        // The name it has in the list, so that the two agree.
        let name = store.d.guidePages.first { $0.page == .note(note.path) }?.title ?? note.title
        VStack(alignment: .leading, spacing: 0) {
            GuideTitle(title: name) {
                if folded {
                    let isOpen = titles.allSatisfy { store.quantFolds[fold($0)] ?? standing.contains($0) }
                    Button(isOpen ? "Close all" : "Open all") { store.quantFolds.merge(titles.map { (fold($0), !isOpen) }) { $1 } }.buttonStyle(.deskSecondary)
                }
                LinkButton(title: "Open in Obsidian", url: Links.obsidian(vault: store.vaultName, file: note.path))
            }
            .padding(.bottom, t.sp12)
            if note.text == nil { EmptyState(line: "\(note.path) could not be read.") }
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                if let title = section.title {
                    if folded {
                        QuantFold(id: fold(title), title: title, standing: standing.contains(title)) { NoteBlocks(blocks: section.blocks).padding(.top, t.sp4).padding(.bottom, t.sp20) }.id("heading \(title)")
                    } else {
                        VStack(alignment: .leading, spacing: t.sp8) {
                            Text(verbatim: title).style(\.section, \.ink)
                            NoteBlocks(blocks: section.blocks)
                        }
                        .padding(.top, index == 0 ? 0 : t.sp24)
                        .id("heading \(title)")
                    }
                } else {
                    NoteBlocks(blocks: section.blocks).padding(.bottom, t.sp16)
                }
            }
        }
        // He came for this part, so it opens even if he had closed it.
        .onChange(of: heading, initial: true) { if let heading { store.quantFolds[fold(heading)] = true } }
    }

    private func fold(_ title: String) -> String { "\(note.path)#\(title)" }
}
