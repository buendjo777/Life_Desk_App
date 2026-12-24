import SwiftUI

/// One section of a tab. Its `width` is its design width at 1440 pt: the main column's sections are
/// packed left to right into rows of `TabLayout.rowWidth`, and each row stretches to fit.
struct DeskSection: Identifiable {
    /// Where a section stands on the page.
    enum Slot: String, CaseIterable, Identifiable {
        case lead = "Left of the gauge", gauge = "The gauge", side = "Right of the gauge", main = "Below", rail = "Below, on the right"
        var id: String { rawValue }
        /// Saved in the preferences: never rename a case.
        var key: String { String(describing: self) }
        init?(key: String) {
            guard let slot = Self.allCases.first(where: { $0.key == key }) else { return nil }
            self = slot
        }
    }

    let id: String
    let title: String
    var slot = Slot.main
    var width = TabLayout.rowWidth
    /// Longer than the gauge it stands beside: the page then goes on around the gauge, without waiting for the end of the block.
    var isLong = false
    /// It stands in another place than the one it was made for.
    private(set) var isMoved = false
    /// Off until he asks for it in Customise: what it shows stands somewhere else already.
    private(set) var isSpare = false
    let view: AnyView

    init<V: View>(_ id: String, _ title: String, slot: Slot = .main, width: CGFloat = TabLayout.rowWidth, isLong: Bool = false, isSpare: Bool = false, @ViewBuilder view: () -> V) {
        self.id = id
        self.isLong = isLong
        self.isSpare = isSpare
        self.title = title
        self.slot = slot
        self.width = width
        self.view = AnyView(view())
    }

    /// The same block in the place he gave it, which need not be another one. One that was not made for the full width takes half of it.
    func moved(to slot: Slot) -> DeskSection {
        var copy = self
        copy.isSpare = false
        guard slot != self.slot else { return copy }
        if slot == .main { copy.width = TabLayout.rowWidth / 2 }
        copy.slot = slot
        copy.isMoved = true
        return copy
    }

    /// The gauge itself: the page draws it, so that it stays one view from tab to tab. Here it can only be hidden.
    init(gauge id: String, _ title: String) {
        self.init(id, title, slot: .gauge) { EmptyView() }
    }
}

/// Ids of sections that code outside `TabLayout` refers to. They are saved in user preferences: never change a value.
enum SectionID {
    static let todayHealth = "today.health"
    static let todayList = "today.list"
    static let finishedExam = "study.done"
    /// All of the quant plan's blocks begin like this.
    static let quant = "quant."
    static let quantWeek = "quant.week"
}

/// Every tab's cards and sections, listed once. Adding, removing or reordering one is a one-line change.
/// Customise (View → Customise…) stores a per-tab order and hidden set on top of these defaults.
enum TabLayout {
    /// The content column's width in the 1440 pt design.
    static let rowWidth: CGFloat = 788

