import Foundation

/// Values behind the Studying tab: countdown, progress, the paper plan and today's target.
extension Derived {
    var study: StudyFile? { data.study }

    var examDate: Date? { study?.date ?? deadlines.first(where: \.isExam)?.date }
    var examDaysLeft: Int? { examDate.map { cal.days(from: today, to: $0) } }
    /// The exam has started or passed: Studying folds it into one card, "Expecting results", until a new exam is set.
    /// A date without a time is over at the end of that day, not at its first minute.
    var examDone: Bool { examDate.map { (hasHour($0) ? $0 : cal.add(days: 1, to: $0)) <= now } ?? false }
    private func hasHour(_ date: Date) -> Bool { cal.startOfDay(date) != date }

    /// "Fri 27 Nov, 11:00", or the day alone when the study file gives no hour.
    func examText(_ date: Date, day: String = "EEEE d MMMM", separator: String = ", ") -> String {
        cal.format(date, day) + (hasHour(date) ? separator + cal.time(date) : "")
    }

    struct Progress: Hashable {
        let done: Int
        let total: Int
        var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
        var text: String { "\(done)/\(total)" }
        var percent: String { "\(Int((fraction * 100).rounded()))%" }
    }

    static func progress(_ checks: [Check]) -> Progress {
        Progress(done: checks.filter(\.done).count, total: checks.count)
    }

    var theoryProgress: Progress { Self.progress(study?.theory ?? []) }
    var problemsProgress: Progress { Self.progress(study?.problems ?? []) }
    var papersProgress: Progress {
        Progress(done: study?.papers.filter(\.done).count ?? 0, total: study?.papers.count ?? 0)
    }

    /// Every checkbox in Jose's own lists (overdue work, videos, exercise sheets), done or not.
    var listsProgress: Progress { Self.progress(listItems) }

    /// List items other than papers kept in a list, which count as papers.
    private var listItems: [Check] {
        let paperLines = Set((study?.papers ?? []).map(\.line))
        return (study?.lists ?? []).flatMap(\.items).filter { !paperLines.contains($0.line) }
    }

    /// The papers sit in a list (`### Past papers`), so that list's order is the plan.
    var papersInList: Bool {
        let paperLines = Set((study?.papers ?? []).map(\.line))
        return (study?.lists ?? []).flatMap(\.items).contains { paperLines.contains($0.line) }
    }

    /// Review concepts ticked as solid. Kept out of `studyProgress` on purpose.
    var reviewProgress: Progress { Self.progress((study?.review ?? []).map(\.check)) }

    /// The extra figures from `counts:`, each over every list item whose title starts with its prefix.
    var extraCounts: [(caption: String, progress: Progress)] {
        let items = listItems
        return (study?.counts ?? []).map { count in
            (count.caption, Self.progress(items.filter { $0.title.hasPrefix(count.prefix) }))
        }
    }

    /// Everything in the study file together: theory, problems, past papers and his own lists.
    var studyProgress: Progress {
        let parts = [theoryProgress, problemsProgress, papersProgress, listsProgress]
        return Progress(done: parts.map(\.done).reduce(0, +), total: parts.map(\.total).reduce(0, +))
    }

    /// Papers the plan expects done by the end of `day`: `plan_per_day` from `plan_start`, capped at the total.
    func plannedPapers(by day: Date) -> Int {
        guard let study, let start = study.planStart, study.planPerDay > 0 else { return 0 }
        let days = min(Self.maxChartDays, max(0, cal.days(from: start, to: day) + 1))
        return min(study.papers.count, days * study.planPerDay)
    }

    /// The day the plan gives a paper: `plan_per_day` papers a day from `plan_start`, in file order.
    func plannedDay(_ paper: StudyFile.Paper) -> Date? {
        guard let study, let start = study.planStart, study.planPerDay > 0,
              let index = study.papers.firstIndex(where: { $0.line == paper.line }) else { return nil }
        return cal.startOfDay(cal.add(days: index / study.planPerDay, to: start))
    }

    /// Open papers whose planned day has passed.
    var latePapers: [StudyFile.Paper] {
        (study?.papers ?? []).filter { paper in !paper.done && plannedDay(paper).map { $0 < today } == true }
    }

    /// Open papers planned for today.
    var todaysPapers: [StudyFile.Paper] {
        (study?.papers ?? []).filter { paper in !paper.done && plannedDay(paper).map { cal.startOfDay($0) == today } == true }
    }

    /// Papers done by the end of `day`. A ticked paper with no date counts from today.
    func donePapers(by day: Date) -> Int {
        (study?.papers ?? []).filter { $0.done && cal.startOfDay($0.date ?? today) <= cal.startOfDay(day) }.count
    }

