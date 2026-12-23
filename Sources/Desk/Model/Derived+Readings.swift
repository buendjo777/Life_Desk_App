import Foundation

/// What the gauge shows. Each tab gives one reading and the same gauge shows them all. The needle is always today.
/// On a scale of time, what is ahead is bright and what has passed is dim, as in the lists. On a scale of amounts the lit
/// band is what is done so far, and the needle stands where it usually is by now; the line at the foot says the difference.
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
    /// In the opening at the foot: the time or the date, and a line under it, in fewer words where the gauge is small.
    var clock: String?
    var foot: String?
    var footShort: String?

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
    /// `day`: the one chosen on Today. `week`: the one he turned to in the quant plan.
    func reading(for tab: Tab, day: Date? = nil, week: Int? = nil) -> GaugeReading? {
        switch tab {
        case .today: dayReading(day ?? today)
        case .studying: examLeads ? studyReading : quantReading(shown: week)
        case .projects: seasonReading(tab, work: Self.progress(projects(.active).flatMap(\.items)), word: "steps done", empty: "No dates ahead")
        case .internships: seasonReading(tab, empty: "No open deadlines")
        case .uni: seasonReading(tab, work: Progress(done: uniCards.filter(\.isSubmitted).count, total: uniCards.count), word: "submitted", empty: "No deadlines ahead")
        case .tutoring: hoursReading
        case .history: yearReading
        case .finance: spendingReading
        case .health: weekReading
        case .system: runsReading
        // The year has a dial of its own; an own tab shows the gauge of the tab picked for it.
        case .portfolio, .year, .own1, .own2, .own3: nil
        }
    }

    /// The cockpit until he picks his own dials: what comes next, the day, the money. One with nothing to show, such as an exam that is over, gives way.
    /// The quant plan runs for months, so it does not take the place by itself: he can pick it.
    var usualDials: [Tab] {
        func first(_ tabs: Tab...) -> Tab { tabs.first { ($0 == .studying ? studyReading : reading(for: $0)) != nil } ?? tabs[0] }
        return [first(.studying, .uni, .projects), .today, first(.finance, .tutoring, .history)]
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

    static func parts(minutes: Int) -> [Figure.Part] {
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
        let done = studyProgress, gone = studyTimeGone
        let arc = GaugeReading.Arc(id: "study.done", start: 0, end: done.fraction,
                                   face: .init(value: [.init(text: String(Int((done.fraction * 100).rounded()))), .init(text: "%", unit: true)],
                                               title: "of the work done", note: "\(done.done) of \(done.total)"))
        return GaugeReading(
            id: Tab.studying.id, face: .init(value: Self.parts(days: max(days, 0)), title: "to the exam", note: examDate.map { examText($0, day: "EEE d MMM") }),
            arcs: done.fraction > 0 ? [arc] : [], needle: gone, ticks: GaugeReading.even(40, longEvery: 10) { String($0 * 5 / 2) },
            clock: cal.shortDay(now), foot: "\(done.percent) done" + (gone.map { " in \(Int(($0 * 100).rounded()))% of the time" } ?? ""),
            footShort: "\(done.percent) done" + (gone.map { ", \(Int(($0 * 100).rounded()))% gone" } ?? ""))
    }

    /// How much of the time from the plan's first day to the exam has gone. The first day is the file's `plan_start` or its
    /// first dated paper; `nil` when neither is there.
    var studyTimeGone: Double? {
        let firsts = [study?.planStart, study?.papers.compactMap(\.date).min()].compactMap { $0 }
        guard let start = firsts.min().map(cal.startOfDay), let end = examDate.map(cal.startOfDay), start < end else { return nil }
        return min(1, max(0, Double(cal.days(from: start, to: today)) / Double(cal.days(from: start, to: end))))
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

    /// Everything with a date from today on, nearest first; a deadline leaves the moment it closes. Empty on the tabs without a season.
    /// Two programmes of one school that close the same day are one date.
    func seasonDates(_ tab: Tab) -> [SeasonDate] {
        let all: [SeasonDate] = switch tab {
        case .projects: ProjectStatus.allCases.flatMap(projects).compactMap { project in
            project.nextDate.map { .init(id: project.path, title: project.title, detail: cal.weekdayDay($0), date: $0, opens: .project(project.path)) }
        }
        case .internships: applyNow.filter { $0.status == .open && !lapsed($0) }.compactMap { target in
            target.deadline.map { .init(id: target.id, title: target.company, detail: cal.weekdayDay(closing($0)), date: closing($0), opens: .target(target.id)) }
        }
        case .uni: uniDates
        default: []
        }
        return all.filter { cal.days(from: today, to: $0.date) >= 0 }.sorted { ($0.date, $0.title) < ($1.date, $1.title) }
    }

    private var uniDates: [SeasonDate] {
        Dictionary(grouping: uniCards.filter { $0.deadline != nil && !$0.isClosed }) { "\($0.school) \(cal.isoDay($0.deadline ?? now))" }.values.compactMap { same in
            guard let first = same.first, let date = first.deadline else { return nil }
            let detail = same.count == 1 ? cal.weekdayDay(date) : "\(same.count) programmes, \(cal.weekdayDay(date))"
            return .init(id: first.id, title: first.school, detail: detail, date: date, done: same.allSatisfy(\.isSubmitted), opens: .uni(first.id))
        }
    }

    /// From the first of this month to the end of the last date's month: three months at least, eight at most.
    private func seasonReading(_ tab: Tab, work: Progress? = nil, word: String = "", empty: String) -> GaugeReading {
        let dates = seasonDates(tab)
        let first = cal.monthStart(now)
        let last = (3...8).map { cal.add(months: $0, to: first) }.first { end in dates.last.map { $0.date < end } ?? true } ?? cal.add(months: 8, to: first)
        let span = Double(max(1, cal.days(from: first, to: last)))
        func place(_ date: Date) -> Double { min(1, max(0, Double(cal.days(from: first, to: date)) / span)) }
        let arcs = dates.filter { $0.date < last }.map { item in
            let days = cal.days(from: today, to: item.date)
            return GaugeReading.Arc(id: item.id, start: max(0, place(item.date) - 0.006), end: min(1, place(item.date) + 0.006), tone: item.done ? .dim : .bright,
                                    face: .init(value: Self.parts(days: days), title: "to \(item.title)", note: item.done ? "Submitted" : item.detail), opens: item.opens)
        }
        let months = (0..<8).map { cal.add(months: $0, to: first) }.filter { $0 < last }
        let weeks = stride(from: 7.0, to: span, by: 7).map { GaugeReading.Tick(at: $0 / span) }
        let next = dates.first { !$0.done }
        return GaugeReading(
            id: tab.id,
            face: next.map { .init(value: Self.parts(days: cal.days(from: today, to: $0.date)), title: "to \($0.title)", note: $0.detail) }
                ?? .init(value: [.init(text: "—")], title: empty),
            arcs: arcs, needle: place(today),
            ticks: weeks + months.map { .init(at: place($0), long: true, text: cal.format($0, "MMM")) },
            clock: cal.shortDay(now), foot: work.flatMap { $0.total > 0 ? "\($0.done) of \($0.total) \(word)" : nil })
    }

    // MARK: Tutoring, History, Finance, Health: so far against usual

    private struct Part {
        let id: String
        let amount: Double
        let face: GaugeReading.Face
    }

    /// Amounts laid end to end. The needle is where the usual period stands by now; the scale runs a little past the whole of
    /// it, in the red where more is worse. With nothing on either side there is nothing to put on the scale.
    private func paced(_ tab: Tab, _ face: GaugeReading.Face, parts: [Part], usual: Double, byNow: Double, foot: (long: String, short: String)?, warns: Bool = false) -> GaugeReading {
        let total = parts.map(\.amount).reduce(0, +)
        let full = max(usual * 1.2, total * 1.04, 0.001)
        var arcs: [GaugeReading.Arc] = [], from = 0.0
        for part in parts where part.amount > 0 {
            arcs.append(.init(id: part.id, start: from / full, end: (from + part.amount) / full, face: part.face))
            from += part.amount
        }
        return GaugeReading(id: tab.id, face: face, arcs: arcs, needle: usual > 0 ? min(1, byNow / full) : nil, ticks: total > 0 || usual > 0 ? GaugeReading.round(to: full) : [],
                            mark: usual > 0 ? usual / full : nil, red: warns && usual > 0 ? usual / full : nil, clock: cal.shortDay(now), foot: foot?.long, footShort: foot?.short)
    }

    /// The difference to the usual amount by now, in words: "324 € over the usual by now". Within 2% of a whole period it is the usual.
    private func verdict(_ amount: Double, byNow: Double, usual: Double, _ text: (Double) -> String) -> (long: String, short: String)? {
        guard usual > 0 else { return nil }
        let off = amount - byNow, by = "\(text(abs(off))) \(off > 0 ? "over" : "under")"
        return abs(off) < usual * 0.02 ? ("as usual by now", "as usual by now") : ("\(by) the usual by now", "\(by) by now")
    }

    /// The lessons up to tonight: that is where the needle stands.
    private var hoursReading: GaugeReading? {
        let month = thisMonth
        let taught = month.map(\.hours).reduce(0, +), planned = max(taught, month.map(\.plannedHours).reduce(0, +))
        guard planned > 0 else { return nil }
        let known = Set(data.tutoring.students.map(\.initials))
        let tonight = tutoringEvents.filter { cal.isSameDay($0.start, now) && $0.end > now && known.contains($0.title.trimmingCharacters(in: .whitespaces)) }
            .map { $0.end.timeIntervalSince($0.start) / 3600 }.reduce(0, +)
        let left = tonight > 0 ? "\(Self.hoursText((tonight * 100).rounded() / 100)) more today" : "nothing more today"
        return paced(.tutoring, .init(value: [.init(text: Parse.number(taught)), .init(text: "h", unit: true)],
                                      title: "taught in \(monthName(currentMonth, pattern: "LLLL"))", note: "of \(Parse.number(planned)) planned"),
                     parts: month.map { .init(id: "student.\($0.id)", amount: $0.hours, face: .init(value: [.init(text: Parse.number($0.hours)), .init(text: "h", unit: true)],
                                                                                              title: studentName($0.student.initials), note: money($0.amount))) },
                     usual: planned, byNow: taught + tonight, foot: (left, left))
    }

    private var yearReading: GaugeReading? {
        let before = earnings(inYear: previousYear).amount, total = earnings(inYear: currentYear).amount
        guard total > 0 || before > 0 else { return nil }
        let months = earningsByMonth
        // Last year by this day: its months up to this one, and this month's by the share of it that has gone.
        let sameMonth = "\(previousYear)-\(currentMonth.suffix(2))"
        let byNow = months.filter { $0.key.hasPrefix(previousYear) && $0.key < sameMonth }.map(\.amount).reduce(0, +)
            + (months.first { $0.key == sameMonth }?.amount ?? 0) * monthPace
        let off = total - byNow, by = money(abs(off).rounded())
        return paced(.history, .init(value: Self.moneyParts(money(total)), title: "earned in \(currentYear)", note: before > 0 ? "of \(money(before)) in \(previousYear)" : nil),
                     parts: months.filter { $0.key.hasPrefix(currentYear) }.map {
                         .init(id: "month.\($0.key)", amount: $0.amount, face: .init(value: Self.moneyParts(money($0.amount)), title: monthName($0.key), note: Self.plural($0.lessons, "lesson")))
                     },
                     usual: before, byNow: byNow, foot: before > 0 ? ("\(by) \(off < 0 ? "behind" : "ahead of") \(previousYear) by now", "\(by) \(off < 0 ? "behind" : "ahead") by now") : nil)
    }

    private var spendingReading: GaugeReading? {
        guard hasFinanceData else { return nil }
        let usual = usualSpending ?? 0, spent = moneyThisMonth.spent
        // Fixed costs are due in full whatever the day; only the rest is spread over the month.
        let fixed = min(fixedTotal, usual), byNow = fixed + (usual - fixed) * monthPace
        let rows = categorySpend(.thisMonth), total = max(rows.map(\.spent).reduce(0, +), 1)
        return paced(.finance, .init(value: Self.moneyParts(money(spent.rounded())), title: "spent in \(monthName(currentMonth, pattern: "LLLL"))",
                                     note: usual > 0 ? "of a usual \(money(usual.rounded()))" : "no usual month yet"),
                     parts: rows.map { .init(id: Self.pointID($0.category), amount: $0.spent, face: .init(value: Self.moneyParts(money($0.spent.rounded())), title: $0.category.title,
                                                                                                        note: "\(Int(($0.spent / total * 100).rounded()))% of this month")) },
                     usual: usual, byNow: byNow, foot: verdict(spent, byNow: byNow, usual: usual) { money($0.rounded()) }, warns: true)
    }

    /// A category's arc on the gauge and its row beside it.
    static func pointID(_ category: SpendCategory) -> String { "category.\(category.rawValue)" }

    private var weekReading: GaugeReading? {
        guard hasHealthData else { return nil }
        let past = weekBars.filter { !$0.isCurrent }.map(\.seconds)
        let usual = past.isEmpty ? 0 : Double(past.reduce(0, +)) / Double(past.count)
        let byNow = usual * Double((streak.firstIndex(where: \.isToday) ?? 0) + 1) / 7
        return paced(.health, .init(value: Self.parts(minutes: Int((Double(weekSeconds) / 60).rounded())), title: "trained this week", note: usual > 0 ? "of a usual \(Self.durationText(Int(usual)))" : nil),
                     parts: weekActivities.sorted { $0.date.date < $1.date.date }.map { .init(id: $0.id, amount: Double($0.durationS) / 3600, face: .init(value: Self.parts(minutes: Int((Double($0.durationS) / 60).rounded())),
                                                                                                                                                title: $0.name, note: cal.weekdayDay($0.date.date))) },
                     usual: usual / 3600, byNow: byNow / 3600, foot: verdict(Double(weekSeconds), byNow: byNow, usual: usual) { Self.durationText(Int($0)) })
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
                            clock: cal.shortDay(now), foot: runStatus.lastRunText.map { "last run \($0)" } ?? "no run yet")
    }
}
