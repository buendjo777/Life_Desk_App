import SwiftUI

/// The month calendar: Monday first, ISO week numbers, today in a focus circle, dots for events and deadlines.
struct MonthCalendar: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    /// Months away from the current month.
    @State private var offset = 0

    private static let weekdays = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    var body: some View {
        let d = store.d
        let month = d.cal.add(months: offset, to: d.cal.monthStart(d.now))
        VStack(spacing: t.sp12) {
            HStack(spacing: t.sp4) {
                Button {
                    offset = 0
                    store.selectedDay = nil
                } label: {
                    Text(verbatim: d.cal.format(month, "MMMM yyyy"))
                        .style(\.section, \.ink)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Back to today")
                Spacer()
                arrow("chevron.left", label: "Previous month") { offset -= 1 }
                arrow("chevron.right", label: "Next month") { offset += 1 }
            }
            VStack(spacing: t.sp2) {
                HStack(spacing: 0) {
                    ForEach(Self.weekdays, id: \.self) { name in
                        Text(verbatim: name).style(\.micro, \.inkMuted).frame(maxWidth: .infinity)
                    }
                    Color.clear.frame(width: t.weekColumn, height: t.hairline)
                }
                .frame(height: t.sp24)
                ForEach(d.monthGrid(for: month)) { week in
                    HStack(spacing: 0) {
                        ForEach(week.days) { cell in
                            dayCell(cell, d)
                        }
                        Text(verbatim: "W\(week.number)")
                            .style(\.micro, week.isCurrent ? \.ink : \.inkMuted)
                            .fixedSize()
                            .padding(.horizontal, t.sp4 + t.sp2 + t.hairline)
                            .padding(.vertical, t.sp2 + t.hairline)
                            .background(week.isCurrent ? t.surface : .clear, in: Capsule())
                            .frame(width: t.weekColumn)
                    }
                }
            }
        }
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: t.symbolSmall, weight: .semibold))
                .foregroundStyle(t.inkMuted)
                .frame(width: t.sp24, height: t.sp24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dayCell(_ cell: Derived.DayCell, _ d: Derived) -> some View {
        let selected = store.selectedDay.map { d.cal.isSameDay($0, cell.date) } == true && !cell.isToday
        return Button {
            store.selectedDay = cell.isToday ? nil : cell.date
        } label: {
            Text(verbatim: String(cell.day))
                .style(cell.isToday ? \.bodyStrong : \.nav, cell.isToday ? \.onFocus : cell.isWeekend ? \.inkMuted : \.ink)
                .frame(width: t.calendarToday, height: t.calendarToday)
                .background(cell.isToday ? t.focus : selected ? t.surface : .clear, in: Circle())
                .frame(maxWidth: .infinity)
                .frame(height: t.calendarCell)
                .overlay(alignment: .bottom) {
                    if let dot = cell.dot, cell.inMonth {
                        Circle().fill(t.fill(dot)).frame(width: t.calendarDot, height: t.calendarDot).offset(y: t.sp2)
                    }
                }
                .opacity(cell.inMonth ? 1 : t.outOfMonthOpacity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(d.cal.format(cell.date, "EEEE d MMMM") + (cell.dot == nil ? "" : ", has events"))
    }
}

/// Needs confirmation: proposed ticks and events. Nothing changes until Jose clicks.
struct ConfirmCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var index = 0
    /// "Added to your calendar", for a moment after a click.
    @State private var done: String?

    var body: some View {
        let pending = store.d.toConfirm
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if let done {
                    Label(done, systemImage: "checkmark.circle.fill").font(t.label.font).foregroundStyle(t.good).transition(.opacity)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                        Text(verbatim: "Needs confirmation").style(\.section, \.ink)
                        if !pending.isEmpty { Text(verbatim: String(pending.count)).style(\.small, \.inkMuted) }
                    }
                    .transition(.opacity)
                }
                Spacer()
                if pending.count > 1 {
                    Button {
                        index += 1
                    } label: {
                        Text(verbatim: "\(pending.count - 1) more").style(\.chip, \.inkMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next proposal")
                }
                if store.lastDecided != nil {
                    Button {
                        store.reopenLast()
                    } label: {
                        Text(verbatim: "Undo").style(\.chip, \.ink)
                    }
                    .buttonStyle(.plain)
                    .help("Take the last click back")
                }
            }
            if pending.isEmpty {
                Text(verbatim: "Nothing to confirm.").style(\.body, \.inkMuted).padding(.top, t.sp8)
            } else {
                ProposalView(row: pending[index % pending.count]) { done = $0 }
            }
        }
        .deskAnimation(done)
        .task(id: done) {
            guard done != nil else { return }
            try? await Task.sleep(for: .seconds(t.doneStays))
            if !Task.isCancelled { done = nil }
        }
        .padding(.horizontal, t.sp16)
        .padding(.vertical, t.sp12 + t.sp2 + t.hairline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedPanel()
    }
}

/// One proposal: what it would do, the email line behind it (verbatim), and the two buttons.
struct ProposalView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let row: SnapshotRow
    var accepted: (String) -> Void = { _ in }

    var body: some View {
        let d = store.d
        let isEvent = row.action == "add_event"
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: row.event?.title ?? row.title)
                .style(\.bodyStrong, \.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, t.sp8)
            Text(verbatim: meta(d))
                .style(\.small, \.inkMuted)
                .padding(.top, t.sp2)
            if let evidence = row.evidence {
                // Untrusted email text: verbatim only.
                Text(verbatim: "“\(evidence)”")
                    .style(\.small, \.inkMuted)
                    .lineSpacing(t.sp2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, t.sp8)
            }
            HStack(spacing: t.sp8) {
                Button(isEvent ? "Add to calendar" : "Confirm tick") {
                    store.accept(row)
                    // Only when it worked: a failure leaves the proposal and shows the banner.
                    if store.lastDecided == row.id { accepted(isEvent ? "Added to your calendar" : "Ticked") }
                }
                    .buttonStyle(.deskPrimary)
                Button("Dismiss") { store.dismiss(row) }
                    .buttonStyle(.deskSecondary)
            }
            .padding(.top, t.sp12)
        }
    }

    private func meta(_ d: Derived) -> String {
        var parts: [String] = []
        if let event = row.event {
            parts.append(d.cal.weekdayDay(event.start.date))
            parts.append(event.allDay == true ? "All day" : d.timeRange(event.start.date, event.end.date))
        } else if let detail = row.detail {
            parts.append(detail)
        }
        if row.gmailThread != nil { parts.append("found in Gmail") }
        return parts.joined(separator: ", ")
    }
}