    @MainActor static func sections(for tab: Tab) -> [DeskSection] {
        switch tab {
        case .today: [
            DeskSection("today.deadlines", "Deadlines", slot: .lead) { DeadlinesCard() },
            DeskSection(gauge: "today.gauge", "The day"),
            DeskSection("today.timeline", "Timeline", slot: .side) { DayTimeline() },
            DeskSection("today.three", "Today's three") { TodaysThree() },
            DeskSection(SectionID.todayList, "Today's list", width: 386) { TodayList() },
            DeskSection("today.emails", "Important emails", width: 386) { EmailList() },
            DeskSection("today.drafts", "Drafts", width: 386) { DraftList() },
            DeskSection("today.waiting", "Waiting", width: 386) { WaitingList() },
            DeskSection("today.confirm", "Needs confirmation", slot: .rail) { ConfirmCard() },
            DeskSection("today.study", "Study today", slot: .rail) { StudyTargetCard(label: "Study today", onToday: true) },
            DeskSection("today.calendar", "Month calendar", slot: .rail) { MonthCalendar() },
            DeskSection(SectionID.todayHealth, "Health", slot: .rail) { HealthCard() },
        ]
        case .year: [
            DeskSection("year.totals", "The rings", slot: .lead) { YearTotalsList() },
            DeskSection(gauge: "year.gauge", "The year"),
            DeskSection("year.day", "The day pointed at", slot: .side) { YearDayList() },
            DeskSection("year.patterns", "What goes with what") { PatternList() },
        ]
        case .own1, .own2, .own3: [
            DeskSection(gauge: "own.gauge", "The gauge"),
        ]
        case .studying: [
            DeskSection("study.parts", "Parts of the plan", slot: .lead) { StudyParts() },
            DeskSection(gauge: "study.gauge", "The exam or the quant weeks"),
            DeskSection("study.target", "Today's target", slot: .side) { StudyTargetCard() },
            DeskSection("study.lists", "Lists") { StudyLists() },
            DeskSection("study.review", "Review") { StudyReview() },
            DeskSection("study.theory", "Theory", width: 394) { TopicColumn(title: "Theory", theory: true) },
            DeskSection("study.problems", "Problems", width: 394) { TopicColumn(title: "Problems", theory: false) },
            DeskSection("study.plan", "Plan chart", width: 394) { PlanChartCard() },
            DeskSection("study.papers", "Past papers", width: 394) { PaperList() },
            DeskSection(SectionID.quantWeek, "Quant: the week", slot: .lead, isLong: true) { QuantWeek() },
            DeskSection("quant.dates", "Quant: next dates", slot: .side) { QuantDates() },
            DeskSection("quant.road", "Quant: the parts of the plan", slot: .side) { QuantRoad() },
            // The pop-up holds these. Who wants one on the page as well switches it on in Customise.
            DeskSection("quant.progress", "Quant: progress", isSpare: true) { QuantProgress() },
            DeskSection("quant.projects", "Quant: projects", isSpare: true) { QuantProjects() },
            DeskSection("quant.firms", "Quant: firms", isSpare: true) { QuantFirms() },
            DeskSection("quant.know", "Quant: what to know", slot: .rail, isSpare: true) { QuantKnow() },
            DeskSection("quant.tests", "Quant: tests", slot: .rail, isSpare: true) { QuantTests() },
            DeskSection("quant.offers", "Quant: offers", slot: .rail, isSpare: true) { QuantOffers() },
            DeskSection("quant.notes", "Quant: notes", slot: .rail, isSpare: true) { QuantNotes() },
            DeskSection(SectionID.finishedExam, "Finished exam") { FinishedExam() },
        ]
        case .projects: [
            projectSection(.active, slot: .lead),
            DeskSection(gauge: "projects.gauge", "Dates ahead"),
            projectSection(.waiting, slot: .side),
            projectSection(.frozen, slot: .side),
            projectSection(.idea, slot: .main),
        ]
        case .internships: [
            DeskSection(gauge: "internships.gauge", "Dates ahead"),
            DeskSection("internships.next", "Later deadlines", slot: .side) { LaterDeadlines(tab: .internships) },
        ] + Derived.targetStatuses.map { status in
            DeskSection("internships.\(status.rawValue)", status.label, slot: .lead) { TargetCountCard(status: status) }
        } + [DeskSection("internships.targets", "Targets") { TargetsTable() }]
        case .uni: [
            DeskSection("uni.programmes", "Programmes", slot: .lead) { ProgrammeList() },
            DeskSection(gauge: "uni.gauge", "Dates ahead"),
            DeskSection("uni.steps", "Next steps", slot: .side) { ProgrammeSteps() },
            DeskSection("uni.grid", "Step grid") { StepGridBlock() },
            DeskSection("uni.contacts", "Contacts") { ContactsBoard() },
        ]
        case .tutoring: [
            DeskSection("tutoring.thisMonth", "This month so far", slot: .lead) { MoneyCard(kind: .month) },
            DeskSection("tutoring.owed", "Owed", slot: .lead) { MoneyCard(kind: .owed) },
            DeskSection("tutoring.donut", "This year", slot: .lead) { MoneyCard(kind: .year) },
            DeskSection(gauge: "tutoring.gauge", "Hours this month"),
            DeskSection("tutoring.week", "This week's lessons", slot: .side) { WeekLessons() },
            DeskSection("tutoring.waiting", "Waiting for payment", width: 394) { WaitingPayments() },
            DeskSection("tutoring.monthEnd", "Month end", width: 394) { MonthEnd() },
            DeskSection("tutoring.month", "This month") { TutoringMonthList() },
            DeskSection("tutoring.payments", "Payments") { PaymentsTable() },
        ]
        case .history: [
            DeskSection("history.allTime", "All time", slot: .lead) { HistoryStat(kind: .allTime) },
            DeskSection("history.best", "Best month", slot: .lead) { HistoryStat(kind: .best) },
            DeskSection(gauge: "history.gauge", "Earned this year"),
            DeskSection("history.years", "By year", slot: .side) { YearTotals() },
            DeskSection("history.months", "Monthly earnings") { EarningsBars() },
            DeskSection("history.students", "By student") { StudentTotals() },
        ]
        case .finance: [
            DeskSection("finance.balance", "Balance", slot: .lead) { FinanceStat(kind: .balance) },
            DeskSection("finance.received", "Received this month", slot: .lead) { FinanceStat(kind: .received) },
            DeskSection(gauge: "finance.gauge", "Spent this month"),
            DeskSection("finance.categories", "By category", slot: .side) { CategoryCard() },
            DeskSection("finance.ahead", "Money ahead") { MoneyAhead() },
            DeskSection("finance.insights", "Insights") { InsightGrid() },
            DeskSection("finance.budgets", "Budgets", width: 394) { Budgets() },
            DeskSection("finance.fixed", "Fixed costs", width: 394) { FixedCosts() },
            DeskSection("finance.calendar", "Calendar") { SpendingCalendar() },
            DeskSection("finance.trips", "Places and trips") { TripsCard() },
            DeskSection("finance.months", "Monthly spending") { SpendingBars() },
            DeskSection("finance.places", "Where it goes", width: 394) { TopPlaces() },
            DeskSection("finance.payments", "Payments", width: 394) { RecentPayments() },
        ]
        case .health: [
            DeskSection("health.ready", "Readiness", slot: .lead) { ReadinessList() },
            DeskSection("health.sessions", "Sessions", slot: .rail) { HealthStat(kind: .sessions) },
            DeskSection("health.distance", "Distance", slot: .rail) { HealthStat(kind: .distance) },
            DeskSection("health.streak", "Streak", slot: .rail) { StreakGrid() },
            DeskSection(gauge: "health.gauge", "Time this week"),
            DeskSection("health.activities", "Activities", slot: .side) { ActivityList() },
            DeskSection("health.nights", "Nights") { NightsChart() },
            DeskSection("health.weeks", "12-week bars") { WeekBarsCard() },
        ]
        case .system: [
            DeskSection("system.latest", "Latest run", slot: .lead) { LatestRunCard() },
            DeskSection(gauge: "system.gauge", "The last 14 nights"),
            DeskSection("system.models", "Models", slot: .side) { ModelsCard() },
            DeskSection("system.step", "In step") { InStepList() },
            DeskSection("system.history", "Run history") { RunHistory() },
            DeskSection("system.portfolio", "Portfolio page") { PortfolioLink() },
        ]
        case .portfolio: [
            DeskSection("portfolio.intro", "What it does", width: 500) { PortfolioIntro() },
            DeskSection("portfolio.evaluation", "Evaluation", width: 288) { PortfolioEvaluation() },
            DeskSection("portfolio.architecture", "Architecture") { ArchitectureDiagram() },
            DeskSection("portfolio.agents", "Agents", width: 320) { PortfolioAgents() },
            DeskSection("portfolio.costs", "Cost and failures", width: 468) { PortfolioCosts() },
        ]
        }
    }

