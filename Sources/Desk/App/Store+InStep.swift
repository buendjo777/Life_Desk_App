import Foundation

/// One thing that is out of step, in plain words, and what he can do about it here.
struct StepItem: Identifiable, Equatable {
    enum Fix: Equatable {
        case none, retry, gone
        case joined(String)
    }

    let id: String
    let symbol: String
    let title: String
    let detail: String
    var fix = Fix.none
}

extension Store {
    /// Everything that is not in step right now. Nothing may drift without a line here, and the lamp in the header lights up
    /// for it: from 17 to 23 Dec 2026 the nightly run said every morning that a programme had no date, where nobody looked.
    var outOfStep: [StepItem] {
        var items: [StepItem] = []
        if let syncProblem {
            items.append(.init(id: "sync", symbol: "arrow.triangle.2.circlepath", title: "The last sync did not work", detail: syncProblem, fix: .retry))
        }
        if d.runStatus.level == .red {
            items.append(.init(id: "run", symbol: "moon.zzz", title: "The morning run did not come",
                               detail: d.runStatus.lastRunText.map { "The last one was at \($0)." } ?? "There is none yet."))
        }
        func named(_ paths: [String]) -> String { paths.prefix(3).joined(separator: ", ") + (paths.count > 3 ? " and \(paths.count - 3) more" : "") }
        func left(_ reason: SyncReport.Reason, _ symbol: String, fix: StepItem.Fix = .none, _ words: (_ paths: [String]) -> (String, String)) {
            let paths = leftBehind.filter { $0.reason == reason }.map(\.path)
            guard !paths.isEmpty else { return }
            let (title, detail) = words(paths)
            items.append(.init(id: "\(reason)", symbol: symbol, title: title, detail: detail, fix: fix))
        }
        left(.gone, "questionmark.folder", fix: .gone) {
            let places = Set($0.map { String($0.split(separator: "/").first ?? "") }).sorted()
            return ("\(Derived.plural($0.count, "note")) vanished from this Mac at once", "GitHub still has them. They were in \(named(places)).")
        }
        left(.broken, "curlybraces") { ("\(named($0)) can't be read", "There is a mistake in it, so it was not sent to GitHub.") }
        left(.tooBig, "externaldrive") { ("\(named($0)) is too big for GitHub", "It stays on this Mac only.") }
        left(.code, "terminal") {
            ("\(Derived.plural($0.count, "code file")) changed on this Mac only", "\(named($0)). Code is not sent by itself: it waits for you.")
        }
        for path in prefs.joinedNotes where mode == .live {
            items.append(.init(id: "joined \(path)", symbol: "arrow.triangle.merge", title: "\(path) holds two versions",
                               detail: "It was changed on this Mac and on GitHub. Both are in it: have a look.", fix: .joined(path)))
        }
        for (i, problem) in d.runProblems.enumerated() {
            items.append(.init(id: "problem \(i)", symbol: "moon", title: problem.text,
                               detail: problem.runs > 1 ? "The morning run says so, \(problem.runs) runs in a row." : "The last morning run says so."))
        }
        for card in d.undatedProgrammes {
            items.append(.init(id: "undated \(card.id)", symbol: "calendar.badge.exclamationmark", title: "\(card.school) has no deadline",
                               detail: "No line in \(VaultData.deadlinesDoc) starts with this name."))
        }
        for school in d.unlistedSchools {
            items.append(.init(id: "unlisted \(school)", symbol: "calendar.badge.exclamationmark", title: "\(school) is not in Uni apps",
                               detail: "\(VaultData.deadlinesDoc) has a date for it, but it has no note in uni/."))
        }
        for card in d.uncomparedProgrammes {
            items.append(.init(id: "uncompared \(card.id)", symbol: "text.magnifyingglass", title: "\(card.school) has no comparison",
                               detail: "No heading in \(VaultData.comparisonDoc) starts with “\(card.programme.comparisonHeading)”."))
        }
        if let day = d.scanMissedSince {
            items.append(.init(id: "scan", symbol: "briefcase", title: "The weekly internship scan did not come",
                               detail: "The openings were last checked on \(d.cal.format(day, "EEE d MMM"))."))
        }
        let missed = d.sundayMissed
        if !missed.isEmpty {
            let what = missed.map(\.what).joined(separator: " and ")
            let since = missed.map { "the \($0.what) on \(d.cal.format($0.since, "EEE d MMM"))" }.joined(separator: ", ")
            items.append(.init(id: what, symbol: "arrow.left.arrow.right", title: "The Sunday check of your \(what) did not come",
                               detail: "Last compared with your notes on claude.ai: \(since)."))
        }
        return items
    }
}
