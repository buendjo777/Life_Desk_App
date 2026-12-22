import Foundation

/// What the gauge shows. Each tab gives one reading and the same gauge shows them all.
/// The rule never changes: the needle is today, what is lit is done. Compare the two.
struct GaugeReading: Equatable {
    enum Tone { case bright, dim, faint, free, now, alert }

    /// What the middle of the gauge says.
    struct Face: Equatable {
        let value: [Figure.Part]
        let title: String
        var note: String?
    }

    /// A part of the band. The middle of the gauge tells about it while the pointer is on it, or on its row in a list.
    struct Arc: Equatable, Identifiable {
        let id: String
        let start: Double
        let end: Double
        var tone = Tone.bright
        let face: Face
        /// What a click opens.
        var opens: DeskItem?
    }

    struct Tick: Equatable {
        let at: Double
        var long = false
        var text: String?
    }

    /// The tab. The scale crossfades when it changes, while the needle swings on.
    let id: String
    let face: Face
    var arcs: [Arc] = []
    /// 0…1 along the scale; `nil` hides it.
    var needle: Double?
    var ticks: [Tick] = []
    /// The rim: pieces of work, lit when done.
    var steps: Derived.Progress?
    /// The usual amount, or last year's: a notch across the band.
    var mark: Double?
    /// From here on the scale is in the red.
    var red: Double?
    /// In the opening at the foot: the time or the date, and a line under it.
    var clock: String?
    var foot: String?

    /// The arc at a place on the scale. A thin one can be caught from just beside it; of two, the nearer one answers.
    func arc(at place: Double, reach: Double = 0.012) -> Arc? {
        arcs.filter { $0.start - reach <= place && place <= $0.end + reach }
            .min { abs(($0.start + $0.end) / 2 - place) < abs(($1.start + $1.end) / 2 - place) }
    }

    /// Ticks at even distances, with a word on some of the long ones.
    static func even(_ count: Int, longEvery: Int, text: (Int) -> String? = { _ in nil }) -> [Tick] {
        guard count > 0 else { return [] }
        return (0...count).map { index in
            let long = index % longEvery == 0
            return Tick(at: Double(index) / Double(count), long: long, text: long ? text(index) : nil)
        }
    }

    /// Round steps along a scale that ends at `full`, with the number at every fifth.
    static func round(to full: Double) -> [Tick] {
        guard full > 0, full.isFinite else { return [] }
        let power: Double = pow(10, log10(full / 5).rounded(.down))
        let rounds: [Double] = [1, 2, 5]
        let step: Double = (rounds.first { $0 * power * 5 >= full } ?? 10) * power / 5
        return (0...Int(full / step)).map { (index: Int) -> Tick in
            let amount = Double(index) * step, long = index % 5 == 0
            return Tick(at: amount / full, long: long, text: long ? Parse.number(amount) : nil)
        }
    }
}

extension Derived {
    /// `nil` when the tab has nothing to measure: no data yet, or the Portfolio page.
    func reading(for tab: Tab, day: Date? = nil) -> GaugeReading? {
        switch tab {
        case .today: dayReading(day ?? today)
        case .studying: studyReading
        case .projects: seasonReading(tab, steps: Self.progress(projects(.active).flatMap(\.items)), word: "steps done", empty: "No dates ahead")
        case .internships: seasonReading(tab, empty: "No open deadlines")
        case .uni: seasonReading(tab, steps: Progress(done: uniCards.filter(\.isSubmitted).count, total: uniCards.count), word: "submitted", empty: "No deadlines ahead")
        case .tutoring: hoursReading
        case .history: yearReading
        case .finance: spendingReading
        case .health: weekReading
        case .system: runsReading
        case .portfolio: nil
        }
    }

    // MARK: Today: the hours

