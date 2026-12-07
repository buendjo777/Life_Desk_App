import Foundation

/// Finance's insight cards: categories, fixed costs, trips, the calendar, budgets and the insight feed.
/// Only outgoing payments in the vault's currency count, never money moved between his own accounts.
extension Derived {
    /// Payments that count as spending, oldest first.
    var spending: [Transaction] {
        data.finance.transactions.filter { $0.amount < 0 && $0.own != true && $0.currency == data.settings.currency }
    }

    /// Full months, up to the last twelve, that the history fully covers. The first month may be cut short.
    var fullMonths: [String] {
        guard let first = spending.map(\.month).min() else { return [] }
        return Array(lastMonths.dropLast().filter { $0 > first }.suffix(12))
    }

    /// How far through this month today is, 0…1.
    var monthPace: Double {
        let days = cal.calendar.range(of: .day, in: .month, for: today)?.count ?? 30
        return Double(cal.calendar.component(.day, from: today)) / Double(days)
    }

    // MARK: Categories

    struct CategorySpend: Identifiable {
        let category: SpendCategory
        var spent = 0.0
        var payments = 0
        /// An average full month.
        var usual = 0.0
        /// The part of a usual month that is fixed costs, which fall due in full whatever the day.
        var fixed = 0.0
        var id: String { category.rawValue }
        /// What a usual month has spent by this point of the month.
        func expected(pace: Double) -> Double { fixed + max(0, usual - fixed) * pace }
        /// Against a usual month by this day: +0.32 is 32% more.
        func change(pace: Double) -> Double? { expected(pace: pace) >= 1 ? spent / expected(pace: pace) - 1 : nil }
    }

    enum SpendPeriod: String, CaseIterable, Identifiable {
        case thisMonth, lastMonth, year
        var id: String { rawValue }
        var title: String {
            switch self {
            case .thisMonth: "This month"
            case .lastMonth: "Last month"
            case .year: "12 months"
            }
        }
    }

    func months(_ period: SpendPeriod) -> Set<String> {
        switch period {
        case .thisMonth: [currentMonth]
        case .lastMonth: Set(lastMonths.suffix(2).prefix(1))
        case .year: Set(lastMonths.suffix(12))
        }
    }

    /// Highest first, each with its usual month.
    func categorySpend(_ period: SpendPeriod) -> [CategorySpend] {
        let shown = months(period)
        let full = Set(fullMonths)
        var result: [SpendCategory: CategorySpend] = [:]
        for item in spending {
            if shown.contains(item.month) {
                result[item.category, default: CategorySpend(category: item.category)].spent -= item.amount
                result[item.category, default: CategorySpend(category: item.category)].payments += 1
            }
            if full.contains(item.month) {
                result[item.category, default: CategorySpend(category: item.category)].usual -= item.amount / Double(full.count)
            }
        }
        for item in fixedCosts { result[item.category]?.fixed += item.amount }
        return result.values.filter { $0.spent > 0 }.sorted { ($0.spent, $1.category.rawValue) > ($1.spent, $0.category.rawValue) }
    }

    /// The places behind a category in that period, highest first.
    func places(in category: SpendCategory, _ period: SpendPeriod) -> [Money] {
        let shown = months(period)
        return spending.filter { $0.category == category && shown.contains($0.month) }
            .reduce(into: [String: Money]()) { $0[$1.name, default: Money(key: $1.name)].add($1) }.values
            .sorted { ($0.spent, $1.key) > ($1.spent, $0.key) }
    }

    /// The category of a merchant, as Desk shows it.
    func category(of name: String) -> SpendCategory {
        data.finance.categories[name] ?? data.finance.transactions.last { $0.name == name }?.category ?? .other
    }

    // MARK: Fixed costs

    struct Recurring: Identifiable {
        let name: String
        /// The usual charge.
        let amount: Double
        let day: Int
        let next: Date?
        let category: SpendCategory
        /// The month it first appeared.
        let since: String
        var id: String { name }
    }

