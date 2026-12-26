import Foundation

/// The blocks that look across Desk's areas: today's three, the step grid, the year, what goes with what, money ahead, the body.
/// All of it is counted from files Desk already reads. No network, no model.
extension Derived {
    // MARK: Today's three

    /// One small thing from each pile that waits: an opening, a person, a step of an application.
    struct Move: Identifiable, Hashable {
        enum Kind: String {
            case target = "Apply", person = "Write to", step = "Next step"
            /// The button that finishes it.
            var done: String {
                switch self {
                case .target: "Applied"
                case .person: "Written"
                case .step: "Done"
                }
            }
        }
        let id: String
        let kind: Kind
        let title: String
        let detail: String
        let why: String
        let opens: DeskItem
        /// What a click shows: for a step, its programme.
        var shows: DeskItem { if case .check(let path, _) = opens { .uni(path) } else { opens } }
    }

    private var openTargets: [Target] { applyNow.filter { $0.status == .open && !$0.gone && !lapsed($0) } }
    private var openCards: [UniCard] { uniCards.filter { !$0.isSubmitted && !$0.isClosed } }

    func moves(skipping skipped: Set<String> = []) -> [Move] {
        func fresh(_ move: Move) -> Bool { !skipped.contains(move.id) }
        let target = openTargets.lazy.map { target in
            Move(id: "target.\(target.id)", kind: .target, title: target.company,
                 detail: [target.role, target.city].compactMap { $0 }.joined(separator: ", "),
                 why: daysLeft(target.deadline).map { "Closes in \(Self.plural($0, "day"))" }
                    ?? (target.shortlist != nil ? "On your shortlist" : target.start.map { "Starts: \($0)" } ?? "Open"),
                 opens: .target(target.id))
        }.first(where: fresh)
        let person = people(status: .notContacted).lazy.map { person in
            Move(id: "person.\(person.id)", kind: .person, title: person.name,
                 detail: [person.role, person.university ?? person.programme].compactMap { $0 }.joined(separator: ", "),
                 why: person.why ?? "Not contacted yet", opens: .person(person.id))
        }.first(where: fresh)
        return [target, person, sharedStep(fresh)].compactMap { $0 }
    }

    /// Of the steps that come next somewhere, the one most programmes still need; of two, the one due first.
    private func sharedStep(_ fresh: (Move) -> Bool) -> Move? {
        let cards = openCards
        let needs = Dictionary(cards.flatMap { card in card.programme.items.filter { !$0.done }.map { (Self.key(card.stepName($0)), 1) } }, uniquingKeysWith: +)
        var best: (count: Int, move: Move)?
        // The cards come nearest deadline first, and the first of the best is kept.
        for card in cards {
            guard let item = card.programme.items.first(where: { !$0.done }) else { continue }
            let count = needs[Self.key(card.stepName(item))] ?? 1
            let due = card.daysLeft.map { "Due in \(Self.plural($0, "day"))" } ?? "No deadline yet"
            let move = Move(id: "step.\(card.id).\(item.line)", kind: .step, title: item.title, detail: card.school,
                            why: count > 1 ? "\(count) programmes still need it" : due, opens: .check(path: card.programme.path, line: item.line))
            if fresh(move), count > best?.count ?? 0 { best = (count, move) }
        }
        return best?.move
    }

    /// Everything the three piles hold, and the day they are empty at three a day.
    var pile: (count: Int, done: Date)? {
        let count = openTargets.count + people(status: .notContacted).count + openCards.map { $0.programme.items.filter { !$0.done }.count }.reduce(0, +)
        return count == 0 ? nil : (count, cal.add(days: (count - 1) / 3, to: today))
    }

    // MARK: Step grid

    struct StepGrid {
        struct Row: Identifiable {
            let card: UniCard
            /// One per step; `nil` where the programme does not ask for it.
            let cells: [Check?]
            var id: String { card.id }
        }
        let steps: [(title: String, done: Int, of: Int)]
        let rows: [Row]
        /// Steps left out because only one programme has them and there is no room.
        let more: Int
    }

    static let gridSteps = 9