    private func dayReading(_ day: Date) -> GaugeReading {
        let isToday = cal.isSameDay(day, today)
        let timed = events(on: day).filter { !$0.allDay }
        let busy = stripBlocks(on: day).compactMap { block -> GaugeReading.Arc? in
            guard let event = timed.first(where: { $0.id == block.id }) else { return nil }
            return .init(id: event.id, start: block.start, end: block.end,
                         tone: !isToday || event.start > now ? .bright : event.end > now ? .now : .dim,
                         face: .init(value: Self.clockParts(until: event.end, from: event.start), title: displayTitle(event), note: timeRange(event.start, event.end)))
        }
        let place = Self.stripFraction(cal.hours(now))
        let face: GaugeReading.Face
        if !isToday {
            face = .init(value: [.init(text: String(timed.count))], title: timed.count == 1 ? "event" : "events", note: cal.format(day, "EEEE d MMMM"))
        } else if let current = timed.first(where: { $0.start <= now && now < $0.end }) {
            face = .init(value: Self.clockParts(until: current.end, from: now), title: "left of \(displayTitle(current))", note: "until \(cal.time(current.end))")
        } else if let next = timed.first(where: { $0.start > now }) {
            face = .init(value: Self.clockParts(until: next.start, from: now), title: "until \(displayTitle(next))", note: "at \(cal.time(next.start))")
        } else {
            face = .init(value: [.init(text: cal.time(now))], title: timed.isEmpty ? "Nothing in the calendar" : "Nothing else today")
        }
        let work = dayWork
        return GaugeReading(
            id: Tab.today.id, face: face, arcs: Self.free(around: busy, from: isToday ? place : 0) + busy, needle: isToday ? place : nil,
            ticks: GaugeReading.even(Int(Self.stripEnd - Self.stripStart) * 4, longEvery: 4) { quarter in
                let hour = Int(Self.stripStart) + quarter / 4
                return Self.stripTicks.contains(hour) ? String(hour) : nil
            },
            steps: isToday && work.total > 0 ? work : nil, clock: isToday ? cal.time(now) : nil, foot: isToday ? dayWorkText : nil)
    }

    /// The stretches with nothing in them, half an hour at least: unlit, but the pointer finds them.
    static func free(around busy: [GaugeReading.Arc], from: Double) -> [GaugeReading.Arc] {
        let span = stripEnd - stripStart
        func clock(_ place: Double) -> String {
            let minutes = Int(((stripStart + place * span) * 60).rounded())
            return String(format: "%02d:%02d", minutes / 60, minutes % 60)
        }
        var free: [GaugeReading.Arc] = [], cursor = from
        for (start, end) in busy.map({ ($0.start, $0.end) }).sorted(by: { $0.0 < $1.0 }) + [(1, 1)] {
            let minutes = Int(((start - cursor) * span * 60).rounded())
            if minutes >= 30 {
                free.append(.init(id: "free.\(free.count)", start: cursor, end: start, tone: .free,
                                  face: .init(value: parts(minutes: minutes), title: "free", note: "\(clock(cursor)) to \(clock(start))")))
            }
            cursor = max(cursor, end)
        }
        return free
    }

    /// "1 h 48" or "35 min": whole minutes, rounded up, so it never says 0 before the time comes.
    static func clockParts(until end: Date, from start: Date) -> [Figure.Part] {
        parts(minutes: max(0, Int((end.timeIntervalSince(start) / 60).rounded(.up))))
    }

    private static func parts(minutes: Int) -> [Figure.Part] {
        if minutes < 60 { return [.init(text: String(minutes)), .init(text: "min", unit: true)] }
        if minutes % 60 == 0 { return [.init(text: String(minutes / 60)), .init(text: "h", unit: true)] }
        return [.init(text: String(minutes / 60)), .init(text: "h", unit: true), .init(text: String(format: "%02d", minutes % 60))]
    }

    private static func parts(days: Int) -> [Figure.Part] {
        [.init(text: String(days)), .init(text: days == 1 ? "day" : "days", unit: true)]
    }

    // MARK: Studying: the work against the time

