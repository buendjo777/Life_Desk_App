import Foundation

/// Values behind Projects, Internship apps and Uni apps.
extension Derived {
    // MARK: Projects

    func projects(_ status: ProjectStatus) -> [Project] {
        data.projects.filter { $0.status == status }
            .sorted { ($0.nextDate ?? .distantFuture, $0.title) < ($1.nextDate ?? .distantFuture, $1.title) }
    }

    var projectsSummary: [Phrase] {
        var phrases: [Phrase] = []
        for (index, status) in ProjectStatus.allCases.enumerated() {
            if index > 0 { phrases.append(Phrase(text: ", ")) }
            let count = projects(status).count
            phrases.append(Phrase(text: status == .idea ? Self.plural(count, "idea") : "\(count) \(status.rawValue)", strong: status == .active))
        }
        phrases.append(Phrase(text: ". "))
        let stale = data.projects.filter(isStale).count
        if stale > 0 {
            phrases.append(Phrase(text: "\(Self.plural(stale, "project"))", strong: true))
            phrases.append(Phrase(text: stale == 1 ? " needs a new next step. " : " need a new next step. "))
        }
        if let next = data.projects.filter({ $0.nextDate.map { $0 >= today } == true }).min(by: { ($0.nextDate ?? now) < ($1.nextDate ?? now) }),
           let date = next.nextDate {
            phrases.append(Phrase(text: "Next up: \(next.title), \(cal.weekdayDay(date))."))
        }
        return phrases
    }

    /// An active project whose next step was for a day that has passed.
    func isStale(_ project: Project) -> Bool { project.status == .active && project.nextDate.map { $0 < today } == true }

    // MARK: Internships