    /// Programmes against steps, in the order the checklists have them on average.
    var stepGrid: StepGrid {
        let cards = uniCards
        var places: [String: (title: String, at: [Double])] = [:]
        for card in cards {
            for (index, item) in card.programme.items.enumerated() {
                let name = card.stepName(item)
                places[Self.key(name), default: (name, [])].at.append(Double(index) / Double(max(1, card.programme.items.count - 1)))
            }
        }
        // The most shared ones stay when there are too many.
        let kept = places.sorted { ($1.value.at.count, $0.key) < ($0.value.at.count, $1.key) }.prefix(Self.gridSteps)
            .sorted { ($0.value.at.reduce(0, +) / Double($0.value.at.count), $0.key) < ($1.value.at.reduce(0, +) / Double($1.value.at.count), $1.key) }
        let rows = cards.map { card in
            StepGrid.Row(card: card, cells: kept.map { step in card.programme.items.first { Self.key(card.stepName($0)) == step.key } })
        }
        return StepGrid(steps: kept.enumerated().map { index, step in
            let cells = rows.compactMap { $0.cells[index] }
            return (step.value.title, cells.filter(\.done).count, cells.count)
        }, rows: rows, more: places.count - kept.count)
    }

    // MARK: The year

    /// What one day held. Money in the vault's currency, the rest in hours.
    struct LifeDay: Identifiable {
        let date: Date
        var spent = 0.0
        var taught = 0.0
        var trained = 0.0
        var id: Date { date }
    }

    enum YearRing: String, CaseIterable, Identifiable {
        case spent = "Spent", taught = "Taught", trained = "Trained"
        var id: String { "ring." + rawValue }
        var place: String {
            switch self {
            case .spent: "Outer ring"
            case .taught: "Middle ring"
            case .trained: "Inner ring"
            }
        }
        func value(_ day: LifeDay) -> Double {
            switch self {
            case .spent: day.spent
            case .taught: day.taught
            case .trained: day.trained
            }
        }
    }

    private var spentByDay: [String: Double] { once { Dictionary(spending.map { (String($0.date.prefix(10)), -$0.amount) }, uniquingKeysWith: +) } }
    private var trainedByDay: [String: Double] {
        once { Dictionary(data.activities.map { (cal.isoDay($0.date.date), Double($0.durationS) / 3600) }, uniquingKeysWith: +) }
    }
    private var taughtByDay: [String: Double] {
        once { Dictionary(taughtDays.map { (cal.isoDay($0.date), $0.hours) }, uniquingKeysWith: +) }
    }

    /// The dated lessons of the Classes note. The demo has only months, so there each student gets a weekday.
    var taughtDays: [LessonDate] {
        guard data.tutoring.lessonDates.isEmpty, data.settings.demoToday != nil else { return data.tutoring.lessonDates }
        let students = Dictionary(Set(data.tutoring.lessons.map(\.initials)).sorted().enumerated().map { ($1, $0) }, uniquingKeysWith: { $1 })
        return data.tutoring.lessons.flatMap { row -> [LessonDate] in
            guard row.lessons > 0, let month = Parse.day(row.month + "-01", cal) else { return [] }
            let first = cal.add(days: ((students[row.initials] ?? 0) * 2 + 1) % 6, to: month)
            return (0..<row.lessons).map { index in
                LessonDate(date: cal.add(days: index * 7 % 28 + index / 4, to: first), initials: row.initials, hours: row.hours / Double(row.lessons))
            }
        }.filter { $0.date <= today }
    }

    /// The rings that hold anything, in any year. Without his watch Desk knows of no training, which is not the same as 0 h.
    var yearRings: [YearRing] {
        YearRing.allCases.filter { ring in
            switch ring {
            case .spent: !spentByDay.isEmpty
            case .taught: !taughtByDay.isEmpty
            case .trained: !trainedByDay.isEmpty
            }
        }
    }

    private func lifeDay(_ date: Date) -> LifeDay {
        // A payment the bank has dated tomorrow waits for tomorrow.
        guard date <= today else { return LifeDay(date: date) }
        let key = cal.isoDay(date)
        return LifeDay(date: date, spent: spentByDay[key] ?? 0, taught: taughtByDay[key] ?? 0, trained: trainedByDay[key] ?? 0)
    }

    /// Every day of a year, 1 January first. Days still to come are empty.
    func year(_ year: Int) -> [LifeDay] {
        once("year.\(year)") {
            guard let first = cal.date(year: year, month: 1, day: 1), let next = cal.date(year: year + 1, month: 1, day: 1) else { return [] }
            return (0..<cal.days(from: first, to: next)).map { lifeDay(cal.add(days: $0, to: first)) }
        }
    }