    /// Charges that come back every month at about the same amount: in at least three of the last four full months,
    /// once a month, each within a quarter of the usual amount.
    var fixedCosts: [Recurring] {
        let recent = Set(lastMonths.dropLast().suffix(4))
        return Dictionary(grouping: spending, by: { $0.name.lowercased() }).values.compactMap { items -> Recurring? in
            let inRecent = items.filter { recent.contains($0.month) }
            let months = Set(inRecent.map(\.month))
            guard months.count >= 3, inRecent.count <= months.count + 1, let last = items.last else { return nil }
            let amounts = inRecent.map { -$0.amount }.sorted()
            let usual = amounts[amounts.count / 2]
            guard usual > 0, amounts.allSatisfy({ abs($0 - usual) <= usual / 4 }) else { return nil }
            let next = Parse.day(last.date, cal).map { cal.add(months: 1, to: $0) }
            return Recurring(name: last.name, amount: usual, day: last.day, next: next, category: last.category, since: items[0].month)
        }
        .sorted { ($0.day, $0.name) < ($1.day, $1.name) }
    }

    var fixedTotal: Double { fixedCosts.map(\.amount).reduce(0, +) }

    /// A charge seen twice, about a month apart, for the first time lately: probably a new subscription.
    var newMonthlyCharge: Recurring? {
        Dictionary(grouping: spending, by: { $0.name.lowercased() }).values.compactMap { items -> Recurring? in
            guard items.count == 2, let first = Parse.day(items[0].date, cal), let second = Parse.day(items[1].date, cal) else { return nil }
            let gap = cal.days(from: first, to: second)
            let same = abs(items[0].amount - items[1].amount) <= abs(items[0].amount) / 10
            guard (25...35).contains(gap), same, cal.days(from: second, to: today) <= 35 else { return nil }
            return Recurring(name: items[1].name, amount: -items[1].amount, day: items[1].day, next: cal.add(months: 1, to: second),
                             category: items[1].category, since: items[0].month)
        }
        .max { $0.amount < $1.amount }
    }

    // MARK: Trips

    struct Trip: Identifiable {
        /// Where he went, in order.
        let places: [String]
        /// The first flight on file.
        let start: Date
        /// The day he flew home; `nil` while that flight is not booked.
        let end: Date?
        /// No flight out on file (a train, or another inbox): when it began is unknown.
        let openStart: Bool
        /// No flight home on file, but he was back by a later trip: when it ended is unknown.
        let openEnd: Bool
        let upcoming: Bool
        let ongoing: Bool
        /// Known only when both ends are: days away, and what he spent (fixed costs left out).
        let days: Int
        let total: Double
        /// Highest first.
        let categories: [(SpendCategory, Double)]
        var counted: Bool { !upcoming && !openStart && !openEnd }
        var title: String { places.joined(separator: ", ") }
        var id: String { "\(start.timeIntervalSince1970)-\(title)" }
    }

    /// Flights joined into trips: each starts with a flight from the home airport and ends with the flight back. Newest first.
    var trips: [Trip] {
        let home = data.settings.homeAirport
        var groups: [[Flight]] = []
        for flight in data.flights.sorted(by: { ($0.date, $0.from) < ($1.date, $1.from) }) {
            if groups.isEmpty || flight.from == home || groups[groups.count - 1].last?.to == home {
                groups.append([flight])
            } else {
                groups[groups.count - 1].append(flight)
            }
        }
        let fixed = Set(fixedCosts.map { $0.name.lowercased() })
        return groups.indices.compactMap { index -> Trip? in
            let legs = groups[index]
            guard let first = legs.first, let last = legs.last, let start = Parse.day(first.date, cal) else { return nil }
            let end = last.to == home ? Parse.day(last.date, cal) : nil
            let nextStart = index + 1 < groups.count ? Parse.day(groups[index + 1][0].date, cal) : nil
            let openStart = first.from != home
            let openEnd = end == nil && ((nextStart.map { $0 <= today } ?? false) || cal.days(from: start, to: today) > 90)
            var places: [String] = []
            var at: String?
            for leg in legs {
                if leg.from != home, at != leg.from { places.append(leg.fromCity ?? leg.from) }
                if leg.to != home { places.append(leg.toCity ?? leg.to) }
                at = leg.to
            }
            places = places.reduce(into: []) { if $0.last != $1 { $0.append($1) } }
            if places.isEmpty { places = [first.fromCity ?? first.from] }
            let upcoming = start > today
            let counted = !upcoming && !openStart && !openEnd
            let from = cal.isoDay(start), to = cal.isoDay(min(end ?? today, today))
            let items = counted ? spending.filter { $0.date >= from && $0.date <= to && !fixed.contains($0.name.lowercased()) } : []
            let byCategory = items.reduce(into: [SpendCategory: Double]()) { $0[$1.category, default: 0] -= $1.amount }
            return Trip(places: places, start: start, end: end, openStart: openStart, openEnd: openEnd, upcoming: upcoming,
                        ongoing: counted && (end ?? today) >= today,
                        days: counted ? cal.days(from: start, to: end ?? today) + 1 : 0,
                        total: -items.map(\.amount).reduce(0, +), categories: byCategory.sorted { $0.value > $1.value })
        }
        .reversed()
    }