    @MainActor private static func projectSection(_ status: ProjectStatus, slot: DeskSection.Slot) -> DeskSection {
        DeskSection("projects.\(status.rawValue)", status.title, slot: slot) { ProjectColumn(status: status) }
    }

    /// The tab's sections for one slot, in the saved order, without the hidden ones.
    @MainActor static func arranged(_ tab: Tab, _ slot: DeskSection.Slot, prefs: TabPrefs?) -> [DeskSection] {
        ordered(tab, prefs: prefs).filter { $0.slot == slot && !isOff($0, prefs) }
    }

    /// He hid it, or it is a spare one he never asked for.
    static func isOff(_ section: DeskSection, _ prefs: TabPrefs?) -> Bool { section.isSpare || prefs?.hidden.contains(section.id) == true }

    /// The blocks a tab shows now, in the saved order: without the hidden ones and those with nothing to show.
    @MainActor static func shown(_ tab: Tab, prefs: TabPrefs?, _ d: Derived) -> [DeskSection] {
        ordered(tab, prefs: prefs).filter { !isOff($0, prefs) && d.shows($0.id) }
    }

    /// Studying has two subjects, the exam and the quant plan. One leads and has the page; the other's blocks are a part of its own under it.
    static func isUnder(_ block: DeskSection, on tab: Tab, _ d: Derived) -> Bool {
        guard tab == .studying, d.quant != nil else { return false }
        return d.examLeads ? block.id.hasPrefix(SectionID.quant) : block.id == SectionID.finishedExam && !block.isMoved
    }