    var thisYear: Int { cal.calendar.component(.year, from: today) }

    /// The first year with anything in it.
    var firstYear: Int {
        [spentByDay, taughtByDay, trainedByDay].compactMap { $0.keys.min() }.min().flatMap { Int($0.prefix(4)) } ?? thisYear
    }

    /// Everything known about one day, a line each.
    func dayLines(_ date: Date) -> [(symbol: String, title: String, value: String)] {
        let key = cal.isoDay(date)
        let lessons = taughtDays.filter { cal.isoDay($0.date) == key }.map { ("person.2", studentName($0.initials), Self.hoursText($0.hours)) }
        let sport = data.activities.filter { cal.isoDay($0.date.date) == key }.map { (Self.activitySymbol($0.type), $0.name, Self.durationText($0.durationS)) }
        let night = data.body.first { cal.isoDay($0.date.date) == key }?.sleepS.map { [("moon", "Sleep", Self.durationText($0))] } ?? []
        let paid = spending.filter { $0.date.hasPrefix(key) }.sorted { $0.amount < $1.amount }.map { ($0.category.symbol, $0.name, money(-$0.amount)) }
        return night + lessons + sport + paid
    }

    var yearSummary: [Phrase] {
        let days = year(thisYear), gone = days.filter { $0.date <= today }.count
        guard let top = days.max(by: { $0.taught < $1.taught }), top.taught > 0 else {
            return [Phrase(text: "Day \(gone) of \(days.count).", strong: true)]
        }
        return [Phrase(text: "Day \(gone) of \(days.count).", strong: true),
                Phrase(text: " Most lessons in a day: \(Self.hoursText(top.taught)), on \(cal.format(top.date, "d MMMM")).")]
    }

    // MARK: What goes with what

    /// Two kinds of days that differ in one thing, clearly and often enough. It says what goes together, never why.
    struct Pattern: Identifiable {
        let id: String
        let text: [Phrase]
        /// The average on those days and on the others, as words.
        let with: String, without: String
        /// Both averages as a share of the larger one.
        let share: Double, other: Double
        let days: (with: Int, without: Int)
        let strength: Double
    }

    /// How sure a pattern must be: about one in a thousand by chance, so that thirty comparisons do not produce one on their own.
    static let patternStrength = 3.3
    static let patternDays = 12
    static let patternGap = 0.2

    var patterns: [Pattern] { once { findPatterns() } }

