import Foundation

/// Values behind Health (from `strava.json`) and System (from `runs.jsonl`).
extension Derived {
    // MARK: Health

    var weekSeconds: Int { weekActivities.map(\.durationS).reduce(0, +) }
    var weekMetres: Double { weekActivities.compactMap(\.distanceM).reduce(0, +) }

    struct StreakDay: Identifiable {
        let date: Date
        /// "M", "T"…
        let letter: String
        let trained: Bool
        let isToday: Bool
        let future: Bool
        var id: Date { date }
    }

    /// Monday to Sunday of the current week.
    var streak: [StreakDay] {
        let start = cal.weekStart(now)
        let trained = Set(weekActivities.map { cal.startOfDay($0.date.date) })
        return (0..<7).map { offset in
            let date = cal.add(days: offset, to: start)
            return StreakDay(date: date, letter: String(cal.format(date, "EEEEE")), trained: trained.contains(date),
                             isToday: cal.isSameDay(date, today), future: date > today)
        }
    }

    struct WeekBar: Identifiable {
        let start: Date
        let seconds: Int
        let sessions: Int
        let isCurrent: Bool
        var id: Date { start }
    }

    static let healthWeeks = 12

    /// Training time per week for the last 12 weeks, oldest first.
    var weekBars: [WeekBar] {
        let current = cal.weekStart(now)
        return (0..<Self.healthWeeks).reversed().map { back in
            let start = cal.add(days: -7 * back, to: current)
            let activities = activities(inWeekOf: start)
            return WeekBar(start: start, seconds: activities.map(\.durationS).reduce(0, +), sessions: activities.count, isCurrent: back == 0)
        }
    }

    /// Newest first.
    var activityList: [Activity] { data.activities.sorted { $0.date.date > $1.date.date } }

    static func activitySymbol(_ type: String) -> String {
        switch type {
        case "Run": "figure.run"
        case "Ride": "bicycle"
        case "Strength": "dumbbell"
        case "Swim": "figure.pool.swim"
        case "Walk": "figure.walk"
        default: "waveform.path.ecg"
        }
    }

    func activityDetail(_ activity: Activity) -> String {
        var parts = [activity.type, Self.durationText(activity.durationS)]
        if let metres = activity.distanceM { parts.append("\(Self.kilometres(metres)) km") }
        if let hr = activity.avgHr { parts.append("\(hr) bpm") }
        return parts.joined(separator: ", ")
    }

    var healthSummary: [Phrase] {
        guard hasHealthData else { return [] }
        var phrases: [Phrase] = []
        if let last = lastActivity {
            let days = cal.days(from: last.date.date, to: today)
            phrases.append(Phrase(text: "Last: \(last.name), \(days == 0 ? "today" : days == 1 ? "yesterday" : "\(days) days ago"). ", strong: true))
        }
        phrases.append(Phrase(text: data.bodyUpdated.map { "From your watch, fetched \(cal.isSameDay($0.date, today) ? "at \(cal.time($0.date))" : "on \(cal.weekdayDay($0.date))")." } ?? "As of the last run, not live."))
        return phrases
    }

    // MARK: System

    /// Newest first.
    var runHistory: [Run] { data.runs.reversed() }

    static func runDuration(_ run: Run) -> String {
        guard let seconds = run.duration.map({ Int($0.rounded()) }), seconds >= 0 else { return "—" }
        return "\(seconds / 60) min \(String(format: "%02d", seconds % 60)) s"
    }

    struct RunDay: Identifiable {
        enum State: String { case ok = "OK", failed = "Failed", none = "No run" }
        let date: Date
        let state: State
        let runs: Int
        let manual: Bool
        var id: Date { date }
    }

    static let runStripDays = 14

    /// One cell per day for the last 14 days. A day is failed when any of its runs failed or aborted.
    var runStrip: [RunDay] {
        once {
            let first = cal.add(days: 1 - Self.runStripDays, to: today)
            let byDay = Dictionary(grouping: data.runs.filter { $0.startedAt.date >= first }) { cal.startOfDay($0.startedAt.date) }
            return (0..<Self.runStripDays).map { offset in
                let date = cal.add(days: offset, to: first)
                let runs = byDay[date] ?? []
                let state: RunDay.State = runs.isEmpty ? .none : runs.allSatisfy(\.isOK) ? .ok : .failed
                return RunDay(date: date, state: state, runs: runs.count, manual: runs.contains { $0.mode == "manual" })
            }
        }
    }

    struct ModelUse: Identifiable {
        let model: String
        let agents: [String]
        var id: String { model }
    }

    /// The models in the latest run and the agents that used each.
    var modelsUsed: [ModelUse] {
        let agents = lastRun?.agents ?? []
        return Dictionary(grouping: agents, by: \.model)
            .map { ModelUse(model: $0.key, agents: $0.value.map(\.name)) }
            .sorted { ($0.agents.count, $1.model) > ($1.agents.count, $0.model) }
    }

    /// "sonnet ×3 · haiku ×2".
    static func modelsText(_ run: Run) -> String {
        Dictionary(grouping: run.agents ?? [], by: \.model)
            .sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
            .map { "\($0.key) ×\($0.value.count)" }.joined(separator: ", ")
    }

    var failedRuns: [Run] { data.runs.filter { !$0.isOK } }
    /// Every failure line in the history, newest first.
    var failureLog: [(run: Run, text: String)] {
        runHistory.flatMap { run in (run.failures ?? []).map { (run, $0) } }
    }

    /// What the last run could not do, with the number of runs in a row that said so. A slip it recovers from by itself (an
    /// unreadable line, a row it dropped) only counts when it comes back: one night of it stays in the run history.
    var runProblems: [(text: String, runs: Int)] {
        func kind(_ failure: String) -> String { failure.filter { !$0.isNumber } }
        let slips = ["scanner:", "calendar:", "draft removed", "focus item dropped", "rows dropped", "verifier"]
        return (data.runs.last?.failures ?? []).compactMap { failure in
            let runs = data.runs.reversed().prefix { ($0.failures ?? []).contains { kind($0) == kind(failure) } }.count
            guard runs > 1 || !slips.contains(where: failure.hasPrefix) else { return nil }
            let text = failure.hasPrefix("deadlines: ") ? String(failure.dropFirst("deadlines: ".count)) : failure
            return (text.prefix(1).uppercased() + text.dropFirst(), runs)
        }
    }

    /// Open programmes that no line of the master table is about.
    var undatedProgrammes: [UniCard] { uniCards.filter { $0.deadline == nil && !$0.isSubmitted } }

    /// "Wed 11 Nov, 06:30 to 06:34".
    func runTimes(_ run: Run) -> String {
        cal.format(run.startedAt.date, "EEE d MMM, HH:mm") + (run.finishedAt.map { " to \(cal.time($0.date))" } ?? "")
    }

    var systemSummary: [Phrase] {
        guard !data.runs.isEmpty else { return [] }
        return [
            Phrase(text: runStatus.level == .green ? "" : runSentence + " ", strong: true),
            Phrase(text: "The agents run every night at \(data.settings.scheduledRunLocal)."),
        ]
    }
}
