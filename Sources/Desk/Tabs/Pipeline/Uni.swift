import SwiftUI

/// The programmes, the nearest deadline first: how much of each checklist is done (the line at the foot) and the days left.
/// A row and its mark on the gauge light up together.
struct ProgrammeList: View {
    @Environment(\.theme) private var t
    @Environment(Store.self) private var store

    var body: some View {
        let cards = store.d.uniCards
        VStack(alignment: .leading, spacing: t.listGap) {
            if cards.isEmpty {
                EmptyState(line: "No programmes yet.", hint: "Add one file per programme in uni/.")
            }
            ForEach(cards) { card in
                Readout(title: card.school, note: [card.degree, "\(card.progress.done) of \(card.progress.total) steps"].filter { !$0.isEmpty }.joined(separator: ", "),
                        value: left(card), share: card.progress.fraction, selected: store.selection == .uni(card.id), lit: store.pointed == card.id,
                        faded: card.isClosed || card.isSubmitted) { store.open(.uni(card.id)) }
                    .onHover { store.point(card.id, $0) }
            }
        }
    }

    private func left(_ card: Derived.UniCard) -> [Figure.Part] {
        if card.isSubmitted { return [.init(text: "Submitted", unit: true)] }
        guard let days = card.daysLeft else { return [.init(text: "No date", unit: true)] }
        return days < 0 ? [.init(text: "Closed", unit: true)] : [.init(text: String(days)), .init(text: days == 1 ? "day" : "days", unit: true)]
    }
}

/// What each open programme needs next. A tick does it, and the step after it takes its place.
struct ProgrammeSteps: View {
    @Environment(\.theme) private var t
    @Environment(Store.self) private var store

    var body: some View {
        let steps = store.d.uniCards.filter { !$0.isClosed && !$0.isSubmitted }.compactMap { card in card.programme.items.first { !$0.done }.map { (card, $0) } }
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "Next steps")
            if steps.isEmpty { EmptyState(line: "Nothing left to prepare.") }
            ForEach(steps, id: \.0.id) { card, check in
                ListRow(leading: .tick(done: false, toggle: { store.toggleCheck(path: card.programme.path, line: check.line) }), title: check.title, subtitle: card.school,
                        lit: store.pointed == card.id, action: { store.open(.uni(card.id)) })
                    .onHover { store.point(card.id, $0) }
            }
        }
    }
}

/// A programme in the inspector: its checklist and its section of the comparison doc.
struct UniInspector: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let card: Derived.UniCard

    var body: some View {
        let d = store.d
        InspectorTitle(text: card.school)
        Text(verbatim: card.degree).style(\.small, \.inkMuted)
        Chip(text: card.status, accent: card.isSubmitted ? .good : .info)
        if let deadline = card.deadline, let days = card.daysLeft {
            let night = card.closes.flatMap { d.cal.isoDay($0) == d.cal.isoDay(deadline) ? nil : $0 }
            let time = night.map { "until \(d.cal.time($0)) on \(d.cal.format($0, "EEE")) here" } ?? d.cal.time(deadline)
            InspectorField(label: "Deadline", value: "\(d.cal.format(deadline, "EEE d MMM yyyy")), \(time), \(days < 0 ? "closed" : Derived.plural(days, "day"))")
        }
        Text(verbatim: "Checklist, \(card.progress.text)").style(\.caption, \.inkMuted)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(card.programme.items) { CheckLine(path: card.programme.path, check: $0) }
        }
        Text(verbatim: "From the programme comparison").style(\.caption, \.inkMuted)
        if let section = d.comparison(for: card.programme) {
            MarkdownView(text: section)
                .padding(t.sp12)
                .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusNav))
        } else if card.programme.comparisonHeading.isEmpty {
            EmptyState(line: "Not in the comparison yet.")
        } else {
            EmptyState(line: "No section with this heading in the comparison doc.", hint: card.programme.comparisonHeading)
        }
        LinkButton(title: "Open in Obsidian", url: Links.obsidian(vault: store.vaultName, file: card.programme.path), primary: true)
        LinkButton(title: "Open in Claude", url: Links.claude(seed: "Help me with my application in \(card.programme.path) in my vault. The comparison is in \(VaultData.comparisonDoc)."))
    }
}

