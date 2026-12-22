import SwiftUI

/// A category's chip: tap it to put every payment with this name in another category.
struct CategoryMenu: View {
    @Environment(Store.self) private var store
    let name: String
    let category: SpendCategory

    var body: some View {
        StatusMenu(label: category.title, accent: .neutral, words: SpendCategory.allCases.map(\.title), editable: true) { title in
            if let chosen = SpendCategory.allCases.first(where: { $0.title == title }) { store.setCategory(name, chosen) }
        }
        .help(Text(verbatim: "Change the category of every payment to \(name)"))
    }
}

/// A small label and figure inside a card.
private struct MiniFigure: View {
    @Environment(\.theme) private var t
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp2) {
            Text(verbatim: label).style(\.small, \.inkMuted).lineLimit(1)
            Text(verbatim: value).style(\.cardTitle, \.ink).lineLimit(1).minimumScaleFactor(t.tightScale)
        }
        .padding(t.sp12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusRow))
    }
}

/// A thin bar with a fill, and an optional marker for where it should be by today.
private struct ShareBar: View {
    @Environment(\.theme) private var t
    let share: Double
    let color: Color
    var marker: Double?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(t.line)
                Capsule().fill(color).frame(width: max(t.sp4, proxy.size.width * min(1, max(0, share))))
                if let marker {
                    Rectangle().fill(t.ink).frame(width: t.sp2, height: t.sp16).offset(x: proxy.size.width * min(1, marker) - t.sp2 / 2)
                }
            }
        }
        .frame(height: t.sp8)
    }
}

// MARK: 1. Categories

