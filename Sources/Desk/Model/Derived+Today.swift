import Foundation

/// Values behind the Today tab's cards, calendar, timeline and search.
extension Derived {
    /// Deadlines with one entry per name and day: two uni files sharing one application window
    /// (ETH's BME and ITET) show once on the Deadlines card and in the summary.
    var distinctDeadlines: [Deadline] {
        var seen = Set<String>()
        return deadlines.filter { seen.insert("\($0.short)|\(cal.isoDay($0.date))").inserted }
    }

    // MARK: Day strip, 07:00–22:00

    static let stripStart = 7.0
    static let stripEnd = 22.0
    static let stripTicks = [7, 10, 13, 16, 19, 22]

    struct StripBlock: Identifiable {
        let id: String
        /// 0…1 along the strip.
        let start: Double
        let end: Double
    }

    static func stripFraction(_ hours: Double) -> Double {
        min(1, max(0, (hours - stripStart) / (stripEnd - stripStart)))
    }

    /// The timed events of a day as parts of the strip.
    func stripBlocks(on day: Date) -> [StripBlock] {
        let first = cal.startOfDay(day), last = cal.add(days: 1, to: first)
        return events(on: day).filter { !$0.allDay }.compactMap { event in
            // An event may begin the day before or end the day after: only this day's part is drawn.
            let start = event.start <= first ? 0 : Self.stripFraction(cal.hours(event.start))
            let end = event.end >= last ? 1 : Self.stripFraction(cal.hours(event.end))
            guard end > start else { return nil }
            return StripBlock(id: event.id, start: start, end: end)
        }
    }

    // MARK: Inbox

    var lastRun: Run? { data.runs.last }

    // MARK: Health (this week)

    func activities(inWeekOf date: Date) -> [Activity] {
        let start = cal.weekStart(date)
        let end = cal.add(days: 7, to: start)
        return data.activities.filter { $0.date.date >= start && $0.date.date < end }
    }

    var weekActivities: [Activity] { activities(inWeekOf: now) }
    var lastActivity: Activity? { data.activities.max { $0.date.date < $1.date.date } }

    /// 9430 s → (2, 37).
    static func hoursMinutes(_ seconds: Int) -> (hours: Int, minutes: Int) {
        let minutes = Int((Double(seconds) / 60).rounded())
        return (minutes / 60, minutes % 60)
    }

    /// Health has something to show: activities or nights. Without them its tab and card are hidden.
    var hasHealthData: Bool { !data.activities.isEmpty || !data.body.isEmpty }

    /// Whether a section is shown, by its id: Health's card waits for its data, the exam's blocks for an exam that is ahead
    /// and the quant plan's for something to say.
    func shows(_ sectionID: String) -> Bool {
        switch sectionID {
        case SectionID.todayHealth: hasHealthData
        case "study.gauge": true
        case SectionID.finishedExam: study != nil && examDone
        case let id where id.hasPrefix("study."): examLeads
        case SectionID.quantWeek: quant?.weeks.isEmpty == false || !quantProblems.isEmpty
        case "quant.dates": !quantDates.isEmpty
        case "quant.road": !quantRoad.isEmpty
        case "quant.progress": !quantBars.isEmpty
        case "quant.projects": quant?.projects.isEmpty == false
        case "quant.firms": quant?.firms.isEmpty == false
        case "quant.know": !quantSubjects.isEmpty
        case "quant.tests": quant?.tests.isEmpty == false
        case "quant.offers": quant?.offers.isEmpty == false
        case "quant.notes": !quantNotes.isEmpty
        default: true
        }
    }

    static func durationText(_ seconds: Int) -> String {
        let (hours, minutes) = hoursMinutes(seconds)
        return hours > 0 ? "\(hours) h \(String(format: "%02d", minutes))" : "\(minutes) min"
    }

    static func kilometres(_ metres: Double) -> String {
        String(format: "%.1f", metres / 1000)
    }

    // MARK: Month calendar

    struct DayCell: Identifiable {
        let date: Date
        let day: Int
        let inMonth: Bool
        let isToday: Bool
        let isWeekend: Bool
        /// Ochre: a deadline. Rust: a proposed event. Steel: a calendar event.
        let dot: Accent?
        var id: Date { date }
    }

    struct WeekRow: Identifiable {
        let number: Int
        let isCurrent: Bool
        let days: [DayCell]
        var id: Date { days[0].date }
    }