    struct PlanChart {
        let start: Date
        let end: Date
        /// One value per day from `start` to `end`.
        let plan: [Int]
        /// One value per day from `start` to today.
        let done: [Int]
        let total: Int
        var days: Int { max(1, plan.count - 1) }
    }

    /// The plan chart never spans more than a year.
    static let maxChartDays = 366

    /// Done against plan, from the first paper (or the plan start) to the exam.
    var planChart: PlanChart? {
        guard let study, !study.papers.isEmpty, let end = examDate.map(cal.startOfDay) else { return nil }
        let firsts = [study.planStart, study.papers.compactMap(\.date).min(), today].compactMap { $0 }
        guard let first = firsts.min().map(cal.startOfDay), first < end else { return nil }
        // A typo in a date must not ask for a chart thousands of days wide.
        let start = max(first, cal.add(days: -Self.maxChartDays, to: end))
        let span = cal.days(from: start, to: end)
        let upToToday = min(span, max(0, cal.days(from: start, to: today)))
        return PlanChart(
            start: start, end: end,
            plan: (0...span).map { plannedPapers(by: cal.add(days: $0, to: start)) },
            done: (0...upToToday).map { donePapers(by: cal.add(days: $0, to: start)) },
            total: study.papers.count
        )
    }

    // MARK: Lists ("This weekend — due 2026-11-15")

    /// Minutes written in an item's title: "Lecture 6 · Beam deflection · 110 min" → 110.
    static func minutes(_ check: Check) -> Int? {
        check.title.firstMatch(of: /(\d+)\s*min\b/).flatMap { Int($0.1) }
    }

    /// Minutes left in a group's open items; `nil` when none says how long it takes.
    static func minutesLeft(_ group: StudyList.Group) -> Int? {
        let minutes = group.items.filter { !$0.done }.compactMap(minutes)
        return minutes.isEmpty ? nil : minutes.reduce(0, +)
    }

    /// Lists with something left to do, the soonest due first.
    var openLists: [StudyList] {
        (study?.lists ?? []).filter { !$0.open.isEmpty }
            .sorted { ($0.due ?? .distantFuture, $0.line) < ($1.due ?? .distantFuture, $1.line) }
    }

    /// Days to the due day, today and that day both counted: 1 on the day itself, 0 or less once it has passed.
    func daysLeft(_ list: StudyList) -> Int? {
        list.due.map { cal.days(from: today, to: $0) + 1 }
    }

    /// Today's share: in each group, its open items ÷ the days left, rounded up, so every group ends on time.
    /// Ticks made today count against their own group's share: tick one and it shrinks by one,
    /// down to "done for today".
    func todaysShare(_ list: StudyList) -> [Check] {
        zip(list.groups, groupPace(list)).flatMap { group, pace in
            group.items.filter { !$0.done }.prefix(max(0, pace.quota - pace.done))
        }
    }

    /// Group by group: the items today asks for, from what was open this morning, and how many went since.
    private func groupPace(_ list: StudyList) -> [(quota: Int, done: Int)] {
        let days = max(1, daysLeft(list) ?? 1)
        let open = Self.openPerGroup(list)
        let start = dayStart.flatMap { $0.key == Self.paceKey(list) && $0.groups.count == open.count ? $0.groups : nil } ?? open
        return zip(start, open).map { (Self.quota($0, days: days), max(0, $0 - $1)) }
    }

    static func openPerGroup(_ list: StudyList) -> [Int] { list.groups.map { $0.items.filter { !$0.done }.count } }

    /// `open` items spread over `days`, rounded up.
    static func quota(_ open: Int, days: Int) -> Int {
        Int((Double(open) / Double(max(1, days))).rounded(.up))
    }

    // MARK: The day's tide (the glow in the backdrop)

    static let papersPace = "papers"
    static func paceKey(_ list: StudyList) -> String { "list:\(list.title)" }

    /// The list in play: open, and not past its due day.
    var activeList: StudyList? { openLists.first { (daysLeft($0) ?? 0) >= 1 } }

    /// What sets today's pace right now: the list in play, else the past papers.
    var paceNow: Pace {
        activeList.map { Pace(key: Self.paceKey($0), groups: Self.openPerGroup($0)) }
            ?? Pace(key: Self.papersPace, groups: open(forPace: Self.papersPace))
    }

    /// What is open now for a pace, group by group; empty when its list is gone.
    func open(forPace key: String) -> [Int] {
        if key == Self.papersPace { return [study?.papers.filter { !$0.done }.count ?? 0] }
        return study?.lists.first { Self.paceKey($0) == key }.map(Self.openPerGroup) ?? []
    }