    private var studyReading: GaugeReading? {
        guard let days = examDaysLeft, !examDone, study != nil else { return nil }
        let done = studyProgress
        // Time runs from the plan's first day to the exam.
        let gone = planChart.map { Double($0.done.count - 1) / Double($0.days) }
        let arc = GaugeReading.Arc(id: "study.done", start: 0, end: done.fraction,
                                   face: .init(value: [.init(text: String(Int((done.fraction * 100).rounded()))), .init(text: "%", unit: true)],
                                               title: "of the work done", note: "\(done.done) of \(done.total)"))
        return GaugeReading(
            id: Tab.studying.id, face: .init(value: Self.parts(days: max(days, 0)), title: "to the exam", note: "\(done.percent) of the work done"),
            arcs: done.fraction > 0 ? [arc] : [], needle: gone, ticks: GaugeReading.even(40, longEvery: 10) { String($0 * 5 / 2) },
            clock: examDate.map { cal.weekdayDay($0) }, foot: gone.map { "\(Int(($0 * 100).rounded()))% of the time gone" })
    }

    // MARK: Projects, internships, university: the months ahead

    /// A date on the season's scale and in the list beside it.
    struct SeasonDate: Identifiable, Equatable {
        let id: String
        let title: String
        let detail: String?
        let date: Date
        var done = false
        let opens: DeskItem
    }

    /// Everything with a date from today on, nearest first. Empty on the tabs without a season.
    func seasonDates(_ tab: Tab) -> [SeasonDate] {
        let all: [SeasonDate] = switch tab {
        case .projects: ProjectStatus.allCases.flatMap(projects).compactMap { project in
            project.nextDate.map { .init(id: project.path, title: project.title, detail: cal.weekdayDay($0), date: $0, opens: .project(project.path)) }
        }
        case .internships: applyNow.filter { $0.status == .open && !lapsed($0) }.compactMap { target in
            target.deadline.map { .init(id: target.id, title: target.company, detail: cal.weekdayDay(closing($0)), date: closing($0), opens: .target(target.id)) }
        }
        case .uni: uniCards.compactMap { card in
            card.deadline.map { .init(id: card.id, title: card.school, detail: cal.weekdayDay($0), date: $0, done: card.isSubmitted, opens: .uni(card.id)) }
        }
        default: []
        }
        return all.filter { cal.days(from: today, to: $0.date) >= 0 }.sorted { ($0.date, $0.title) < ($1.date, $1.title) }
    }

    /// From the first of this month to the end of the last date's month: three months at least, eight at most.
    private func seasonReading(_ tab: Tab, steps: Progress? = nil, word: String = "", empty: String) -> GaugeReading {
        let dates = seasonDates(tab)
        let first = cal.monthStart(now)
        let last = (3...8).map { cal.add(months: $0, to: first) }.first { end in dates.last.map { $0.date < end } ?? true } ?? cal.add(months: 8, to: first)
        let span = Double(max(1, cal.days(from: first, to: last)))
        func place(_ date: Date) -> Double { min(1, max(0, Double(cal.days(from: first, to: date)) / span)) }
        let arcs = dates.filter { $0.date < last }.map { item in
            let days = cal.days(from: today, to: item.date)
            return GaugeReading.Arc(id: item.id, start: max(0, place(item.date) - 0.006), end: min(1, place(item.date) + 0.006), tone: item.done ? .dim : .bright,
                                    face: .init(value: Self.parts(days: days), title: "to \(item.title)", note: item.done ? "Submitted" : cal.weekdayDay(item.date)), opens: item.opens)
        }
        let months = (0..<8).map { cal.add(months: $0, to: first) }.filter { $0 < last }
        let weeks = stride(from: 7.0, to: span, by: 7).map { GaugeReading.Tick(at: $0 / span) }
        let next = dates.first { !$0.done }
        let work = steps.flatMap { $0.total > 0 ? $0 : nil }
        return GaugeReading(
            id: tab.id,
            face: next.map { .init(value: Self.parts(days: cal.days(from: today, to: $0.date)), title: "to \($0.title)", note: cal.weekdayDay($0.date)) }
                ?? .init(value: [.init(text: "—")], title: empty),
            arcs: arcs, needle: place(today),
            ticks: weeks + months.map { .init(at: place($0), long: true, text: cal.format($0, "MMM")) },
            steps: work, clock: cal.shortDay(now), foot: work.map { "\($0.done) of \($0.total) \(word)" })
    }

