import Foundation

/// Finance's insight cards: categories, fixed costs, trips, the calendar, budgets and the insight feed.
/// Only outgoing payments in the vault's currency count, never money moved between his own accounts.
extension Derived {
    /// Payments that count as spending, oldest first.
    var spending: [Transaction] {
        once { data.finance.transactions.filter { $0.amount < 0 && $0.own != true && $0.currency == data.settings.currency } }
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

    /// What a usual stretch as long as this period has spent: this month up to today, last month in full, and over the
    /// twelve months only the ones the bank history covers, with this month up to today.
    func usual(_ row: CategorySpend, _ period: SpendPeriod) -> Double {
        switch period {
        case .thisMonth: row.expected(pace: monthPace)
        case .lastMonth: row.usual
        case .year: row.usual * Double(months(.year).intersection(fullMonths).count) + row.expected(pace: monthPace)
        }
    }

    /// Against that usual stretch: +0.32 is 32% more. `nil` when there is nothing to compare with.
    func change(_ row: CategorySpend, _ period: SpendPeriod) -> Double? {
        let usual = usual(row, period)
        // A first month cut short by the start of the history is in `spent` but not in a usual one.
        return usual >= 1 ? spent(row, period) / usual - 1 : nil
    }

    private func spent(_ row: CategorySpend, _ period: SpendPeriod) -> Double {
        guard period == .year else { return row.spent }
        let counted = months(.year).intersection(fullMonths).union([currentMonth])
        return -spending.filter { $0.category == row.category && counted.contains($0.month) }.map(\.amount).reduce(0, +)
    }

    /// Highest first, each with its usual month.
    func categorySpend(_ period: SpendPeriod) -> [CategorySpend] {
        once("categorySpend.\(period.rawValue)") { sumCategories(period) }
    }

    private func sumCategories(_ period: SpendPeriod) -> [CategorySpend] {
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
    /// once a month, each within a quarter of the usual amount. One that has not come for a month and a half has stopped.
    var fixedCosts: [Recurring] { once { findFixedCosts() } }

    /// Days without a charge after which a monthly one counts as cancelled.
    static let fixedCostGap = 45

    private func findFixedCosts() -> [Recurring] {
        let recent = Set(lastMonths.dropLast().suffix(4))
        // Up to the newest payment in the bank data: when that is old, a missing charge says nothing.
        let known = spending.last.flatMap { Parse.day($0.date, cal) } ?? today
        return Dictionary(grouping: spending, by: { $0.name.lowercased() }).values.compactMap { items -> Recurring? in
            let inRecent = items.filter { recent.contains($0.month) }
            let months = Set(inRecent.map(\.month))
            guard months.count >= 3, inRecent.count <= months.count + 1, let last = items.last else { return nil }
            let amounts = inRecent.map { -$0.amount }.sorted()
            let usual = amounts[amounts.count / 2]
            guard usual > 0, amounts.allSatisfy({ abs($0 - usual) <= usual / 4 }) else { return nil }
            let paid = Parse.day(last.date, cal)
            if let paid, cal.days(from: paid, to: known) > Self.fixedCostGap { return nil }
            // The next one is never a day that has passed.
            let next = paid.flatMap { paid in (1...24).lazy.map { cal.add(months: $0, to: paid) }.first { $0 >= today } }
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
        /// The event's title, as he wrote it: draw it with `Text(verbatim:)`.
        let title: String
        let start: Date
        /// The last day away.
        let end: Date
        let upcoming: Bool
        let ongoing: Bool
        let days: Int
        /// Travel bookings (flights, hotels) paid in the weeks before it, oldest first.
        let booked: [Transaction]
        /// Paid from the first day to the last, or to today; fixed costs left out. Oldest first.
        let during: [Transaction]
        /// Highest first.
        let categories: [(SpendCategory, Double)]
        var id: String { "\(start.timeIntervalSince1970)-\(title)" }
        /// Bookings and spending away together.
        var total: Double { -(booked + during).map(\.amount).reduce(0, +) }
    }

    /// How far back before a trip a travel booking still counts towards it.
    static let tripBookingDays = 120

    /// An all-day event counts as a trip if its title names a place (LISBON, MEGEVE) or has one of his trip words.
    static func isTrip(_ event: CalEvent, words: [String], places: Set<String> = Places.names) -> Bool {
        words.contains { !$0.isEmpty && event.title.localizedCaseInsensitiveContains($0) }
            || Places.named(in: event.title, among: places)
    }

    /// His trips: the all-day events of two days or more in his iCloud calendars whose title names a place
    /// or has one of the `trip_words` in settings. Newest first. A travel booking before a trip goes to the first trip after it.
    var trips: [Trip] { once { buildTrips() } }

    private func buildTrips() -> [Trip] {
        let fixed = Set(fixedCosts.map { $0.name.lowercased() })
        let spans = data.trips.filter { Self.isTrip($0, words: data.settings.tripWords) }.map { event -> (CalEvent, Date, Date) in
            let start = cal.startOfDay(event.start)
            // An all-day event ends at midnight after its last day.
            return (event, start, max(start, cal.add(days: -1, to: cal.startOfDay(event.end))))
        }
        .sorted { $0.1 < $1.1 }
        let counted = spending.filter { !fixed.contains($0.name.lowercased()) }
        var claimed = Set<String>()
        var built: [Trip] = []
        for (event, start, end) in spans {
            let upcoming = start > today
            let from = cal.isoDay(start), to = cal.isoDay(min(end, today))
            let during = upcoming ? [] : counted.filter { $0.date >= from && $0.date <= to }
            claimed.formUnion(during.map(\.id))
            // Bookings before the trip, back to the previous trip or the booking window, whichever is nearer.
            let earliest = cal.isoDay(cal.add(days: -Self.tripBookingDays, to: start))
            let booked = counted.filter {
                $0.category == .travel && $0.date >= earliest && $0.date < from && !claimed.contains($0.id)
            }
            claimed.formUnion(booked.map(\.id))
            let byCategory = (booked + during).reduce(into: [SpendCategory: Double]()) { $0[$1.category, default: 0] -= $1.amount }
            built.append(Trip(title: event.title.isEmpty ? "Trip" : event.title, start: start, end: end, upcoming: upcoming,
                              ongoing: !upcoming && end >= today, days: cal.days(from: start, to: end) + 1,
                              booked: booked, during: during, categories: byCategory.sorted { $0.value > $1.value }))
        }
        return built.sorted { $0.start > $1.start }
    }

    /// This year's trips so far: how many, days away up to today, spent away.
    var tripsThisYear: (count: Int, days: Int, spent: Double) {
        trips.filter { !$0.upcoming && cal.format($0.start, "yyyy") == currentYear }.reduce(into: (0, 0, 0.0)) { sum, trip in
            sum.0 += 1
            sum.1 += cal.days(from: trip.start, to: min(trip.end, today)) + 1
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
        if let trip = trips.first(where: { !$0.upcoming }), trip.total > 0, cal.days(from: trip.end, to: today) <= 45 {
            let top = trip.categories.prefix(2).map { $0.0.title.lowercased() }.joined(separator: " and ")
            found.append(Insight(symbol: "airplane", hue: SpendCategory.travel.hue, title: "\(trip.title)\(trip.ongoing ? " so far" : ""): \(money(trip.total.rounded()))",
                                 detail: "\(cal.format(trip.start, "d MMM"))\(trip.ongoing ? " to now" : " – " + cal.format(trip.end, "d MMM")). Mostly \(top)."))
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
