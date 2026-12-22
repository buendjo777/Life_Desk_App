import SwiftUI

/// All time and the best month. This year is on the gauge, the others are in the list beside it.
struct HistoryStat: View {
    enum Kind: String { case allTime, best }
    @Environment(Store.self) private var store
    let kind: Kind

    var body: some View {
        let d = store.d
        switch kind {
        case .allTime:
            let all = d.allTime
            Readout(title: "All time", note: all.months.min().map { "Since \(d.monthName($0))" } ?? "No lessons yet", value: Derived.moneyParts(d.money(all.amount)))
        case .best:
            let best = d.bestMonth
            Readout(title: "Best month", note: best.map { d.monthName($0.key) } ?? "No lessons yet", value: best.map { Derived.moneyParts(d.money($0.amount)) } ?? [.init(text: "—")])
        }
    }
}

/// Tutoring earnings per month for the last 24 months.
struct EarningsBars: View {
    @Environment(Store.self) private var store

    var body: some View {
        let d = store.d
        let bars = d.historyBars
        MonthBars(caption: "Earned per month, \(d.money(bars.map(\.amount).reduce(0, +))) in all",
                  bars: bars.map { .init(key: $0.key, amount: $0.amount, detail: Derived.plural($0.lessons, "lesson")) })
    }
}

/// An amount per month for the last 24 months; this month in the deep tone (History and Finance).
struct MonthBars: View {
    struct Bar: Identifiable {
        let key: String
        let amount: Double
        /// Read out by VoiceOver after the amount.
        let detail: String
        var id: String { key }
    }

    @Environment(Store.self) private var store
    let caption: String
    let bars: [Bar]

    var body: some View {
        let d = store.d
        let top = max(bars.map(\.amount).max() ?? 0, 1)
        ColumnChart(title: "Last \(Derived.historyMonths) months", caption: caption, columns: bars.map { bar in
            .init(id: bar.id, share: bar.amount / top, value: bar.amount > 0 ? Parse.number(bar.amount.rounded()) : " ",
                  name: d.monthName(bar.key, pattern: "LLLLL"),
                  // The year under each January, and under the first bar.
                  under: bar.key.hasSuffix("-01") || bar.id == bars.first?.id ? String(bar.key.prefix(4)) : nil,
                  current: bar.key == d.currentMonth, spoken: "\(d.monthName(bar.key)): \(d.money(bar.amount)), \(bar.detail)")
        })
    }
}

/// Each year: lessons, hours, students, euros and the change on the year before.
struct YearTotals: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        let years = d.earningsByYear
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "By year", subtitle: store.importStatus ?? "From the Classes note")
            if years.isEmpty { EmptyState(line: "No lessons yet.") }
            ForEach(Array(years.enumerated()), id: \.element.id) { index, year in
                let partial = year.key == d.currentYear
                // No change for this year (not over) or against the first year (it started mid-year).
                let change = partial || index + 2 >= years.count ? nil : Derived.change(year.amount, from: years[index + 1].amount)
                ListRow(leading: .plain, title: partial ? "\(year.key) so far" : year.key,
                        subtitle: "\(Derived.plural(year.lessons, "lesson")), \(Derived.hoursText(year.hours)), \(Derived.plural(year.students.count, "student"))") { _ in
                    if let change { Text(verbatim: change).style(\.small, \.inkMuted) }
                    FigureText(parts: Derived.moneyParts(d.money(year.amount)), style: \.rowFigure)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Each student's total, highest first, former students included.
struct StudentTotals: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var expanded = false

    var body: some View {
        let d = store.d
        let rows = d.earningsByStudent
        let current = rows.filter(\.current).count
        let shown = expanded ? rows.count : min(rows.count, t.listRows - 1)
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "By student", subtitle: "\(current) current, \(rows.count - current) former")
            if rows.isEmpty { EmptyState(line: "No lessons yet.") }
            ForEach(rows.prefix(shown)) { student in
                ListRow(leading: .initials(student.initials, student.current ? .caution : .neutral), title: student.name,
                        subtitle: "\(d.monthName(student.first, pattern: "MMM yyyy")) – \(d.monthName(student.last, pattern: "MMM yyyy")), \(Derived.plural(student.total.lessons, "lesson"))") { _ in
                    if student.current { Chip(text: "Current", accent: .caution) }
                    Text(verbatim: d.money(student.total.amount)).style(\.bodyStrong, \.ink)
                }
            }
            if rows.count > shown {
                MoreLine(phrases: [.init(text: "+ "), .init(text: String(rows.count - shown), strong: true), .init(text: " more students")]) { expanded = true }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
