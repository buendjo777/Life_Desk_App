import Foundation

/// The Finance tab: what came in and went out of the bank, from `finance/` (written by the vault's `scripts/bank.py`;
/// Desk itself never talks to a bank).
extension Derived {
    /// One month's money, or one place's.
    struct Money: Identifiable {
        let key: String
        var spent = 0.0
        var received = 0.0
        var payments = 0
        var id: String { key }

        mutating func add(_ item: Transaction) {
            if item.amount < 0 { spent -= item.amount } else { received += item.amount }
            payments += 1
        }
    }

    var hasFinanceData: Bool { !data.finance.transactions.isEmpty }

    /// Payments in the vault's currency. Others are listed but not added up, as Desk has no exchange rates;
    /// neither is money moved between his own currencies.
    private var countedPayments: [Transaction] {
        data.finance.transactions.filter { $0.currency == data.settings.currency && $0.own != true }
    }

    private func money(_ items: [Transaction], by key: (Transaction) -> String) -> [String: Money] {
        items.reduce(into: [:]) { result, item in
            let k = key(item)
            result[k, default: Money(key: k)].add(item)
        }
    }

    /// The last 24 months up to this one; a month without payments is an empty bar.
    var moneyBars: [Money] {
        let byMonth = money(countedPayments) { $0.month }
        return lastMonths.map { byMonth[$0] ?? Money(key: $0) }
    }

    var moneyThisMonth: Money { moneyBars.last ?? Money(key: currentMonth) }

    /// Average spending over the last twelve full months the history covers. The first month may be cut short, so it is left out.
    var usualSpending: Double? {
        guard let first = countedPayments.map(\.month).min() else { return nil }
        let full = moneyBars.dropLast().filter { $0.key > first }.suffix(12)
        return full.isEmpty ? nil : full.map(\.spent).reduce(0, +) / Double(full.count)
    }

    /// Where the money went over the last twelve months, highest first.
    var topPlaces: [Money] {
        guard let from = lastMonths.suffix(12).first else { return [] }
        return money(countedPayments.filter { $0.amount < 0 && $0.month >= from }) { $0.name }.values
            .sorted { ($0.spent, $1.key) > ($1.spent, $0.key) }
    }

    /// Newest first.
    var recentPayments: [Transaction] { data.finance.transactions.reversed() }

    /// "in the Revolut accounts": one line per currency.
    var balances: [String] {
        let totals = data.finance.accounts.reduce(into: [String: Double]()) { $0[$1.currency, default: 0] += $1.balance ?? 0 }
        return totals.filter { $0.value != 0 || $0.key == data.settings.currency }
            .sorted { ($0.key == data.settings.currency ? 0 : 1, $0.key) < ($1.key == data.settings.currency ? 0 : 1, $1.key) }
            .map { money($0.value, in: $0.key) }
    }

    func money(_ amount: Double, in currency: String) -> String {
        currency == data.settings.currency ? money(amount) : "\(Parse.number((amount * 100).rounded() / 100)) \(currency)"
    }

    /// When the bank was last read, or why it could not be.
    var bankStatus: String {
        if data.finance.problem != nil { return "The last refresh failed" }
        if let until = data.finance.until.flatMap({ Parse.day($0, cal) }), cal.days(from: today, to: until) <= 14 {
            return cal.days(from: today, to: until) < 0 ? "Access ended: approve it again" : "Approve access again by \(cal.format(until, "d MMM"))"
        }
        guard let day = data.finance.updated.flatMap({ Parse.day(String($0.prefix(10)), cal) }) else { return "Read from the bank" }
        return "Read from the bank on \(cal.format(day, "d MMM"))"
    }

    var financeSummary: [Phrase] {
        let count = spending.filter { $0.month == currentMonth }.count
        var phrases = [Phrase(text: "\(Self.plural(count, "payment")) in \(monthName(currentMonth, pattern: "LLLL")) so far.")]
        if let end = projectedSpending { phrases.append(Phrase(text: " At this pace the month ends near \(money(Self.roundUp(end))).", strong: true)) }
        return phrases
    }

    /// What this month will have cost at the pace so far. `nil` in its first days, when it says nothing yet, or without a
    /// usual month to compare with. Fixed costs are due once whatever the day; only the rest is spread over the month.
    var projectedSpending: Double? {
        let pace = monthPace
        guard usualSpending != nil, pace > 0.15 else { return nil }
        let fixedNames = Set(fixedCosts.map { $0.name.lowercased() })
        let variable = spending.filter { $0.month == currentMonth && !fixedNames.contains($0.name.lowercased()) }.map { -$0.amount }.reduce(0, +)
        return fixedTotal + variable / pace
    }
}
