import SwiftUI

/// The four Finance figures: balance, spent and received this month, and a usual month.
struct FinanceStat: View {
    enum Kind: String { case balance, spent, received, usual }
    @Environment(Store.self) private var store
    let kind: Kind

    var body: some View {
        let d = store.d
        let month = d.moneyThisMonth
        switch kind {
        case .balance:
            let balances = d.balances
            StatCard(title: "Balance", accent: .info) {
                Figure(balances.first ?? "—", caption: balances.count > 1 ? "and " + balances.dropFirst().joined(separator: ", ") : "In the bank")
            }
        case .spent:
            StatCard(title: "Spent", subtitle: d.monthName(month.key, pattern: "LLLL"), accent: .caution) {
                Figure(d.money(month.spent), caption: "So far this month")
            }
        case .received:
            StatCard(title: "Received", subtitle: d.monthName(month.key, pattern: "LLLL"), accent: .good) {
                Figure(d.money(month.received), caption: "So far this month")
            }
        case .usual:
            StatCard(title: "Usual month", accent: .info) {
                Figure(d.usualSpending.map { d.money($0.rounded()) } ?? "—", caption: "Average spent")
            }
        }
    }
}

/// Spending per month for the last 24 months.
struct SpendingBars: View {
    @Environment(Store.self) private var store

    var body: some View {
        let d = store.d
        let bars = d.moneyBars
        MonthBars(caption: "Spent per month · \(d.money(bars.map(\.spent).reduce(0, +))) in all",
                  bars: bars.map { .init(key: $0.key, amount: $0.spent, detail: "\(d.money($0.received)) received") })
    }
}

/// Where the money went over the last twelve months.
struct TopPlaces: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var expanded = false

    var body: some View {
        let d = store.d
        let rows = d.topPlaces
        let shown = expanded ? min(rows.count, t.listRows * 5) : min(rows.count, t.listRows)
        VStack(alignment: .leading, spacing: t.sp8) {
            SectionHeader(title: "Where it goes", subtitle: "Last 12 months")
            if rows.isEmpty { EmptyState(line: "No payments yet.") }
            ForEach(rows.prefix(shown)) { place in
                ListRow(leading: .symbol("creditcard", .caution), title: place.key, subtitle: Derived.plural(place.payments, "payment")) { _ in
                    Text(verbatim: d.money(place.spent)).style(\.bodyStrong, \.ink)
                }
            }
            if !expanded && rows.count > shown {
                MoreLine(phrases: [.init(text: "Show more places")]) { expanded = true }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Every payment, newest first.
struct RecentPayments: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var pages = 1

    var body: some View {
        let d = store.d
        let rows = d.recentPayments
        let shown = min(rows.count, pages == 1 ? t.listRows : t.listRows * 5 * (pages - 1))
        VStack(alignment: .leading, spacing: t.sp8) {
            SectionHeader(title: "Payments", subtitle: d.bankStatus)
            ForEach(rows.prefix(shown)) { item in
                ListRow(leading: .symbol(item.own == true ? "arrow.left.arrow.right" : item.amount < 0 ? "arrow.up.right" : "arrow.down.left",
                                         item.own == true ? .neutral : item.amount < 0 ? .caution : .good),
                        title: item.name, subtitle: Parse.day(item.date, d.cal).map { d.cal.format($0, "d MMM yyyy") } ?? item.date) { _ in
                    Text(verbatim: (item.amount < 0 ? "−" : "+") + d.money(abs(item.amount), in: item.currency)).style(\.bodyStrong, \.ink)
                }
            }
            if rows.count > shown {
                MoreLine(phrases: [.init(text: "Show more payments")]) { pages += 1 }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