    private func findPatterns() -> [Pattern] {
        let first = spentByDay.keys.min().flatMap { Parse.day($0, cal) } ?? today
        let span = min(365, cal.days(from: first, to: today))
        guard span >= 60 else { return [] }
        let days = (1...span).reversed().map { lifeDay(cal.add(days: -$0, to: today)) }
        let fixed = Dictionary(fixedCosts.map { ($0.name.lowercased(), 1) }, uniquingKeysWith: { $1 })
        func byDay(_ items: [Transaction]) -> [String: Double] { Dictionary(items.map { (String($0.date.prefix(10)), -$0.amount) }, uniquingKeysWith: +) }
        let free = byDay(spending.filter { fixed[$0.name.lowercased()] == nil }), food = byDay(spending.filter { $0.category == .food })
        let sleep = Dictionary(data.body.compactMap { night in night.sleepS.map { (cal.isoDay(night.date.date), Double($0) / 3600) } }, uniquingKeysWith: { $1 })
        let keys = days.map { cal.isoDay($0.date) }, trainedFrom = trainedByDay.keys.min() ?? "9999"
        func weekday(_ day: LifeDay) -> Int { cal.calendar.component(.weekday, from: day.date) }

        // What is measured on a day; `nil` when nothing is known about it.
        let results: [(id: String, more: String, less: String, unit: (Double) -> String, value: (Int) -> Double?)] = [
            ("spent", "you spend %@ more", "you spend %@ less", { money($0.rounded()) }, { free[keys[$0]] ?? 0 }),
            ("food", "you spend %@ more on eating out", "you spend %@ less on eating out", { money(($0 * 10).rounded() / 10) }, { food[keys[$0]] ?? 0 }),
            ("taught", "you teach %@ more", "you teach %@ less", { Self.hoursText(($0 * 10).rounded() / 10) }, { days[$0].taught }),
            ("trained", "you train %@ more", "you train %@ less", { Self.durationText(Int($0 * 3600)) }, { keys[$0] < trainedFrom ? nil : days[$0].trained }),
            ("slept", "you sleep %@ longer", "you sleep %@ less", { Self.durationText(Int($0 * 3600)) }, { sleep[keys[$0]] }),
        ]
        let names = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"]
        // What sets the days apart, the family it belongs to (one per result), and the results it would only repeat.
        var splits: [(family: String, words: String, skips: Set<String>, holds: (Int) -> Bool?)] = [
            ("week", "At weekends", [], { [1, 7].contains(weekday(days[$0])) }),
            ("teaching", "On days you teach", ["taught"], { days[$0].taught > 0 }),
            ("training", "On days you train", ["trained"], { keys[$0] < trainedFrom ? nil : days[$0].trained > 0 }),
            ("start", "In the first week of a month", [], { cal.day(days[$0].date) <= 7 }),
            ("night", "After less than 6 h 30 of sleep", ["slept"], { sleep[keys[$0]].map { $0 < 6.5 } }),
            ("after", "The night after training", ["trained"], { $0 == 0 || keys[$0] < trainedFrom ? nil : days[$0 - 1].trained > 0 }),
        ]
        splits += names.enumerated().map { index, name in ("week", "On \(name)", [], { weekday(days[$0]) == index + 1 }) }

        var found: [Pattern] = []
        for result in results {
            for split in splits where !split.skips.contains(result.id) && (split.family != "after" || result.id == "slept") {
                var yes: [Double] = [], no: [Double] = []
                for index in days.indices {
                    guard let holds = split.holds(index), let value = result.value(index) else { continue }
                    if holds { yes.append(value) } else { no.append(value) }
                }
                guard min(yes.count, no.count) >= Self.patternDays else { continue }
                let with = yes.reduce(0, +) / Double(yes.count), without = no.reduce(0, +) / Double(no.count)
                let z = Self.rankTest(yes, no)
                // The averages must say the same as the ranks, or one big day made the difference.
                guard abs(z) >= Self.patternStrength, (with > without) == (z > 0), without > 0 else { continue }
                let change = with / without - 1
                guard abs(change) >= (result.id == "slept" ? Self.patternGap / 4 : Self.patternGap) else { continue }
                let amount = result.id == "slept" ? result.unit(abs(with - without)) : change >= 1 ? String(format: "%.1f×", with / without) : "\(Int((abs(change) * 100).rounded()))%"
                let words = (change >= 1 && result.id != "slept" ? result.more.replacingOccurrences(of: " more", with: " as much") : change > 0 ? result.more : result.less)
                found.append(Pattern(id: "\(result.id).\(split.words)", text: [Phrase(text: split.words + ", ", strong: false), Phrase(text: words.replacingOccurrences(of: "%@", with: amount), strong: true)],
                                     with: result.unit(with), without: result.unit(without), share: with / max(with, without), other: without / max(with, without), days: (yes.count, no.count), strength: abs(z)))
            }
        }
        // The strongest of each family for a result, then the strongest of all.
        var seen: Set<String> = [], perResult: [String: Int] = [:]
        return found.sorted { ($0.strength, $1.id) > ($1.strength, $0.id) }.filter { pattern in
            let result = String(pattern.id.prefix { $0 != "." })
            let family = splits.first { pattern.id == "\(result).\($0.words)" }?.family ?? ""
            guard seen.insert("\(result).\(family)").inserted, perResult[result, default: 0] < 2 else { return false }
            perResult[result, default: 0] += 1
            return true
        }.prefix(5).map { $0 }
    }

    /// Mann-Whitney: how clearly one group ranks above the other, in standard deviations. A few huge days cannot fake it.
    static func rankTest(_ a: [Double], _ b: [Double]) -> Double {
        let all = (a.map { ($0, true) } + b.map { ($0, false) }).sorted { $0.0 < $1.0 }
        let n = Double(all.count), na = Double(a.count), nb = Double(b.count)
        var ranks = 0.0, ties = 0.0, start = 0
        while start < all.count {
            var end = start
            while end + 1 < all.count, all[end + 1].0 == all[start].0 { end += 1 }
            let same = Double(end - start + 1)
            ranks += Double(start + end + 2) / 2 * Double(all[start...end].filter(\.1).count)
            ties += same * same * same - same
            start = end + 1
        }
        let spread = (na * nb / 12 * (n + 1 - ties / (n * (n - 1)))).squareRoot()
        return n > 1 && spread > 0 ? (ranks - na * (na + 1) / 2 - na * nb / 2) / spread : 0
    }