    /// "not_contacted" → "Not contacted".
    static func label(_ raw: String) -> String {
        let text = raw.replacingOccurrences(of: "_", with: " ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static let targetStatuses: [TargetStatus] = [.open, .applied, .interview, .rejected]

    /// Added by the scan in the last week.
    func isNew(_ target: Target) -> Bool {
        target.added.map { cal.days(from: $0, to: today) < 7 } == true
    }

    /// The status cards count applications: the openings when there are any, else every target.
    func targets(status: TargetStatus) -> [Target] {
        let openings = (data.targets ?? []).filter { $0.list == .applyNow }
        return (openings.isEmpty ? data.targets ?? [] : openings).filter { $0.status == status && !$0.gone }
    }

    /// Openings to apply to first, this week's ten on top, then nearest deadline first; then interviews and applications; closed ones last,
    /// and after them openings whose deadline passed or whose posting is gone. Ties keep the board's own order.
    var applyNow: [Target] {
        once {
            // Lapsed needs date maths, so it is asked once per opening, not at every comparison.
            (data.targets ?? []).filter { $0.list == .applyNow }.map { (lapsed($0) ? 1 : 0, $0) }.sorted { a, b in
                (a.0, a.1.status.sortRank, a.1.shortlist ?? .max, a.1.deadline?.date ?? .distantFuture, a.1.order ?? 0, a.1.company)
                    < (b.0, b.1.status.sortRank, b.1.shortlist ?? .max, b.1.deadline?.date ?? .distantFuture, b.1.order ?? 0, b.1.company)
            }
            .map(\.1)
        }
    }

    /// The rows behind a status card, in the Apply now order.
    func filteredTargets(status: TargetStatus) -> [Target] {
        let picked = Set(targets(status: status).map(\.id))
        let openings = applyNow.filter { picked.contains($0.id) }
        return openings.isEmpty ? allTargets.filter { picked.contains($0.id) } : openings
    }

    /// The board's targets (companies and labs), priority A first, then by place; without the board, every target.
    var allTargets: [Target] {
        once {
            let targets = (data.targets ?? []).filter { $0.list != .applyNow }
            guard !targets.isEmpty, targets.contains(where: { $0.priority != nil }) else { return sortedTargets(data.targets ?? []) }
            return targets.sorted { ($0.priority ?? "Z", $0.order ?? 0, $0.company) < ($1.priority ?? "Z", $1.order ?? 0, $1.company) }
        }
    }

    private func sortedTargets(_ targets: [Target]) -> [Target] {
        targets.map { (lapsed($0) ? 1 : 0, $0) }
            .sorted { ($0.0, $0.1.deadline?.date ?? .distantFuture, $0.1.company) < ($1.0, $1.1.deadline?.date ?? .distantFuture, $1.1.company) }
            .map(\.1)
    }

    func daysLeft(_ stamp: Stamp?) -> Int? { stamp.map { countdown(to: closing($0)) } }

    /// An opening still marked open whose deadline has passed or whose posting is gone: it moves to the back of the list and fades.
    func lapsed(_ target: Target) -> Bool { target.status == .open && (target.gone || (daysLeft(target.deadline) ?? 0) < 0) }

    var internshipsSummary: [Phrase] {
        guard let targets = data.targets else { return [] }
        // Still to do: what was applied to, or reached an interview, has its own card.
        let live = applyNow.filter { $0.status == .open && !lapsed($0) }.count
        var phrases = [Phrase(text: "\(Self.plural(live, "opening")) to apply to", strong: true),
                       Phrase(text: ", across \(Self.plural(allTargets.count, "target")). ")]
        if let next = sortedTargets(targets.filter { $0.status == .open && (daysLeft($0.deadline) ?? -1) >= 0 }).first, let days = daysLeft(next.deadline) {
            phrases.append(Phrase(text: "Nearest open deadline: \(next.company) in \(Self.plural(days, "day"))."))
        }
        return phrases
    }

    // MARK: Uni apps

    /// One mark on the deadline runway. Programmes of one school closing the same day share it ("ETH").
    struct RunwayMark: Identifiable {
        let title: String
        let daysLeft: Int
        let deadline: Date?
        let submitted: Bool
        var id: String { "\(title)-\(daysLeft)" }
    }

    /// Marks for deadlines still ahead, nearest first.
    var uniRunwayMarks: [RunwayMark] {
        var marks: [RunwayMark] = []
        for card in uniCards.sorted(by: { ($0.daysLeft ?? .max) < ($1.daysLeft ?? .max) }) {
            guard let days = card.daysLeft, days >= 0 else { continue }
            let title = card.school.split(separator: " ").first.map(String.init) ?? card.school
            if let index = marks.firstIndex(where: { $0.title == title && $0.daysLeft == days }) {
                // Shared mark: submitted only when every programme behind it is.
                marks[index] = RunwayMark(title: title, daysLeft: days, deadline: marks[index].deadline,
                                          submitted: marks[index].submitted && card.isSubmitted)
            } else {
                marks.append(RunwayMark(title: title, daysLeft: days, deadline: card.deadline, submitted: card.isSubmitted))
            }
        }
        return marks
    }

    /// Puts each label in the first lane where it does not touch the label before it: below the line, then above,
    /// then a second row below, then above. `occupied` reserves the start of the first lane (the "Today" label).
    /// `centres` must be in increasing order.
    static func runwayLanes(_ centres: [Double], labelWidth: Double, gap: Double, occupied: Double, lanes: Int = 4) -> [Int] {
        var ends = [Double](repeating: -.infinity, count: lanes)
        ends[0] = occupied
        return centres.map { x in
            let left = x - labelWidth / 2
            let lane = ends.indices.first { ends[$0] + gap <= left } ?? ends.indices.min { ends[$0] < ends[$1] } ?? 0
            ends[lane] = x + labelWidth / 2
            return lane
        }
    }

    struct UniCard: Identifiable {
        let programme: UniProgramme
        /// "Alpine Institute of Technology".
        let school: String
        /// "MSc Biomedical Engineering".
        let degree: String
        let deadline: Date?
        let daysLeft: Int?
        let progress: Progress
        /// "Submitted", "In progress" or "Not started".
        let status: String
        let next: String?
        var id: String { programme.id }
        var isSubmitted: Bool { programme.isSubmitted }
        /// Its deadline has passed: the card moves behind the open ones and fades.
        var isClosed: Bool { (daysLeft ?? 0) < 0 }
    }

    var uniCards: [UniCard] {
        once {
            data.unis.map { programme in
                let deadline = (data.masterDeadline(for: programme) ?? data.rows.first { $0.id == programme.deadlineRow }?.when).map(closing)
                let parts = programme.title.components(separatedBy: " · ")
                let progress = Self.progress(programme.items)
                return UniCard(
                    programme: programme, school: parts[0], degree: parts.dropFirst().joined(separator: " · "),
                    deadline: deadline, daysLeft: deadline.map(countdown), progress: progress,
                    status: programme.isSubmitted ? "Submitted" : progress.done == 0 ? "Not started" : "In progress",
                    next: programme.items.first { !$0.done }?.title
                )
            }
            .sorted { ($0.isClosed ? 1 : 0, $0.deadline ?? .distantFuture) < ($1.isClosed ? 1 : 0, $1.deadline ?? .distantFuture) }
        }
    }

    /// The runway spans at least 90 days and always reaches the last programme deadline.
    var uniRunwayDays: Int {
        max(Self.runwayDays, (uniCards.compactMap(\.daysLeft).max() ?? 0) + 7)
    }

    /// That programme's section of the comparison doc (a `###` heading; trusted Markdown).
    func comparison(for programme: UniProgramme) -> String? {
        data.docs[VaultData.comparisonDoc].flatMap { Parse.section($0, heading: programme.comparisonHeading) }
    }

    /// Contacts in the board's order: programme by programme, then everyone else.
    var sortedPeople: [Person] {
        (data.people ?? []).enumerated().sorted { ($0.element.order ?? Double($0.offset), $0.element.name) < ($1.element.order ?? Double($1.offset), $1.element.name) }
            .map(\.element)
    }

    func people(status: PersonStatus) -> [Person] { sortedPeople.filter { $0.status == status } }

    var uniSummary: [Phrase] {
        let cards = uniCards
        var phrases = [Phrase(text: Self.plural(cards.count, "programme"), strong: true),
                       Phrase(text: ", \(cards.filter(\.isSubmitted).count) submitted. ")]
        if let first = cards.first(where: { ($0.daysLeft ?? -1) >= 0 && !$0.isSubmitted }), let days = first.daysLeft {
            phrases += [Phrase(text: "\(Self.plural(days, "day")) to \(first.school)", strong: true),
                        Phrase(text: first.next.map { ": next, \($0.lowercased())." } ?? ".")]
        }
        return phrases
    }
}