    /// This year's trips so far: how many, days away up to today, spent away.
    var tripsThisYear: (count: Int, days: Int, spent: Double) {
        trips.filter { !$0.upcoming && cal.format($0.start, "yyyy") == currentYear }.reduce(into: (0, 0, 0.0)) { sum, trip in
            sum.0 += 1
            if trip.counted { sum.1 += cal.days(from: trip.start, to: min(trip.end ?? today, today)) + 1 }
            sum.2 += trip.total
        }
    }

    // MARK: Calendar

    /// Each day of a month that had spending: day number → total and payments.
    func days(of month: String) -> [Int: (total: Double, items: [Transaction])] {
        spending.filter { $0.month == month }.reduce(into: [:]) { result, item in
            result[item.day, default: (0, [])].total -= item.amount
            result[item.day, default: (0, [])].items.append(item)
        }
    }

    /// The share of the last 90 days' spending that fell on a Saturday or Sunday.
    var weekendShare: Double? {
        let from = cal.isoDay(cal.add(days: -90, to: today))
        var weekend = 0.0, all = 0.0
        for item in spending where item.date >= from {
            guard let date = Parse.day(item.date, cal) else { continue }
            all -= item.amount
            if cal.calendar.isDateInWeekend(date) { weekend -= item.amount }
        }
        return all > 0 ? weekend / all : nil
    }

    // MARK: Budgets

    struct Budget: Identifiable {
        let category: SpendCategory
        let spent: Double
        /// Jose's limit, or else a usual month.
        let limit: Double
        let isSet: Bool
        /// Its fixed costs, due in full whatever the day.
        var fixed = 0.0
        var id: String { category.rawValue }
        var share: Double { limit > 0 ? spent / limit : 0 }
        /// Where spending should be by today, as a share of the limit.
        func due(pace: Double) -> Double { limit > 0 ? min(1, (min(fixed, limit) + max(0, limit - fixed) * pace) / limit) : pace }
    }

    /// Categories with a limit, or with spending this month, the biggest first.
    var budgets: [Budget] {
        let fixed = fixedCosts.reduce(into: [SpendCategory: Double]()) { $0[$1.category, default: 0] += $1.amount }
        let spend = Dictionary(uniqueKeysWithValues: categorySpend(.thisMonth).map { ($0.category, $0.spent) })
        let usual = Dictionary(uniqueKeysWithValues: categorySpend(.year).map { ($0.category, $0.usual) })
        return SpendCategory.allCases.compactMap { category -> Budget? in
            let set = data.finance.budgets[category.rawValue]
            let limit = set ?? Self.roundUp(usual[category] ?? 0)
            let spent = spend[category] ?? 0
            guard set != nil || (spent > 0 && limit >= 20 && category != .people && category != .cash) else { return nil }
            return Budget(category: category, spent: spent, limit: limit, isSet: set != nil, fixed: fixed[category] ?? 0)
        }
        .sorted { ($0.limit, $1.category.rawValue) > ($1.limit, $0.category.rawValue) }
    }