    /// The blocks of an exam that is over, to look back at: how far he got beside the papers, then the rest in the order he gave them.
    /// Its gauge and its target for today have nothing to say any more.
    @MainActor static func exam(_ prefs: TabPrefs?) -> [DeskSection] {
        let first = ["study.parts", "study.plan"], gone = ["study.gauge", "study.target", SectionID.finishedExam]
        let blocks = ordered(.studying, prefs: prefs).filter { $0.id.hasPrefix("study.") && !gone.contains($0.id) && !isOff($0, prefs) }
        return blocks.filter { first.contains($0.id) }.map { block in
            var block = block
            block.width = rowWidth / 2
            return block
        } + blocks.filter { !first.contains($0.id) }
    }

    /// All of the tab's sections in the saved order. One that is newer than the order stands next to the neighbour it has by default,
    /// so that it is not lost at the foot of the page. A block he took from another tab goes last.
    @MainActor static func ordered(_ tab: Tab, prefs: TabPrefs?) -> [DeskSection] {
        let all = placed(tab, prefs?.places ?? [:])
        guard let order = prefs?.order, !order.isEmpty else { return all }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let own = Set(sections(for: tab).map(\.id))
        var result = all.filter { rank[$0.id] != nil }.sorted { rank[$0.id, default: 0] < rank[$1.id, default: 0] }
        for (index, section) in all.enumerated() where rank[section.id] == nil {
            let before = all[..<index].last { $0.slot == section.slot }?.id
            if !own.contains(section.id) {
                result.append(section)
            } else if let before, let place = result.firstIndex(where: { $0.id == before }) {
                result.insert(section, at: place + 1)
            } else {
                result.insert(section, at: result.firstIndex { $0.slot == section.slot } ?? result.count)
            }
        }
        return result
    }

    /// The tab's own blocks where he moved them, then the ones he took from other tabs.
    @MainActor private static func placed(_ tab: Tab, _ places: [String: String]) -> [DeskSection] {
        let own = sections(for: tab)
        guard !places.isEmpty else { return own }
        let taken = Set(places.keys).subtracting(own.map(\.id))
        let extra = taken.isEmpty ? [] : catalogue.flatMap(\.blocks).filter { taken.contains($0.id) }
        return (own + extra).map { block in places[block.id].flatMap(DeskSection.Slot.init(key:)).map(block.moved) ?? block }
    }