    // MARK: Tutoring, History, Finance, Health: so far against usual

    private struct Part {
        let id: String
        let amount: Double
        let face: GaugeReading.Face
    }

    /// Amounts laid end to end. The needle is where the usual amount would stand today; the scale runs a little past it,
    /// in the red where more is worse.
    private func paced(_ tab: Tab, _ face: GaugeReading.Face, parts: [Part], usual: Double, pace: Double, clock: String?, foot: String?, warns: Bool = false) -> GaugeReading {
        let total = parts.map(\.amount).reduce(0, +)
        let full = max(usual * 1.2, total * 1.04, 0.001)
        var arcs: [GaugeReading.Arc] = [], from = 0.0
        for part in parts where part.amount > 0 {
            arcs.append(.init(id: part.id, start: from / full, end: (from + part.amount) / full, face: part.face))
            from += part.amount
        }
        return GaugeReading(id: tab.id, face: face, arcs: arcs, needle: usual > 0 ? min(1, pace * usual / full) : nil, ticks: GaugeReading.round(to: full),
                            mark: usual > 0 ? usual / full : nil, red: warns && usual > 0 ? usual / full : nil, clock: clock, foot: foot)
    }

    /// How far into the month today is.
    private var monthGone: (day: Int, days: Int, share: Double) {
        let first = cal.monthStart(now)
        let days = cal.days(from: first, to: cal.add(months: 1, to: first)), day = cal.days(from: first, to: today) + 1
        return (day, days, Double(day) / Double(days))
    }

    private var hoursReading: GaugeReading? {
        let month = thisMonth
        let taught = month.map(\.hours).reduce(0, +), planned = max(taught, month.map(\.plannedHours).reduce(0, +))
        guard planned > 0 else { return nil }
        let gone = monthGone
        return paced(.tutoring, .init(value: [.init(text: Parse.number(taught)), .init(text: "h", unit: true)],
                                      title: "taught in \(monthName(currentMonth, pattern: "LLLL"))", note: "of \(Parse.number(planned)) planned"),
                     parts: month.map { .init(id: "student.\($0.id)", amount: $0.hours, face: .init(value: [.init(text: Parse.number($0.hours)), .init(text: "h", unit: true)],
                                                                                              title: studentName($0.student.initials), note: money($0.amount))) },
                     usual: planned, pace: gone.share, clock: cal.shortDay(now), foot: "day \(gone.day) of \(gone.days)")
    }

    private var yearReading: GaugeReading? {
        let before = earnings(inYear: previousYear).amount, total = earnings(inYear: currentYear).amount
        guard total > 0 || before > 0 else { return nil }
        let start = cal.date(year: Int(currentYear) ?? 0, month: 1, day: 1) ?? now
        let gone = Double(cal.days(from: start, to: today) + 1) / Double(max(1, cal.days(from: start, to: cal.add(months: 12, to: start))))
        let months = earningsByMonth.filter { $0.key.hasPrefix(currentYear) }.sorted { $0.key < $1.key }
        return paced(.history, .init(value: Self.moneyParts(money(total)), title: "earned in \(currentYear)", note: before > 0 ? "of \(money(before)) in \(previousYear)" : nil),
                     parts: months.map { .init(id: "month.\($0.key)", amount: $0.amount, face: .init(value: Self.moneyParts(money($0.amount)), title: monthName($0.key), note: Self.plural($0.lessons, "lesson"))) },
                     usual: before, pace: gone, clock: cal.shortDay(now), foot: "\(Int((gone * 100).rounded()))% of the year gone")
    }

