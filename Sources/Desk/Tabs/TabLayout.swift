import SwiftUI

/// One card or section of a tab. Its `width` is its design width at 1440 pt: sections are
/// packed left to right into rows of `TabLayout.rowWidth`, and each row stretches to fit.
struct DeskSection: Identifiable {
    enum Slot { case main, rail }

    let id: String
    let title: String
    var slot = Slot.main
    var width = TabLayout.rowWidth
    let view: AnyView

    init<V: View>(_ id: String, _ title: String, slot: Slot = .main, width: CGFloat = TabLayout.rowWidth, @ViewBuilder view: () -> V) {
        self.id = id
        self.title = title
        self.slot = slot
        self.width = width
        self.view = AnyView(view())
    }
}

/// Ids of sections that code outside `TabLayout` refers to. They are saved in user preferences: never change a value.
enum SectionID {
    static let todayHealth = "today.health"
    static let todayList = "today.list"
}

/// Every tab's cards and sections, listed once. Adding, removing or reordering one is a one-line change.
/// Customise (View → Customise…) stores a per-tab order and hidden set on top of these defaults.
enum TabLayout {
    /// The content column's width in the 1440 pt design.
    static let rowWidth: CGFloat = 788

    @MainActor static func sections(for tab: Tab) -> [DeskSection] {
        switch tab {
        case .today: [
            DeskSection("today.deadlines", "Deadlines", width: 300) { DeadlinesCard() },
            DeskSection("today.today", "Today", width: 472) { TodayCard() },
            DeskSection("today.inbox", "Inbox", width: 420) { InboxCard() },
            DeskSection(SectionID.todayHealth, "Health", width: 352) { HealthCard() },
            DeskSection(SectionID.todayList, "Today's list", width: 386) { TodayList() },
            DeskSection("today.emails", "Important emails", width: 386) { EmailList() },
            DeskSection("today.drafts", "Drafts", width: 386) { DraftList() },
            DeskSection("today.waiting", "Waiting", width: 386) { WaitingList() },
            DeskSection("today.calendar", "Month calendar", slot: .rail) { MonthCalendar() },
            DeskSection("today.confirm", "Needs confirmation", slot: .rail) { ConfirmCard() },
            DeskSection("today.study", "Study today", slot: .rail) { StudyTargetCard(label: "Study today", onToday: true) },
            DeskSection("today.timeline", "Timeline", slot: .rail) { DayTimeline() },
        ]
        case .studying: [
            DeskSection("study.done", "Finished exam") { FinishedExam() },
            DeskSection("study.review", "Review") { WhileStudying { StudyReview() } },
            DeskSection("study.hero", "Exam countdown", width: 500) { WhileStudying { StudyHero() } },
            DeskSection("study.target", "Today's target", width: 288) { WhileStudying { StudyTargetCard() } },
            DeskSection("study.lists", "Lists") { WhileStudying { StudyLists() } },
            DeskSection("study.theory", "Theory", width: 394) { WhileStudying { TopicColumn(title: "Theory", theory: true) } },
            DeskSection("study.problems", "Problems", width: 394) { WhileStudying { TopicColumn(title: "Problems", theory: false) } },
            DeskSection("study.plan", "Plan chart", width: 394) { WhileStudying { PlanChartCard() } },
            DeskSection("study.papers", "Past papers", width: 394) { WhileStudying { PaperList() } },
        ]
        case .projects: ProjectStatus.allCases.map { status in
            DeskSection("projects.\(status.rawValue)", status.title, width: 197) { ProjectColumn(status: status) }
        }
        case .internships: Derived.targetStatuses.map { status in
            DeskSection("internships.\(status.rawValue)", status.label, width: 197) { TargetCountCard(status: status) }
        } + [DeskSection("internships.targets", "Targets") { TargetsTable() }]
        case .uni: [
            DeskSection("uni.runway", "Deadline runway") { UniRunway() },
            DeskSection("uni.programmes", "Programmes") { UniGrid() },
            DeskSection("uni.contacts", "Contacts") { ContactsBoard() },
        ]
        case .tutoring: [
            DeskSection("tutoring.donut", "This year", width: 284) { MoneyDonut() },
            DeskSection("tutoring.thisMonth", "This month so far", width: 168) { MoneyCard(kind: .month) },
            DeskSection("tutoring.owed", "Owed", width: 168) { MoneyCard(kind: .owed) },
            DeskSection("tutoring.hours", "Hours", width: 168) { MoneyCard(kind: .hours) },
            DeskSection("tutoring.waiting", "Waiting for payment", width: 394) { WaitingPayments() },
            DeskSection("tutoring.monthEnd", "Month end", width: 394) { MonthEnd() },
            DeskSection("tutoring.month", "This month") { TutoringMonthList() },
            DeskSection("tutoring.payments", "Payments") { PaymentsTable() },
            DeskSection("tutoring.week", "This week's lessons", slot: .rail) { WeekLessons() },
        ]
        case .history: [
            DeskSection("history.thisYear", "This year", width: 197) { HistoryStat(kind: .thisYear) },
            DeskSection("history.lastYear", "Last year", width: 197) { HistoryStat(kind: .lastYear) },
            DeskSection("history.allTime", "All time", width: 197) { HistoryStat(kind: .allTime) },
            DeskSection("history.best", "Best month", width: 197) { HistoryStat(kind: .best) },
            DeskSection("history.months", "Monthly earnings") { EarningsBars() },
            DeskSection("history.years", "By year", width: 394) { YearTotals() },
            DeskSection("history.students", "By student", width: 394) { StudentTotals() },
        ]
        case .finance: [
            DeskSection("finance.balance", "Balance", width: 197) { FinanceStat(kind: .balance) },
            DeskSection("finance.spent", "Spent this month", width: 197) { FinanceStat(kind: .spent) },
            DeskSection("finance.received", "Received this month", width: 197) { FinanceStat(kind: .received) },
            DeskSection("finance.usual", "Usual month", width: 197) { FinanceStat(kind: .usual) },
            DeskSection("finance.categories", "By category") { CategoryCard() },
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
            DeskSection("health.sessions", "Sessions", width: 197) { HealthStat(kind: .sessions) },
            DeskSection("health.time", "Time", width: 197) { HealthStat(kind: .time) },
            DeskSection("health.distance", "Distance", width: 197) { HealthStat(kind: .distance) },
            DeskSection("health.streak", "Streak", width: 197) { StreakGrid() },
            DeskSection("health.weeks", "12-week bars", width: 394) { WeekBarsCard() },
            DeskSection("health.activities", "Activities", width: 394) { ActivityList() },
        ]
        case .system: [
            DeskSection("system.latest", "Latest run", width: 500) { LatestRunCard() },
            DeskSection("system.models", "Models", width: 288) { ModelsCard() },
            DeskSection("system.strip", "14-day strip") { RunStrip() },
            DeskSection("system.history", "Run history") { RunHistory() },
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

    /// The tab's sections for one slot, in the saved order, without the hidden ones.
    @MainActor static func arranged(_ tab: Tab, _ slot: DeskSection.Slot, prefs: TabPrefs?) -> [DeskSection] {
        ordered(tab, prefs: prefs).filter { $0.slot == slot && prefs?.hidden.contains($0.id) != true }
    }

    /// All of the tab's sections in the saved order; sections added since the order was saved go last.
    @MainActor static func ordered(_ tab: Tab, prefs: TabPrefs?) -> [DeskSection] {
        let all = sections(for: tab)
        guard let order = prefs?.order, !order.isEmpty else { return all }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return all.enumerated().sorted { a, b in
            (rank[a.element.id] ?? order.count + a.offset) < (rank[b.element.id] ?? order.count + b.offset)
        }.map(\.element)
    }

    /// Packs sections into rows: a section starts a new row when it no longer fits.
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
    let spacing: CGFloat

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
        let rowHeights = heights(total, subviews: subviews)
        return CGSize(width: total, height: rowHeights.reduce(0, +) + spacing * CGFloat(max(0, rowHeights.count - 1)))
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
            y += height + spacing
        }
    }
}

/// The main column's sections, flowed into rows.
struct SectionFlow: View {
    @Environment(\.theme) private var t
    let sections: [DeskSection]

    var body: some View {
        let rowOf = Dictionary(uniqueKeysWithValues: TabLayout.rows(sections.map(\.width)).enumerated()
            .flatMap { row, members in members.map { ($0, row) } })
        SectionRows(widths: sections.map(\.width), spacing: t.sp16) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                // One view per section, whatever it draws. Sections enter row by row, as the design lays them out.
                ZStack(alignment: .topLeading) { section.view }.entrance((rowOf[index] ?? 0) + 1)
            }
        }
    }
}