    // MARK: Money ahead

    /// What the forecast stands on: the balance and an average month of the last half year.
    struct Ahead {
        struct Choice: Equatable { var hours: Double, other: Double, spending: Double }
        let start: Double
        let from: Date, to: Date
        /// Paid per hour taught.
        let hourPay: Double
        let owed: Double
        let fixed: [(day: Int, amount: Double)]
        let usual: Choice
    }

    /// `nil` without a balance or a full month to average.
    var ahead: Ahead? { once { [findAhead()] }[0] }

    private func findAhead() -> Ahead? {
        let full = moneyBars.dropLast().suffix(6).filter { $0.payments > 0 }
        let accounts = data.finance.accounts.filter { $0.currency == data.settings.currency }.compactMap(\.balance)
        guard !accounts.isEmpty, !full.isEmpty, let spent = usualSpending else { return nil }
        let months = Set(full.map(\.key)), lessons = data.tutoring.lessons.filter { months.contains($0.month) }
        let hours = lessons.map(\.hours).reduce(0, +), paid = lessons.compactMap(\.amount).reduce(0, +)
        let count = Double(full.count), received = full.map(\.received).reduce(0, +) / count
        let year = cal.calendar.component(.month, from: today) >= 6 ? thisYear + 1 : thisYear
        return Ahead(start: accounts.reduce(0, +), from: today, to: cal.date(year: year, month: 8, day: 31) ?? cal.add(months: 9, to: today),
                     hourPay: hours > 0 ? paid / hours : 0, owed: owedAmount, fixed: fixedCosts.map { ($0.day, $0.amount) },
                     usual: .init(hours: (hours / count / Self.weeksAMonth * 2).rounded() / 2, other: max(0, ((received - paid / count) / 10).rounded() * 10),
                                  spending: (spent / 10).rounded() * 10))
    }

    static let weeksAMonth = 52.0 / 12

    /// The balance at the end of each day. Fixed costs go out on their day, the rest of a month's spending evenly;
    /// lessons are paid on the 5th for the month before, other money comes on the 1st.
    func balances(_ ahead: Ahead, _ choice: Ahead.Choice) -> [(date: Date, balance: Double)] {
        let fixed = ahead.fixed.map(\.amount).reduce(0, +), free = max(0, choice.spending - fixed), scale = fixed > choice.spending ? choice.spending / fixed : 1
        var balance = ahead.start
        return (0...max(1, cal.days(from: ahead.from, to: ahead.to))).map { offset in
            let date = cal.add(days: offset, to: ahead.from)
            guard offset > 0 else { return (date, balance) }
            let day = cal.day(date), length = cal.calendar.range(of: .day, in: .month, for: date)?.count ?? 30
            balance -= free / Double(length)
            // The 31st falls on the last day of a shorter month.
            balance -= ahead.fixed.filter { min($0.day, length) == day }.map(\.amount).reduce(0, +) * scale
            if day == 1 { balance += choice.other }
            if day == 5 {
                let first = cal.monthKey(cal.add(months: -1, to: date)) == cal.monthKey(ahead.from)
                balance += first ? ahead.owed + max(0, max(earnedThisMonth, choice.hours * ahead.hourPay * Self.weeksAMonth) - askedThisMonth) : choice.hours * ahead.hourPay * Self.weeksAMonth
            }
            return (date, balance)
        }
    }

    // MARK: The body

    /// One of last night's signs against its usual range.
    struct Sign: Identifiable {
        let id: String
        let value: [Figure.Part]
        let note: String
        let good: Bool
        /// 0…1 on a scale that holds the last weeks: the value, and the usual band.
        let place: Double
        let usual: ClosedRange<Double>
    }

    var lastNight: BodyDay? { data.body.last { cal.days(from: $0.date.date, to: today) <= 1 } }