    private var spendingReading: GaugeReading? {
        guard hasFinanceData else { return nil }
        let gone = monthGone, usual = usualSpending ?? 0
        let rows = categorySpend(.thisMonth), total = max(rows.map(\.spent).reduce(0, +), 1)
        return paced(.finance, .init(value: Self.moneyParts(money(moneyThisMonth.spent.rounded())), title: "spent in \(monthName(currentMonth, pattern: "LLLL"))",
                                     note: usual > 0 ? "of a usual \(money(usual.rounded()))" : "no usual month yet"),
                     parts: rows.map { .init(id: Self.pointID($0.category), amount: $0.spent, face: .init(value: Self.moneyParts(money($0.spent.rounded())), title: $0.category.title,
                                                                                                        note: "\(Int(($0.spent / total * 100).rounded()))% of this month")) },
                     usual: usual, pace: monthPace, clock: cal.shortDay(now), foot: "day \(gone.day) of \(gone.days)", warns: true)
    }

    /// A category's arc on the gauge and its row beside it.
    static func pointID(_ category: SpendCategory) -> String { "category.\(category.rawValue)" }

    private var weekReading: GaugeReading? {
        guard hasHealthData else { return nil }
        let past = weekBars.filter { !$0.isCurrent }.map(\.seconds)
        let usual = past.isEmpty ? 0 : Double(past.reduce(0, +)) / Double(past.count)
        let day = (streak.firstIndex(where: \.isToday) ?? 0) + 1
        return paced(.health, .init(value: Self.parts(minutes: Int((Double(weekSeconds) / 60).rounded())), title: "trained this week", note: usual > 0 ? "of a usual \(Self.durationText(Int(usual)))" : nil),
                     parts: weekActivities.sorted { $0.date.date < $1.date.date }.map { .init(id: $0.id, amount: Double($0.durationS) / 3600, face: .init(value: Self.parts(minutes: Int((Double($0.durationS) / 60).rounded())),
                                                                                                                                                title: $0.name, note: cal.weekdayDay($0.date.date))) },
                     usual: usual / 3600, pace: Double(day) / 7, clock: cal.weekdayDay(now), foot: "day \(day) of 7")
    }

    /// "994 €" as a figure and its unit.
    static func moneyParts(_ text: String) -> [Figure.Part] {
        guard let space = text.lastIndex(where: \.isWhitespace) else { return [.init(text: text)] }
        return [.init(text: String(text[..<space])), .init(text: String(text[text.index(after: space)...]), unit: true)]
    }

    // MARK: System: fourteen nights

    private var runsReading: GaugeReading? {
        let nights = runStrip
        guard !data.runs.isEmpty, !nights.isEmpty else { return nil }
        let ok = nights.filter { $0.state == .ok }.count, failed = nights.filter { $0.state == .failed }.count
        let step = 1 / Double(nights.count)
        let arcs = nights.enumerated().map { index, night in
            GaugeReading.Arc(id: "night.\(cal.isoDay(night.date))", start: Double(index) * step, end: Double(index + 1) * step,
                             tone: night.state == .ok ? .bright : night.state == .failed ? .alert : .faint,
                             face: .init(value: [.init(text: night.state == .none ? "—" : night.state.rawValue)], title: cal.weekdayDay(night.date),
                                         note: night.runs == 0 ? "No run" : Self.plural(night.runs, "run")))
        }
        return GaugeReading(id: Tab.system.id, face: .init(value: [.init(text: String(ok))], title: "of \(nights.count) nights ran", note: failed == 0 ? "none failed" : "\(failed) failed"),
                            arcs: arcs, needle: 1 - step / 2,
                            ticks: nights.enumerated().map { .init(at: (Double($0) + 0.5) * step, long: $0 % 3 == 0, text: $0 % 3 == 0 ? cal.format($1.date, "d") : nil) },
                            clock: runStatus.lastRunText, foot: runStatus.lastRunText == nil ? "no run yet" : "last run")
    }
}