    private var paceStart: Pace { dayStart ?? paceNow }
    private var paceList: StudyList? { study?.lists.first { Self.paceKey($0) == paceStart.key } }

    /// Study items today asks for: a list's share, or the papers the plan was short of this morning.
    var studyQuota: Int {
        let start = paceStart
        if start.key == Self.papersPace {
            let doneAtStart = (study?.papers.count ?? 0) - start.open
            return max(0, plannedPapers(by: today) - doneAtStart)
        }
        return paceList.map { groupPace($0).map(\.quota).reduce(0, +) } ?? 0
    }

    /// Of those, the ones done. Extra items in one group do not stand in for another group's share.
    var studyDoneToday: Int {
        if let list = paceList { return groupPace(list).map { min($0.quota, $0.done) }.reduce(0, +) }
        return max(0, paceStart.open - open(forPace: paceStart.key).reduce(0, +))
    }

    private var tasksDueToday: [TaskItem] { data.tasks.filter { $0.due.map { cal.isSameDay($0, today) } == true } }

    /// Today's work done, 0…1: study items against today's quota, plus the tasks due today.
    var dayTide: Double {
        let total = studyQuota + tasksDueToday.count
        guard total > 0 else { return 0 }
        return min(1, Double(min(studyDoneToday, studyQuota) + tasksDueToday.filter(\.done).count) / Double(total))
    }

    /// "3 of 9 done today", or `nil` when today asks for nothing.
    var dayTideText: String? {
        let total = studyQuota + tasksDueToday.count
        guard total > 0 else { return nil }
        let done = min(studyDoneToday, studyQuota) + tasksDueToday.filter(\.done).count
        return done >= total ? "Today's work is done." : "\(done) of \(total) done today"
    }

    /// A deadline within two days: the backdrop drifts faster.
    var deadlineIsClose: Bool { (distinctDeadlines.first?.daysLeft ?? .max) <= 2 }

    /// "Due Sun 15 Nov · 4 days left · 20 to go".
    func listSubtitle(_ list: StudyList) -> String {
        let left = list.open.count
        guard let due = list.due, let days = daysLeft(list) else { return left == 0 ? "All done" : "\(left) to go" }
        if left == 0 { return "All done · due \(cal.weekdayDay(due))" }
        let when = days < 1 ? "\(Self.plural(1 - days, "day")) late" : days == 1 ? "due today" : "\(Self.plural(days, "day")) left"
        return "Due \(cal.weekdayDay(due)) · \(when) · \(left) to go"
    }

    struct StudyTarget {
        let headline: String
        let detail: String
        /// The next unticked papers or topics to do today.
        var items: [String] = []
        /// From a list: today's share, ticked straight from the card.
        var checks: [Check] = []
    }

    /// Today's target. Until a list's due day, its share for today; otherwise the paper plan, and before
    /// `plan_start` the next open topics.
    var studyTarget: StudyTarget? {
        guard let study, !examDone else { return nil }
        if let list = activeList, let due = list.due {
            let share = todaysShare(list)
            let video = share.compactMap(Self.minutes).reduce(0, +)
            if share.isEmpty {
                return StudyTarget(headline: "Done for today", detail: "\(list.open.count) left, due \(cal.format(due, "EEEE")). Ahead of the pace.",
                                   items: list.open.prefix(1).map { "Next: \($0.title)" })
            }
            return StudyTarget(
                headline: "\(Self.plural(share.count, "item")) today",
                detail: "\(list.open.count) left, due \(cal.format(due, "EEEE"))" + (video > 0 ? " · \(Self.durationText(video * 60)) of video today." : "."),
                checks: share
            )
        }
        // Papers kept in a list are worked through in that list's order, not a separate daily share.
        let papers = papersInList ? nil : paperTarget(study)
        // Past its due day, a list comes first, in file order; today's papers follow it.
        guard let late = overdueLists.first, let next = late.open.first else { return papers ?? listTarget(study) }
        let group = late.groups.first { $0.items.contains(next) }?.title ?? late.title
        let latePaperCount = papersInList ? 0 : latePapers.count
        let checks = papers?.checks ?? []
        let today = todaysPapers.isEmpty ? "" : " and today's \(todaysPapers.count)"
        let then = papersInList ? "" : latePaperCount > 0 ? " Then \(Self.plural(latePaperCount, "late paper"))\(today)."
            : checks.isEmpty ? " Then the past papers." : " Then \(Self.plural(checks.count, "paper")) today."
        return StudyTarget(
            headline: "\(overdueLists.map(\.open.count).reduce(0, +) + latePaperCount) overdue",
            detail: "Next: \(group)." + then,
            checks: Array(late.open.prefix(Self.overdueShown)) + checks.prefix(2)
        )
    }

