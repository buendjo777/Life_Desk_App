import SwiftUI

/// The programmes, as many to a row as fit.
struct UniGrid: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let cards = store.d.uniCards
        if cards.isEmpty {
            EmptyState(line: "No programmes yet.", hint: "Add one file per programme in uni/.")
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: t.programmeMin), spacing: t.gutter)], spacing: t.sp12) {
            ForEach(cards) { UniCardView(path: $0.id) }
        }
    }
}

/// One programme: how much of its checklist is done, and what comes next. Its deadline is on the gauge and beside it.
struct UniCardView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var hovering = false
    let path: String

    var body: some View {
        if let card = store.d.uniCards.first(where: { $0.id == path }) {
            let selected = store.selection == .uni(path)
            let strong = selected && store.inspectorOpen
            let ink: KeyPath<Theme, Color> = strong ? \.onSelection : \.ink, muted: KeyPath<Theme, Color> = strong ? \.onSelection : \.inkMuted
            VStack(alignment: .leading, spacing: t.sp12) {
                HStack(alignment: .top, spacing: t.sp12) {
                    VStack(alignment: .leading, spacing: t.sp2) {
                        Text(verbatim: card.school).style(\.rowTitle, ink).lineLimit(1)
                        Text(verbatim: card.degree).style(\.small, muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    FigureText(parts: [.init(text: String(card.progress.done)), .init(text: "of \(card.progress.total)", unit: true)])
                        .foregroundStyle(t[keyPath: ink]).fixedSize()
                }
                ProgressBar(value: card.progress.fraction, onCard: strong)
                Text(verbatim: card.next.map { "\(card.status). Next: \($0)" } ?? card.status).style(\.small, muted).lineLimit(1)
            }
            .foregroundStyle(t[keyPath: ink])
            .padding(.vertical, t.sp12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background { RowPlate(selected: strong, hovering: selected || hovering || store.pointed == path) }
            .opacity(card.isClosed && !selected ? t.pastOpacity : 1)
            .contentShape(Rectangle())
            .onHover {
                hovering = $0
                store.point(path, $0)
            }
            .onTapGesture { store.open(.uni(path)) }
            .accessibilityElement(children: .combine)
            .accessibilityAction { store.open(.uni(path)) }
            .accessibilityAddTraits(.isButton)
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
            InspectorField(label: "Deadline", value: "\(d.cal.format(deadline, "EEE d MMM yyyy, HH:mm")), \(days < 0 ? "closed" : Derived.plural(days, "day"))")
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
        VStack(alignment: .leading, spacing: t.sp8) {
            if let people = d.data.people {
                let rows = status.map(d.people) ?? d.sortedPeople
                let shown = expanded ? rows.count : min(rows.count, t.listRows - 2)
                SectionHeader(title: "Contacts") {
                    CountedTabs(items: [.init(id: PersonStatus?.none, title: "All", count: people.count)]
                        + PersonStatus.allCases.map { .init(id: PersonStatus?.some($0), title: $0.label, count: d.people(status: $0).count) },
                        selection: $status)
                }
                .padding(.bottom, t.sp2)
                if rows.isEmpty { EmptyState(line: "Nobody with this status.", hint: d.data.hint(VaultData.contactsBoardFile)) }
                ForEach(rows.prefix(shown)) { person in
                    ListRow(leading: .initials(initials(of: person.name), .info), title: person.name,
                            subtitle: [person.role, person.programme].compactMap { $0 }.joined(separator: ", "),
                            selected: store.selection == .person(person.id), action: { store.open(.person(person.id)) }) { selected in
                        if let next = person.next {
                            Text(verbatim: next).style(\.small, selected ? \.onAccent : \.inkMuted).lineLimit(1)
                                .frame(maxWidth: t.railWidth, alignment: .trailing)
                        }
                        PersonStatusMenu(person: person, onAccent: selected)
                    }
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
