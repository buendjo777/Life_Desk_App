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
        guard data.targets != nil else { return [] }
        // Still to do: what was applied to, or reached an interview, is counted on its own.
        let live = applyNow.filter { $0.status == .open && !lapsed($0) }.count
        return [Phrase(text: "\(Self.plural(live, "opening")) to apply to", strong: true),
                Phrase(text: ", across \(Self.plural(allTargets.count, "target")).")]
    }

    // MARK: Uni apps

    struct UniCard: Identifiable {
        let programme: UniProgramme
        /// "Alpine Institute of Technology".
        let school: String
        /// "MSc Biomedical Engineering".
        let degree: String
        /// The day it is due, and the moment it closes here, which can be in the night after.
        let deadline: Date?
        let closes: Date?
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
                let due = programme.isSubmitted ? nil : deadline(of: programme)
                let parts = programme.title.components(separatedBy: " · ")
                let progress = Self.progress(programme.items)
                return UniCard(
                    programme: programme, school: parts[0], degree: parts.dropFirst().joined(separator: " · "),
                    deadline: due?.shown, closes: due?.closes, daysLeft: due.map { countdown(to: $0) }, progress: progress,
                    status: programme.isSubmitted ? "Submitted" : progress.done == 0 ? "Not started" : "In progress",
                    next: programme.items.first { !$0.done }?.title
                )
            }
            .sorted { ($0.isClosed ? 1 : 0, $0.deadline ?? .distantFuture) < ($1.isClosed ? 1 : 0, $1.deadline ?? .distantFuture) }
        }
    }

    /// That programme's section of the comparison doc (a `###` heading; trusted Markdown).
    func comparison(for programme: UniProgramme) -> String? {
        data.docs[VaultData.comparisonDoc].flatMap { Parse.section($0, heading: programme.comparisonHeading) }
    }

    /// Open programmes whose note names a section that the comparison doc does not have.
    var uncomparedProgrammes: [UniCard] {
        // The top bar asks for this each time it is drawn.
        once {
            guard data.docs[VaultData.comparisonDoc] != nil else { return [] }
            return uniCards.filter { !$0.isSubmitted && !$0.programme.comparisonHeading.isEmpty && comparison(for: $0.programme) == nil }
        }
    }

    /// Schools with a date still to come in the master table, but without a note in `uni/`: no page would show them.
    var unlistedSchools: [String] {
        once {
            let listed = Set(data.unis.flatMap(data.rounds))
            let open = data.masterDeadlines.filter { $0.isUsed && closing($0.closes) > now && !listed.contains($0) }
            return open.map(\.school).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
    }

    /// The day the weekly runs last came, once they are a day late: the scan of the openings (Mondays), and what the Sunday run compares with his notes on claude.ai.
    var scanMissedSince: Date? { data.openingsChecked.flatMap(late) }
    var sundayMissed: [(what: String, since: Date)] {
        [("contacts", data.contactsChecked), ("deadlines", data.deadlinesChecked)].compactMap { what, day in day.flatMap(late).map { (what, $0) } }
    }
    private func late(_ day: Date) -> Date? { cal.days(from: day, to: today) >= 8 ? day : nil }

    /// Contacts in the board's order: programme by programme, then everyone else.
    var sortedPeople: [Person] {
        (data.people ?? []).enumerated().sorted { ($0.element.order ?? Double($0.offset), $0.element.name) < ($1.element.order ?? Double($1.offset), $1.element.name) }
            .map(\.element)
    }

    func people(status: PersonStatus) -> [Person] { sortedPeople.filter { $0.status == status } }

    var uniSummary: [Phrase] {
        let cards = uniCards
        var phrases = [Phrase(text: "\(Self.plural(cards.count, "programme")).", strong: true)]
        if let first = cards.first(where: { ($0.daysLeft ?? -1) >= 0 && !$0.isSubmitted }), let next = first.next {
            phrases.append(Phrase(text: " Next for \(first.school): \(next.lowercased())."))
        }
        return phrases
    }
}