/// Where the money goes, by category, against a usual month. A row opens to show its places.
struct CategoryCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var period = Derived.SpendPeriod.thisMonth
    @State private var open: SpendCategory?

    var body: some View {
        let d = store.d
        let rows = d.categorySpend(period)
        let total = rows.map(\.spent).reduce(0, +)
        let top = max(rows.first?.spent ?? 1, 1)
        SurfaceCard {
            VStack(alignment: .leading, spacing: t.sp12) {
                HStack {
                    Text(verbatim: "By category").style(\.cardTitle, \.ink)
                    Spacer()
                    CountedTabs(items: Derived.SpendPeriod.allCases.map { .init(id: $0, title: $0.title) }, selection: $period)
                }
                if rows.isEmpty { EmptyState(line: "No spending in this period.") }
                HStack(alignment: .top, spacing: t.sp20) {
                    Donut(slices: rows.map { (t.hue($0.category.hue), $0.spent) }, caption: period.title, value: d.money(total.rounded()))
                        .frame(width: t.chartHeight + t.sp24, height: t.chartHeight + t.sp24)
                    VStack(spacing: t.sp4) {
                        ForEach(rows) { row in
                            categoryRow(row, top: top, d: d)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func categoryRow(_ row: Derived.CategorySpend, top: Double, d: Derived) -> some View {
        let color = t.hue(row.category.hue)
        let change = d.change(row, period)
        VStack(spacing: t.sp4) {
            Button {
                open = open == row.category ? nil : row.category
            } label: {
                HStack(spacing: t.sp10) {
                    Badge(content: .symbol(row.category.symbol), small: true, hue: color)
                    Text(verbatim: row.category.title).style(\.rowTitle, \.ink).frame(width: t.financeLabel, alignment: .leading)
                    ShareBar(share: row.spent / top, color: color)
                    Text(verbatim: d.money(row.spent.rounded())).style(\.bodyStrong, \.ink).frame(width: t.financeAmount, alignment: .trailing)
                    if let change, abs(change) >= 0.05 {
                        Chip(text: change >= 1 ? "\(Parse.number(((change + 1) * 10).rounded() / 10))×" : (change > 0 ? "+" : "−") + "\(Int(abs(change * 100).rounded()))%", accent: change > 0.15 ? .alert : change < -0.15 ? .good : .neutral)
                            .frame(width: t.financeChange, alignment: .trailing)
                    } else {
                        // Nothing to compare with: new this month, or the bank history is still too short to say.
                        Text(verbatim: change != nil ? "usual" : d.fullMonths.isEmpty ? "" : "new")
                            .style(\.small, \.inkMuted).frame(width: t.financeChange, alignment: .trailing)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "\(row.category.title): \(d.money(row.spent)). Show its places"))
            if open == row.category {
                ForEach(d.places(in: row.category, period).prefix(5)) { place in
                    HStack {
                        Text(verbatim: place.key).style(\.small, \.ink).lineLimit(1)
                        Spacer()
                        Text(verbatim: "\(Derived.plural(place.payments, "payment")) · \(d.money(place.spent))").style(\.small, \.inkMuted)
                    }
                    .padding(.leading, t.sp32)
                }
            }
        }
    }
}

/// A ring of coloured slices with a figure in the middle.
private struct Donut: View {
    @Environment(\.theme) private var t
    let slices: [(Color, Double)]
    let caption: String
    let value: String

    var body: some View {
        let total = max(slices.map(\.1).reduce(0, +), 1)
        ZStack {
            Circle().stroke(t.line, lineWidth: t.sp20)
            ForEach(Array(slices.enumerated()), id: \.offset) { index, slice in
                let start = slices.prefix(index).map(\.1).reduce(0, +) / total
                Circle()
                    .trim(from: start, to: start + slice.1 / total)
                    .stroke(slice.0, style: StrokeStyle(lineWidth: t.sp20, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: t.sp2) {
                Text(verbatim: caption).style(\.small, \.inkMuted)
                Text(verbatim: value).style(\.cardTitle, \.ink).lineLimit(1).minimumScaleFactor(t.tightScale)
            }
            .padding(t.sp24)
        }
        .padding(t.sp10)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "\(caption): \(value)"))
    }
}

// MARK: 6. Insights

/// What changed, in short sentences.
struct InsightGrid: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let items = store.d.insights
        VStack(alignment: .leading, spacing: t.sp8) {
            SectionHeader(title: "Insights", subtitle: "What stands out") { EmptyView() }
            if items.isEmpty { EmptyState(line: "Not enough history yet.") }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: t.sp12), GridItem(.flexible())], spacing: t.sp12) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: t.sp6) {
                        HStack(spacing: t.sp8) {
                            Badge(content: .symbol(item.symbol), small: true, hue: t.hue(item.hue))
                            Text(verbatim: item.title).style(\.rowTitle, \.ink).lineLimit(1).minimumScaleFactor(t.tightScale)
                        }
                        Text(verbatim: item.detail).style(\.small, \.inkMuted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(t.sp12)
                    .frame(maxWidth: .infinity, minHeight: t.insightHeight, alignment: .topLeading)
                    .glass()
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: 4. Fixed costs

/// Rent, gym, phone and subscriptions, found by themselves, with the next charge.
struct FixedCosts: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        let items = d.fixedCosts
        VStack(alignment: .leading, spacing: t.sp8) {
            SectionHeader(title: "Fixed costs", subtitle: "Every month") { EmptyView() }
            HStack(spacing: t.sp8) {
                MiniFigure(label: "Each month", value: d.money(d.fixedTotal.rounded()))
                MiniFigure(label: "Of a usual month", value: d.usualSpending.map { "\(Int((d.fixedTotal / max($0, 1) * 100).rounded()))%" } ?? "—")
            }
            if items.isEmpty { EmptyState(line: "No monthly charges found yet.") }
            ForEach(items) { item in
                ListRow(leading: .hue(item.category.symbol, t.hue(item.category.hue)), title: item.name,
                        subtitle: "The \(Self.ordinal(item.day))" + (item.next.map { " · next \(d.cal.format($0, "d MMM"))" } ?? "")) { _ in
                    Text(verbatim: d.money(item.amount)).style(\.bodyStrong, \.ink)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    static func ordinal(_ day: Int) -> String {
        let suffix = (11...13).contains(day % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][day % 10] ?? "th"
        return "\(day)\(suffix)"
    }
}

// MARK: 5. Budgets

/// A monthly limit per category. The marker shows where spending should be by today.
struct Budgets: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        let pace = d.monthPace
        VStack(alignment: .leading, spacing: t.sp8) {
            SectionHeader(title: "Budgets", subtitle: "Marker: today") { EmptyView() }
            if d.budgets.isEmpty { EmptyState(line: "No usual months yet.") }
            ForEach(d.budgets) { budget in
                let due = budget.due(pace: pace)
                let status: (String, Accent) = budget.share > 1 ? ("Over", .alert) : budget.share > due + 0.15 ? ("Ahead", .caution) : ("On track", .good)
                VStack(alignment: .leading, spacing: t.sp6) {
                    HStack(spacing: t.sp8) {
                        Badge(content: .symbol(budget.category.symbol), small: true, hue: t.hue(budget.category.hue))
                        Text(verbatim: budget.category.title).style(\.rowTitle, \.ink)
                        Spacer()
                        Text(verbatim: d.money(budget.spent.rounded())).style(\.bodyStrong, \.ink)
                        limitMenu(budget, d: d)
                        Chip(text: status.0, accent: status.1)
                    }
                    ShareBar(share: budget.share, color: t.hue(budget.category.hue), marker: due)
                }
                .padding(.vertical, t.sp4)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private func limitMenu(_ budget: Derived.Budget, d: Derived) -> some View {
        let label = "of \(d.money(budget.limit))\(budget.isSet ? "" : " usual")"
        if store.isSnapshot {
            Text(verbatim: label).style(\.small, \.inkMuted)
        } else {
            Menu {
                ForEach(d.budgetChoices(budget), id: \.self) { amount in
                    Button(d.money(amount)) { store.setBudget(budget.category, amount) }
                }
                if budget.isSet {
                    Divider()
                    Button("No limit: use a usual month") { store.setBudget(budget.category, nil) }
                }
            } label: {
                Text(verbatim: label).style(\.small, \.inkMuted)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text(verbatim: "Set a monthly limit for \(budget.category.title)"))
        }
    }
}

// MARK: 3. Calendar

/// Each day coloured by what it cost; a day opens its payments.
struct SpendingCalendar: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var back = 0
    @State private var picked: Int?

    var body: some View {
        let d = store.d
        let month = d.lastMonths.dropLast(back).last ?? d.currentMonth
        let days = d.days(of: month)
        let top = max(days.values.map(\.total).max() ?? 1, 1)
        let first = Parse.day(month + "-01", d.cal) ?? d.today
        let count = d.cal.calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (d.cal.calendar.component(.weekday, from: first) + 5) % 7
        let isNow = month == d.currentMonth
        let day = picked ?? (isNow ? d.cal.calendar.component(.day, from: d.today) : days.keys.max()) ?? 1
        SurfaceCard {
            HStack(alignment: .top, spacing: t.sp20) {
                VStack(alignment: .leading, spacing: t.sp8) {
                    HStack {
                        Text(verbatim: d.monthName(month)).style(\.cardTitle, \.ink)
                        Spacer()
                        IconButton(symbol: "chevron.left", label: "Month before") { back = min(back + 1, Derived.historyMonths - 1); picked = nil }
                        IconButton(symbol: "chevron.right", label: "Month after") { back = max(back - 1, 0); picked = nil }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: t.sp4), count: 7), spacing: t.sp4) {
                        // One run of cells with unique ids: weekday letters, blanks before the 1st, then the days.
                        ForEach(0..<(7 + lead + count), id: \.self) { cell in
                            if cell < 7 {
                                Text(verbatim: ["M", "T", "W", "T", "F", "S", "S"][cell]).style(\.micro, \.inkMuted)
                            } else if cell < 7 + lead {
                                Color.clear.frame(height: t.dayCell)
                            } else {
                                dayCell(cell - 6 - lead, month: month, spent: days[cell - 6 - lead]?.total ?? 0, top: top, selected: cell - 6 - lead == day, d: d)
                            }
                        }
                    }
                }
                dayDetail(month: month, day: day, entry: days[day], d: d)
                    .frame(width: TabLayout.rowWidth * 0.34)
            }
        }
    }

    private func dayCell(_ number: Int, month: String, spent: Double, top: Double, selected: Bool, d: Derived) -> some View {
        let heat = spent > 0 ? 0.15 + 0.85 * spent / top : 0
        return Button { picked = number } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: String(number)).style(\.micro, heat > 0.6 ? \.onFocus : \.inkMuted)
                Text(verbatim: spent > 0 ? Parse.number(spent.rounded()) : " ").style(\.smallStrong, heat > 0.6 ? \.onFocus : \.ink)
            }
            .padding(.horizontal, t.sp6)
            .frame(maxWidth: .infinity, minHeight: t.dayCell, alignment: .leading)
            .background(spent > 0 ? t.focus.opacity(heat) : t.surface, in: RoundedRectangle(cornerRadius: t.radiusSmall))
            .overlay(RoundedRectangle(cornerRadius: t.radiusSmall).strokeBorder(selected ? t.ink : .clear, lineWidth: t.hairline * 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(number) \(d.monthName(month)): \(d.money(spent))"))
    }

    @ViewBuilder private func dayDetail(month: String, day: Int, entry: (total: Double, items: [Transaction])?, d: Derived) -> some View {
        let date = Parse.day(month + "-" + (day < 10 ? "0" : "") + String(day), d.cal)
        VStack(alignment: .leading, spacing: t.sp6) {
            Text(verbatim: date.map { d.cal.format($0, "EEEE d MMMM") } ?? "").style(\.small, \.inkMuted)
            Text(verbatim: d.money((entry?.total ?? 0).rounded())).style(\.figure, \.ink)
            if let entry {
                ForEach(entry.items) { item in
                    HStack(spacing: t.sp8) {
                        Badge(content: .symbol(item.category.symbol), small: true, hue: t.hue(item.category.hue))
                        Text(verbatim: item.name).style(\.small, \.ink).lineLimit(1)
                        Spacer()
                        Text(verbatim: d.money(-item.amount)).style(\.smallStrong, \.ink)
                    }
                }
            } else {
                Text(verbatim: "Nothing spent.").style(\.small, \.inkMuted)
            }
            Spacer(minLength: t.sp8)
            if let share = d.weekendShare {
                Text(verbatim: "Weekends: \(Int((share * 100).rounded()))% of the last 90 days").style(\.small, \.inkMuted)
            }
        }
    }
}

// MARK: 2. Trips

/// Trips from his calendar, with what he spent on each.
struct TripsCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var expanded = false
    @State private var open: String?

    var body: some View {
        let d = store.d
        let trips = d.trips
        let year = d.tripsThisYear
        let next = trips.last { $0.upcoming }
        let shown = expanded ? trips : Array(trips.prefix(3))
        VStack(alignment: .leading, spacing: t.sp8) {
            SectionHeader(title: "Trips", subtitle: "From your calendar") { EmptyView() }
            HStack(spacing: t.sp8) {
                MiniFigure(label: "Trips this year", value: String(year.count))
                MiniFigure(label: "Days away", value: String(year.days))
                MiniFigure(label: "Spent away", value: d.money(year.spent.rounded()))
                MiniFigure(label: "Next trip", value: next.map { d.cal.format($0.start, "d MMM") } ?? "None planned")
            }
            if trips.isEmpty {
                EmptyState(line: "No trips in your calendar yet.", hint: "Add each trip as an all-day event, two days or more, in an iCloud calendar.")
            }
            ForEach(shown) { trip in
                tripRow(trip, d: d)
            }
            if !expanded && trips.count > shown.count {
                MoreLine(phrases: [.init(text: "+ "), .init(text: String(trips.count - shown.count), strong: true), .init(text: " earlier trips")]) { expanded = true }
            }
        }
    }

    /// A trip; clicked, it opens to every payment counted towards it.
    @ViewBuilder private func tripRow(_ trip: Derived.Trip, d: Derived) -> some View {
        let dates = d.cal.format(trip.start, "d MMM") + (trip.end == trip.start ? "" : " – " + d.cal.format(trip.end, "d MMM yyyy"))
        let isOpen = open == trip.id
        let paid = !trip.booked.isEmpty || !trip.during.isEmpty
        VStack(alignment: .leading, spacing: t.sp8) {
            Button {
                open = isOpen ? nil : trip.id
            } label: {
                HStack(spacing: t.sp12) {
                    Badge(content: .symbol("airplane"), hue: t.hue(SpendCategory.travel.hue))
                    VStack(alignment: .leading, spacing: t.sp4) {
                        Text(verbatim: "\(trip.title) · \(dates)").style(\.rowTitle, \.ink).lineLimit(1)
                        HStack(spacing: t.sp6) {
                            if trip.upcoming { Chip(text: "Upcoming") } else if trip.ongoing { Chip(text: "Now") }
                            Chip(text: trip.days == 1 ? "1 day" : "\(trip.days) days")
                            ForEach(trip.categories.prefix(3), id: \.0) { part in
                                Chip(text: "\(part.0.title) \(Int((part.1 / max(trip.total, 1) * 100).rounded()))%")
                            }
                        }
                    }
                    Spacer()
                    if paid { Text(verbatim: d.money(trip.total.rounded())).style(\.cardTitle, \.ink) }
                    if paid { Image(systemName: isOpen ? "chevron.up" : "chevron.down").style(\.small, \.inkMuted) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Nothing to open: the row stays at full strength, it just does not react.
            .allowsHitTesting(paid)
            .accessibilityLabel(Text(verbatim: "\(trip.title), \(dates): \(d.money(trip.total)). \(isOpen ? "Hide" : "Show") its payments"))
            if isOpen {
                if !trip.booked.isEmpty { paymentList("Booked before", trip.booked, d: d) }
                if !trip.during.isEmpty { paymentList(trip.ongoing ? "Away so far" : "While away", trip.during, d: d) }
            }
        }
        .padding(t.sp12)
        .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusRow))
    }

    @ViewBuilder private func paymentList(_ title: String, _ items: [Transaction], d: Derived) -> some View {
        VStack(alignment: .leading, spacing: t.sp4) {
            HStack {
                Text(verbatim: title).style(\.label, \.inkMuted)
                Spacer()
                Text(verbatim: d.money(-items.map(\.amount).reduce(0, +))).style(\.smallStrong, \.inkMuted)
            }
            ForEach(items) { item in
                HStack(spacing: t.sp8) {
                    Badge(content: .symbol(item.category.symbol), small: true, hue: t.hue(item.category.hue))
                    Text(verbatim: item.name).style(\.small, \.ink).lineLimit(1)
                    Spacer()
                    Text(verbatim: Parse.day(item.date, d.cal).map { d.cal.format($0, "d MMM") } ?? item.date).style(\.small, \.inkMuted)
                    Text(verbatim: d.money(-item.amount)).style(\.smallStrong, \.ink).frame(width: t.financeAmount, alignment: .trailing)
                }
            }
        }
        .padding(.leading, t.sp32 + t.sp12)
        .padding(.top, t.sp4)
    }
}
