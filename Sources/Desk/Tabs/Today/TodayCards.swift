import SwiftUI

/// The nearest three deadlines.
struct DeadlinesCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.listGap) {
            if d.deadlines.isEmpty { EmptyState(line: d.data.hint(VaultData.snapshotFile) ?? "No upcoming deadlines.") }
            ForEach(d.distinctDeadlines.prefix(3)) { deadline in
                Readout(title: deadline.title, note: d.cal.weekdayDay(deadline.date),
                        value: [.init(text: String(deadline.daysLeft)), .init(text: deadline.daysLeft == 1 ? "day" : "days", unit: true)])
            }
        }
    }
}

/// Health (good): sessions and time this week, and the last workout.
struct HealthCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        let week = d.weekActivities
        let (hours, minutes) = Derived.hoursMinutes(week.map(\.durationS).reduce(0, +))
        StatCard(title: "Health", subtitle: "This week", accent: .good) {
            FigureRow(spacing: t.sp24) {
                Figure(String(week.count), caption: "Sessions")
                Figure(parts: [.init(text: String(hours)), .init(text: "h", unit: true), .init(text: String(format: " %02d", minutes))], caption: "Time")
                if let last = d.lastActivity {
                    let when = d.cal.isSameDay(last.date.date, d.now) ? "Today's" : "Last"
                    if let metres = last.distanceM {
                        Figure(Derived.kilometres(metres), unit: "km", caption: "\(when) \(last.type.lowercased())")
                    } else {
                        Figure(String(last.durationS / 60), unit: "min", caption: "\(when) \(last.type.lowercased())")
                    }
                }
            }
        }
    }
}

/// A row of figures at its design spacing, closing up when the window is too narrow for it, so no caption is cut.
struct FigureRow<Content: View>: View {
    @Environment(\.theme) private var t
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: spacing) { content }
            HStack(alignment: .top, spacing: t.sp12) { content }
        }
    }
}