    /// The papers sit in a list and no list is due: the next items of the first open list, or nothing left.
    private func listTarget(_ study: StudyFile) -> StudyTarget {
        guard let list = openLists.first else {
            return StudyTarget(headline: "All done", detail: "Every list is ticked. Review the weakest topics.",
                               items: Array(study.theory.filter { !$0.done }.prefix(3).map { "Theory · \($0.title)" }))
        }
        return StudyTarget(headline: "\(list.open.count) to go", detail: "\(list.title), with no due day.",
                           checks: Array(list.open.prefix(Self.overdueShown)))
    }

    /// How many overdue items the target card shows at once.
    static let overdueShown = 3

    /// Lists past their due day with something left, the oldest first.
    var overdueLists: [StudyList] { openLists.filter { (daysLeft($0) ?? 1) < 1 } }

    /// The paper plan's target; before `plan_start`, the next open topics.
    private func paperTarget(_ study: StudyFile) -> StudyTarget {
        let openPapers = study.papers.filter { !$0.done }
        let openTopics = (study.theory.filter { !$0.done }.map { "Theory · \($0.title)" })
        if let start = study.planStart, today < start {
            return StudyTarget(
                headline: "Plan starts \(cal.weekdayDay(start))",
                detail: "\(Self.plural(study.planPerDay, "paper")) a day from then. Until then: close the open theory.",
                items: Array(openTopics.prefix(3))
            )
        }
        let late = latePapers
        let due = late + todaysPapers
        if study.papers.isEmpty {
            return StudyTarget(headline: "No past papers listed", detail: "Add them under ## Past papers in the study file.",
                               items: Array(openTopics.prefix(3)))
        }
        if openPapers.isEmpty {
            return StudyTarget(headline: "All papers done", detail: "Review the weakest topics.", items: Array(openTopics.prefix(3)))
        }
        if study.planPerDay <= 0 || study.planStart == nil {
            return StudyTarget(headline: "\(Self.plural(openPapers.count, "paper")) to go",
                               detail: "The study file sets no papers a day (plan_start and plan_per_day).",
                               items: openPapers.prefix(1).map { "Next: \($0.title)" })
        }
        // Late papers first, then today's, ticked straight from the card (and from Today); on plan, the next one is a hint.
        if due.isEmpty {
            return StudyTarget(headline: "On plan", detail: "\(study.planPerDay) a day keeps the plan.",
                               items: openPapers.prefix(1).map { "Next: \($0.title)" })
        }
        return StudyTarget(
            headline: late.isEmpty ? "\(Self.plural(due.count, "paper")) today" : "\(Self.plural(late.count, "paper")) late",
            detail: late.isEmpty ? "\(study.planPerDay) a day keeps the plan."
                : todaysPapers.isEmpty ? "The plan has no papers for today." : "Then today's \(todaysPapers.count).",
            checks: due.prefix(Self.overdueShown).map { Check(title: $0.title, done: $0.done, line: $0.line) }
        )
    }

    var studyingSummary: [Phrase] {
        guard let study else { return [] }
        if examDone, let date = examDate {
            return [Phrase(text: "Exam done", strong: true), Phrase(text: " on \(cal.format(date, "EEEE d MMMM")). "),
                    Phrase(text: "Expecting results", strong: true),
                    Phrase(text: (study.expected.map { ", about \($0)." } ?? ".") + " Nothing else to study yet.")]
        }
        var phrases: [Phrase] = []
        if let days = examDaysLeft, let date = examDate {
            phrases += [Phrase(text: "\(Self.plural(days, "day")) to the exam", strong: true),
                        Phrase(text: " on \(examText(date)). ")]
        }
        if let list = openLists.first {
            phrases += [Phrase(text: "\(list.title): \(list.items.count - list.open.count) of \(list.items.count) done", strong: true),
                        Phrase(text: list.due.map { " (due \(cal.format($0, "EEEE d MMM"))). " } ?? ". ")]
        }
        phrases += [Phrase(text: "\(theoryProgress.done + problemsProgress.done) of \(theoryProgress.total + problemsProgress.total) topic ticks", strong: true),
                    Phrase(text: " and "),
                    Phrase(text: "\(papersProgress.done) of \(papersProgress.total) papers", strong: true), Phrase(text: " done. ")]
        if examMode {
            phrases.append(Phrase(text: "Exam mode is on."))
        } else if let start = Parse.day(data.settings.exam?.modeStarts, cal), start > now {
            phrases.append(Phrase(text: "Exam mode starts \(cal.weekdayDay(start))."))
        }
        return phrases
    }
}