    /// Up to the next 10.
    static func roundUp(_ amount: Double) -> Double { (amount / 10).rounded(.up) * 10 }

    /// Limits to offer for a category: around a usual month.
    func budgetChoices(_ budget: Budget) -> [Double] {
        let base = Self.roundUp(categorySpend(.year).first { $0.category == budget.category }?.usual ?? budget.limit)
        return Array(Set([0.8, 1, 1.2, 1.5].map { Self.roundUp(base * $0) }).filter { $0 > 0 }).sorted()
    }

    // MARK: Insights

    struct Insight: Identifiable {
        let symbol: String
        let hue: Int
        let title: String
        let detail: String
        var id: String { title }
    }

    /// Up to six short findings, the most telling first.
    var insights: [Insight] {
        var found: [Insight] = []
        let thisMonth = categorySpend(.thisMonth)
        let pace = monthPace
        if let jump = thisMonth.filter({ ($0.change(pace: pace) ?? 0) > 0.15 && $0.spent >= 20 })
            .max(by: { $0.spent - $0.expected(pace: pace) < $1.spent - $1.expected(pace: pace) }), let change = jump.change(pace: pace) {
            found.append(Insight(symbol: "chart.line.uptrend.xyaxis", hue: jump.category.hue, title: "\(jump.category.title) is up \(Int((change * 100).rounded()))%",
                                 detail: "\(money(jump.spent.rounded())) so far, against \(money(jump.expected(pace: pace).rounded())) by this day in a usual month."))
        }
        if let trip = trips.first(where: { !$0.upcoming }), trip.total > 0, cal.days(from: trip.end ?? today, to: today) <= 45 {
            let top = trip.categories.prefix(2).map { $0.0.title.lowercased() }.joined(separator: " and ")
            found.append(Insight(symbol: "airplane", hue: SpendCategory.travel.hue, title: "\(trip.title)\(trip.ongoing ? " so far" : ""): \(money(trip.total.rounded()))",
                                 detail: "\(cal.format(trip.start, "d MMM"))\(trip.ongoing ? " to now" : " – " + cal.format(trip.end ?? trip.start, "d MMM")). Mostly \(top)."))
        }
        if let charge = newMonthlyCharge {
            found.append(Insight(symbol: "repeat", hue: SpendCategory.subscriptions.hue, title: "A new monthly charge",
                                 detail: "\(charge.name), \(money(charge.amount)), for the second month running."))
        }
        if let usual = usualSpending, pace > 0.15 {
            // Fixed costs are due once whatever the day; only the rest is spread over the month.
            let fixedNames = Set(fixedCosts.map { $0.name.lowercased() })
            let variable = spending.filter { $0.month == currentMonth && !fixedNames.contains($0.name.lowercased()) }.map { -$0.amount }.reduce(0, +)
            let projected = fixedTotal + variable / pace
            let change = projected / max(usual, 1) - 1
            found.append(Insight(symbol: change > 0 ? "gauge.with.dots.needle.67percent" : "leaf", hue: change > 0 ? 0 : 1,
                                 title: "\(monthName(currentMonth, pattern: "LLLL")) is \(Int(abs(change * 100).rounded()))% \(change > 0 ? "over" : "under") usual",
                                 detail: "At this pace it ends near \(money(Self.roundUp(projected))), against a usual \(money(usual.rounded()))."))
        }
        let fixedNames = Set(fixedCosts.map { $0.name.lowercased() })
        if let place = topPlaces.first(where: { !fixedNames.contains($0.key.lowercased()) }) {
            found.append(Insight(symbol: "storefront", hue: category(of: place.key).hue, title: "Top place: \(place.key)",
                                 detail: "\(Self.plural(place.payments, "payment")) in 12 months, \(money(place.spent.rounded())) in all."))
        }
        if let share = weekendShare {
            found.append(Insight(symbol: "calendar", hue: 2, title: "Weekends take \(Int((share * 100).rounded()))%",
                                 detail: "Of the last 90 days' spending, against 29% if every day cost the same."))
        }
        return Array(found.prefix(6))
    }
}