/// The day's timeline: a time column, the events, past ones faded, and a line for now.
struct DayTimeline: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    /// The calendar shown; `nil` means all.
    @State private var filter: String?
    @State private var showFilter = false

    var body: some View {
        let d = store.d
        let day = store.selectedDay ?? d.today
        let isToday = d.cal.isSameDay(day, d.today)
        let all = d.events(on: day)
        let events = all.filter { filter == nil || $0.calendar == filter }
        let nowIndex = isToday ? d.nowIndex(in: events) : nil
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: d.cal.format(day, "EEEE d MMMM")) { filterButton(d.calendars(on: day)) }
            if events.isEmpty, let filter, !all.isEmpty {
                EmptyState(line: "Nothing from \(filter) this day.", hint: "\(Derived.plural(all.count, "event")) in other calendars.")
            } else if events.isEmpty {
                EmptyState(line: "Nothing in the calendar.", hint: store.mode == .demo ? d.data.hint(VaultData.eventsFile) : store.calendarHint)
            }
            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                if index == nowIndex { NowLine(time: d.cal.time(d.now)) }
                EventRow(event: event, day: day, past: isToday && event.end <= d.now)
            }
            if nowIndex == events.count, !events.isEmpty { NowLine(time: d.cal.time(d.now)) }
        }
    }

    private func filterButton(_ calendars: [String]) -> some View {
        Button {
            showFilter.toggle()
        } label: {
            HStack(spacing: t.sp4) {
                Text(verbatim: filter ?? "All calendars").style(\.small, \.inkMuted)
                Image(systemName: "chevron.down").font(.system(size: t.symbolSmall - t.sp2, weight: .semibold)).foregroundStyle(t.inkMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Filter by calendar, showing \(filter ?? "all")"))
        .popover(isPresented: $showFilter, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: t.sp4) {
                ForEach([String?.none] + calendars.map(Optional.some), id: \.self) { name in
                    Button(name ?? "All") {
                        filter = name
                        showFilter = false
                    }
                    .buttonStyle(.deskSecondary)
                }
            }
            .padding(t.sp12)
            .environment(\.theme, t)
        }
    }
}

/// An event of the day. Its arc on the gauge and the row light up together.
struct EventRow: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let event: CalEvent
    /// The day on screen: an event may have begun before it.
    let day: Date
    var past = false

    var body: some View {
        let d = store.d
        let lit = store.pointed == event.id
        HStack(alignment: .firstTextBaseline, spacing: t.sp12) {
            Text(verbatim: d.startText(event, on: day))
                .style(\.smallStrong, \.inkMuted).monospacedDigit()
                .frame(width: t.timeColumn, alignment: .leading)
            VStack(alignment: .leading, spacing: t.sp2) {
                Text(verbatim: d.displayTitle(event)).style(\.rowTitle, \.ink).lineLimit(1)
                Text(verbatim: d.eventSubtitle(event)).style(\.small, \.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .opacity(past && !lit ? t.pastOpacity : 1)
        .frame(height: t.eventCard)
        .background { RowPlate(hovering: lit) }
        .contentShape(Rectangle())
        .onHover { store.point(event.id, $0) }
        .deskAnimation(lit)
        .accessibilityElement(children: .combine)
    }
}

/// Now, in the list of the day: the time and a line in the needle's colour.
struct NowLine: View {
    @Environment(\.theme) private var t
    let time: String

    var body: some View {
        HStack(spacing: t.sp12) {
            Text(verbatim: time).style(\.smallStrong, \.focus).monospacedDigit().fixedSize().frame(width: t.timeColumn, alignment: .leading)
            Capsule().fill(t.focus).frame(height: t.stroke)
        }
        .frame(height: t.sp20)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "Now, \(time)"))
    }
}