    /// Six Monday-first weeks covering `month`, with ISO week numbers.
    func monthGrid(for month: Date) -> [WeekRow] {
        let monthStart = cal.monthStart(month)
        let first = cal.weekStart(monthStart)
        let deadlineDays = Set(deadlines.map { cal.startOfDay($0.date) })
        let proposalDays = Set(toConfirm.compactMap { $0.event.map { cal.startOfDay($0.start.date) } })
        let last = cal.add(days: 42, to: first)
        var eventDays = Set<Date>()
        for event in data.events where !isTutoring(event) && event.start < last && event.end >= first {
            // Every day it touches, not only the first.
            var day = cal.startOfDay(max(event.start, first))
            repeat {
                eventDays.insert(day)
                day = cal.add(days: 1, to: day)
            } while day < min(event.end, last)
        }
        return (0..<6).map { week in
            let days = (0..<7).map { offset -> DayCell in
                let date = cal.add(days: week * 7 + offset, to: first)
                let isToday = cal.isSameDay(date, today)
                let dot: Accent? = isToday ? nil : deadlineDays.contains(date) ? .caution : proposalDays.contains(date) ? .deep : eventDays.contains(date) ? .info : nil
                return DayCell(date: date, day: cal.day(date), inMonth: cal.isSameDay(cal.monthStart(date), monthStart),
                               isToday: isToday, isWeekend: offset >= 5, dot: dot)
            }
            return WeekRow(number: cal.weekNumber(days[0].date), isCurrent: cal.isSameDay(cal.weekStart(today), days[0].date), days: days)
        }
    }

    // MARK: Timeline

    func timeRange(_ start: Date, _ end: Date) -> String {
        "\(cal.time(start))–\(cal.time(end))"
    }

    /// "Retiro park, until 07:45": the row already says when it starts.
    func eventSubtitle(_ event: CalEvent) -> String {
        let end = event.allDay ? nil : "until \(cal.time(event.end))"
        guard let place = event.location, !place.isEmpty else { return end.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "All day" }
        return [place, end].compactMap { $0 }.joined(separator: ", ")
    }

    /// The calendars that appear on `day`, for the timeline filter.
    func calendars(on day: Date) -> [String] {
        Array(Set(events(on: day).map(\.calendar))).sorted()
    }

    // MARK: Search

    enum SearchScope: String, CaseIterable, Identifiable {
        case all = "All", tasks = "Tasks", emails = "Emails", projects = "Projects", applications = "Applications", people = "People"
        var id: String { rawValue }
    }

    /// For searching: "José", "jose" and "JOSE" are the same.
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    struct SearchHit: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        /// "Task", "Email"… on the row's chip.
        let kind: String
        let tab: Tab
        let item: DeskItem
    }

    func search(_ query: String, scope: SearchScope) -> [SearchHit] {
        let needle = Self.folded(query.trimmingCharacters(in: .whitespaces))
        guard !needle.isEmpty else { return [] }
        func matches(_ fields: String?...) -> Bool {
            fields.contains { $0.map(Self.folded)?.contains(needle) == true }
        }
        var hits: [SearchHit] = []
        if scope == .all || scope == .tasks {
            hits += data.tasks.filter { matches($0.title, $0.section) }.map {
                SearchHit(id: "task-\($0.line)", title: $0.title, subtitle: $0.section, kind: "Task", tab: .today, item: .task($0.line))
            }
        }
        if scope == .all || scope == .emails {
            hits += emails.filter { matches($0.title, $0.subject, $0.detail) }.map {
                SearchHit(id: $0.id, title: $0.title, subtitle: $0.subject ?? "", kind: "Email", tab: .today, item: .row($0.id))
            }
        }
        if scope == .all || scope == .projects {
            hits += data.projects.filter { matches($0.title, $0.next) }.map {
                SearchHit(id: $0.path, title: $0.title, subtitle: $0.next, kind: "Project", tab: .projects, item: .project($0.path))
            }
        }
        if scope == .all || scope == .applications {
            hits += data.unis.filter { matches($0.title) }.map {
                SearchHit(id: $0.path, title: $0.title, subtitle: "", kind: "Programme", tab: .uni, item: .uni($0.path))
            }
            hits += (data.targets ?? []).filter { matches($0.company, $0.role, $0.city) }.map {
                SearchHit(id: "target-\($0.id)", title: $0.company, subtitle: $0.role ?? "", kind: "Internship", tab: .internships, item: .target($0.id))
            }
        }
        if scope == .all || scope == .people {
            hits += (data.people ?? []).filter { matches($0.name, $0.programme, $0.role) }.map {
                SearchHit(id: "person-\($0.id)", title: $0.name, subtitle: $0.programme ?? "", kind: "Contact", tab: .uni, item: .person($0.id))
            }
            // Tutoring shows initials only, so a student is found by name and listed by initials.
            hits += data.tutoring.students.filter { matches($0.initials, studentName($0.initials), $0.subject) }.map {
                SearchHit(id: "student-\($0.initials)", title: $0.initials, subtitle: $0.subject, kind: "Student", tab: .tutoring, item: .student($0.initials))
            }
        }
        return hits
    }
}