    /// How rested he is, from how many signs are where they usually are. A simple count, not Garmin's Training Readiness.
    var readiness: (line: String, detail: String, signs: [Sign])? {
        guard let night = lastNight else { return nil }
        let past = Array(data.body.filter { $0.date.date < night.date.date }.suffix(30))
        func sign(_ name: String, _ now: Double?, _ values: [Double?], _ unit: String?, higherIsBetter: Bool = true, text: ((Double) -> [Figure.Part])? = nil, band: ClosedRange<Double>? = nil) -> Sign? {
            let known = values.compactMap { $0 }
            guard let now, known.count >= 7 else { return nil }
            let mean = known.reduce(0, +) / Double(known.count)
            let spread = max(0.01 * mean, (known.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(known.count)).squareRoot())
            let usual = band ?? (mean - spread)...(mean + spread)
            let low = min(now, usual.lowerBound, known.min() ?? now), high = max(now, usual.upperBound, known.max() ?? now), length = max(high - low, 0.001)
            func at(_ value: Double) -> Double { (value - low) / length }
            let good = higherIsBetter ? now >= usual.lowerBound : now <= usual.upperBound
            let words = good ? (higherIsBetter ? now > usual.upperBound : now < usual.lowerBound) ? "Better than usual" : "As usual" : higherIsBetter ? "Lower than usual" : "Higher than usual"
            return Sign(id: name, value: text?(now) ?? [.init(text: String(Int(now.rounded())))] + (unit.map { [.init(text: $0, unit: true)] } ?? []), note: words, good: good,
                        place: at(now), usual: at(usual.lowerBound)...at(usual.upperBound))
        }
        let band = night.hrvLow.flatMap { low in night.hrvHigh.flatMap { low < $0 ? low...$0 : nil } }
        let signs = [
            sign("Sleep", night.sleepS.map(Double.init), past.map { $0.sleepS.map(Double.init) }, nil, text: { Self.parts(minutes: Int($0 / 60)) }),
            sign("Heart-rate variability", night.hrv, past.map(\.hrv), "ms", band: band),
            sign("Resting heart rate", night.restingHr.map(Double.init), past.map { $0.restingHr.map(Double.init) }, "bpm", higherIsBetter: false),
            sign("Body Battery", night.batteryHigh.map(Double.init), past.map { $0.batteryHigh.map(Double.init) }, nil),
        ].compactMap { $0 }
        guard signs.count >= 2 else { return nil }
        let good = signs.filter(\.good).count
        let line = good == signs.count ? "A good day to push" : signs.count - good == 1 ? "A normal day" : "Take it easy today"
        return (line, "\(good) of \(signs.count) signs are as good as usual", signs)
    }

    /// The last nights with a bedtime, oldest first: from and to in hours after noon, so that midnight is 12.
    func nights(_ count: Int = 14) -> [(date: Date, from: Double, to: Double, slept: Int, score: Int?)] {
        func hours(_ text: String?) -> Double? {
            guard let parts = text?.split(separator: ":").compactMap({ Double($0) }), parts.count >= 2 else { return nil }
            return (parts[0] + parts[1] / 60 + 12).truncatingRemainder(dividingBy: 24)
        }
        return data.body.suffix(count).compactMap { night in
            guard let from = hours(night.bed), let to = hours(night.up), let slept = night.sleepS, to > from else { return nil }
            return (night.date.date, from, to, slept, night.score)
        }
    }
}

/// A day of the body, as `scripts/garmin.py` writes it. The date is the morning the night ended.
struct BodyDay: Decodable, Hashable {
    var date: Stamp
    var sleepS: Int?
    var deepS: Int?
    var remS: Int?
    /// Clock times, "23:41".
    var bed: String?
    var up: String?
    var score: Int?
    var hrv: Double?
    var hrvLow: Double?
    var hrvHigh: Double?
    var restingHr: Int?
    var batteryHigh: Int?
    var batteryLow: Int?
    var stress: Int?
    var steps: Int?
}

/// `garmin.json`: what the Garmin script fetched. In Live it stays on this Mac, outside the vault.
struct GarminExport: Decodable {
    static let file = URL.applicationSupportDirectory.appending(path: "Desk/garmin.json")
    var updated: Stamp?
    var days: [BodyDay]
    var activities: [Activity]
}

extension Derived.UniCard {
    /// What a step is called across the programmes: without the note behind it, so "Letters (0/3)" and "Letters — both asked" are one step.
    /// Two steps of one checklist that differ only in the note keep their full names.
    func stepName(_ item: Check) -> String {
        func plain(_ title: String) -> String {
            let end = [" (", " — ", " – ", " - "].compactMap { title.range(of: $0)?.lowerBound }.min() ?? title.endIndex
            return end == title.startIndex ? title : String(title[..<end])
        }
        let name = plain(item.title)
        return programme.items.filter { plain($0.title) == name }.count > 1 ? item.title : name
    }
}