    /// Every block there is, by the tab it comes from: what Customise offers to add.
    @MainActor static var catalogue: [(tab: Tab, blocks: [DeskSection])] {
        Tab.sidebar.filter { !$0.isOwn }.map { tab in (tab, sections(for: tab).filter { $0.slot != .gauge }) }.filter { !$0.blocks.isEmpty }
    }

    /// The gauges to choose from: each tab's own, by its name. Studying's has the name of what it shows now.
    @MainActor static func gauges(_ d: Derived) -> [(tab: Tab, title: String)] {
        Tab.sidebar.filter { !$0.isOwn }.compactMap { tab in
            sections(for: tab).first { $0.slot == .gauge }.map { gauge in
                (tab, tab != .studying ? gauge.title : d.examLeads || d.quant == nil ? "Days to the exam" : "The quant weeks")
            }
        }
    }

    /// The sections of each place on the page together, so that neighbours in Customise are neighbours on the page.
    static func bySlot(_ sections: [DeskSection]) -> [DeskSection] {
        DeskSection.Slot.allCases.flatMap { slot in sections.filter { $0.slot == slot } }
    }

    /// Packs design widths left to right into rows no wider than `capacity`: the indices of each row.
    static func rows(_ widths: [CGFloat], capacity: CGFloat = rowWidth) -> [[Int]] {
        var rows: [[Int]] = []
        var used: CGFloat = 0
        let slack: CGFloat = 24
        for (index, width) in widths.enumerated() {
            if rows.isEmpty || used + width > capacity + slack {
                rows.append([index])
                used = width
            } else {
                rows[rows.count - 1].append(index)
                used += width
            }
        }
        return rows
    }
}

/// Flows the main column's sections into rows, each stretched to the column's width and shared in proportion
/// to the sections' design widths. A column narrower than the design packs fewer sections per row instead of
/// squeezing them; a wider one keeps the design's rows.
struct SectionRows: Layout {
    let widths: [CGFloat]
    /// Between the sections of a row, and between rows.
    let spacing: CGFloat
    let rowSpacing: CGFloat

    private func rows(_ total: CGFloat, count: Int) -> [[Int]] {
        TabLayout.rows(Array(widths.prefix(count)), capacity: min(total, TabLayout.rowWidth))
    }

    private func shares(_ row: [Int], total: CGFloat) -> [CGFloat] {
        let available = max(0, total - spacing * CGFloat(max(0, row.count - 1)))
        let sum = max(row.map { widths[$0] }.reduce(0, +), 1)
        return row.map { available * widths[$0] / sum }
    }

    private func heights(_ total: CGFloat, subviews: Subviews) -> [CGFloat] {
        rows(total, count: subviews.count).map { row in
            zip(row, shares(row, total: total)).map { index, width in
                subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            }.max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? TabLayout.rowWidth
        // A section with nothing to show takes no gap either.
        let rowHeights = heights(total, subviews: subviews).filter { $0 > 0 }
        return CGSize(width: total, height: rowHeights.reduce(0, +) + rowSpacing * CGFloat(max(0, rowHeights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rowHeights = heights(bounds.width, subviews: subviews)
        var y = bounds.minY
        for (row, height) in zip(rows(bounds.width, count: subviews.count), rowHeights) {
            var x = bounds.minX
            for (index, width) in zip(row, shares(row, total: bounds.width)) {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: height))
                x += width + spacing
            }
            if height > 0 { y += height + rowSpacing }
        }
    }
}

/// The main column's sections, flowed into rows.
struct SectionFlow: View {
    @Environment(\.theme) private var t
    let sections: [DeskSection]

    var body: some View {
        SectionRows(widths: sections.map(\.width), spacing: t.gutter, rowSpacing: t.sectionGap) {
            // One view per section, whatever it draws.
            ForEach(sections) { section in ZStack(alignment: .topLeading) { section.view } }
        }
    }
}