/// The Contacts Board: counts by status, then the list.
struct ContactsBoard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var status: PersonStatus?
    @State private var expanded = false

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.rowGap) {
            if let people = d.data.people {
                let rows = status.map(d.people) ?? d.sortedPeople
                let shown = expanded ? rows.count : min(rows.count, t.listRows - 2)
                let filters = [CountedTabs.Item(id: PersonStatus?.none, title: "All", count: people.count)]
                    + PersonStatus.allCases.map { .init(id: PersonStatus?.some($0), title: $0.label, count: d.people(status: $0).count) }
                // In a narrow column the statuses go into a menu beside the title.
                ViewThatFits(in: .horizontal) {
                    SectionHeader(title: "Contacts") { CountedTabs(items: filters, selection: $status) }
                    SectionHeader(title: "Contacts") { CountedMenu(items: filters, selection: $status) }
                }
                if rows.isEmpty { EmptyState(line: "Nobody with this status.", hint: d.data.hint(VaultData.contactsBoardFile)) }
                ForEach(rows.prefix(shown)) { person in
                    ListRow(leading: .initials(initials(of: person.name), .info), title: person.name,
                            subtitle: [person.role, person.programme].compactMap { $0 }.joined(separator: ", "),
                            selected: store.selection == .person(person.id), action: { store.open(.person(person.id)) }) { selected in
                        if let next = person.next {
                            Text(verbatim: next).style(\.small, selected ? \.onSelection : \.inkMuted).lineLimit(1)
                                .frame(maxWidth: t.railWidth, alignment: .trailing)
                        }
                        // VoiceOver hears the status with the row and sets it in the details: a menu inside would make the row a menu.
                        PersonStatusMenu(person: person, onAccent: selected).accessibilityHidden(true)
                    }
                    .accessibilityValue(Text(verbatim: person.statusLabel ?? person.status.label))
                }
                if rows.count > shown {
                    MoreLine(phrases: [.init(text: "+ "), .init(text: String(rows.count - shown), strong: true), .init(text: " more")]) { expanded = true }
                }
            } else {
                SectionHeader(title: "Contacts")
                EmptyState(line: "The contacts board has not moved into the vault yet.", hint: "It appears here once \(VaultData.contactsBoardFile) exists.")
                LinkButton(title: "Open board", url: Links.web(d.data.settings.links.contactsBoard), primary: true)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// A contact's status chip; clicking it sets the status, in the board's own words.
struct PersonStatusMenu: View {
    @Environment(Store.self) private var store
    let person: Person
    var onAccent = false

    var body: some View {
        StatusMenu(label: person.statusLabel ?? person.status.label, accent: person.status.accent, words: PersonStatus.allCases.map(\.boardWord),
                   editable: person.sourceID != nil, onAccent: onAccent) { store.setPersonStatus(person, to: $0) }
    }
}

struct PersonInspector: View {
    @Environment(Store.self) private var store
    let person: Person

    var body: some View {
        let d = store.d
        InspectorTitle(text: person.name)
        PersonStatusMenu(person: person)
        if let role = person.role { InspectorField(label: "Role", value: role) }
        if let programme = person.programme { InspectorField(label: "Programme", value: programme) }
        let place = [person.lab, person.university].compactMap { $0 }.joined(separator: ", ")
        if !place.isEmpty { InspectorField(label: "Where", value: place) }
        if let why = person.why { InspectorField(label: "Why", value: why) }
        if let paper = person.paper { InspectorField(label: "Paper", value: paper) }
        if let route = person.contactRoute { InspectorField(label: "How to reach", value: route) }
        if let notes = person.notes { InspectorField(label: "Notes", value: notes) }
        if let url = Links.web(person.url) { LinkButton(title: "Open profile", url: url) }
        if let last = person.lastContact?.date {
            InspectorField(label: "Last contact", value: "\(d.cal.weekdayDay(last)), \(Derived.plural(d.cal.days(from: last, to: d.today), "day")) ago")
        }
        if person.notes == nil, let next = person.next { InspectorField(label: "Next step", value: next) }
        LinkButton(title: "Open in Claude", url: Links.safeID(person.id).flatMap { Links.claude(seed: "Help me plan my next message to contact \($0) in \(VaultData.contactsBoardFile) in my vault.") }, primary: true)
    }
}
