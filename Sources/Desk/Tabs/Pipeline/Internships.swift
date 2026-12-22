import SwiftUI

/// How many targets stand at each status. A click shows only those below; another shows them all again.
struct TargetCountCard: View {
    @Environment(Store.self) private var store
    let status: TargetStatus

    var body: some View {
        let picked = store.targetFilter == status.rawValue
        Readout(title: status.label, value: [.init(text: String(store.d.targets(status: status).count))], selected: picked) {
            store.targetFilter = picked ? nil : status.rawValue
        }
        .help(picked ? "Show every target again" : "Show only \(status.label.lowercased()) targets")
    }
}

/// The targets table: the active openings (to apply to, applied, interviewing), all targets, or only the status picked beside the gauge.
/// Long lists grow 30 rows at a time.
struct TargetsTable: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var all = false
    @State private var extra = 0

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.rowGap) {
            if d.data.targets == nil {
                SectionHeader(title: "Targets")
                EmptyState(line: "The internship board has not moved into the vault yet.", hint: "It appears here once \(VaultData.boardFile) exists.")
                LinkButton(title: "Open board", url: Links.web(d.data.settings.links.internshipBoard), primary: true)
            } else {
                let filter = store.targetFilter.flatMap(TargetStatus.init(rawValue:))
                let rows = filter.map { d.filteredTargets(status: $0) } ?? (all ? d.allTargets : d.applyNow)
                // This week's ten show in full.
                let shown = min(rows.count, max(t.listRows + 1, rows.prefix { $0.shortlist != nil && !d.lapsed($0) }.count) + extra)
                SectionHeader(title: filter?.label ?? "Targets", subtitle: filter.map { _ in String(rows.count) }) {
                    if filter != nil {
                        Button("Show all") { store.targetFilter = nil }.buttonStyle(.deskSecondary)
                    } else {
                        CountedTabs(items: [
                            .init(id: false, title: "Active", count: d.applyNow.filter { $0.status != .rejected && !d.lapsed($0) }.count),
                            .init(id: true, title: "All targets", count: d.allTargets.count),
                        ], selection: $all)
                    }
                    LinkButton(title: "Open board", url: Links.web(d.data.settings.links.internshipBoard))
                }
                .onChange(of: filter) { extra = 0 }
                .onChange(of: all) { extra = 0 }
                if rows.isEmpty { EmptyState(line: "No targets in this list.") }
                ForEach(rows.prefix(shown)) { target in
                    TargetRow(target: target)
                }
                if rows.count > shown {
                    MoreLine(phrases: [.init(text: "+ "), .init(text: String(rows.count - shown), strong: true),
                                       .init(text: rows.count - shown > 30 ? " more, show 30" : " more")]) { extra += 30 }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

struct TargetRow: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let target: Target

    var body: some View {
        let d = store.d
        let place = [target.city, target.country].compactMap { $0 }.joined(separator: ", ")
        ListRow(leading: .initials(initials(of: target.company), target.status.accent), title: target.company,
                subtitle: [target.role, place.isEmpty ? nil : place].compactMap { $0 }.joined(separator: ", "),
                selected: store.selection == .target(target.id), faded: d.lapsed(target), action: { store.open(.target(target.id)) }) { selected in
            if let next = target.nextStep {
                Text(verbatim: next).style(\.small, selected ? \.onSelection : \.inkMuted).lineLimit(1)
                    .frame(maxWidth: t.railWidth - t.sp32, alignment: .trailing)
            }
            if let priority = target.priority { Chip(text: "Priority \(priority)", onAccent: selected) }
            // Only the exception is worth a word.
            if target.graduateOk == false { Chip(text: "Needs convenio", onAccent: selected) }
            if let days = d.daysLeft(target.deadline), target.status == .open {
                Chip(text: days < 0 ? "Closed" : "\(days) d", accent: Derived.urgency(days), onAccent: selected)
            }
            if target.gone && target.status == .open { Chip(text: "Gone", accent: .alert, onAccent: selected) }
            if target.shortlist != nil && target.status == .open && !target.gone { Chip(text: "This week", onAccent: selected) }
            if d.isNew(target) { Chip(text: "New", onAccent: selected) }
            // Said with the row and set in the details, as for contacts.
            TargetStatusMenu(target: target, onAccent: selected).accessibilityHidden(true)
            if let url = Links.web(target.url) {
                Button(target.list == .applyNow && target.status == .open ? "Apply" : "Open") { Links.open(url) }.buttonStyle(.deskSecondary)
                    .help(target.url ?? "")
            }
        }
        .accessibilityValue(Text(verbatim: target.statusLabel ?? target.status.label))
    }
}

/// The status chip; clicking it sets the status, in the board's own words.
struct TargetStatusMenu: View {
    @Environment(Store.self) private var store
    let target: Target
    var onAccent = false

    var body: some View {
        StatusMenu(label: target.statusLabel ?? target.status.label, accent: target.status.accent, words: TargetStatus.pickerWords,
                   editable: target.sourceID != nil, onAccent: onAccent) { store.setTargetStatus(target, to: $0) }
    }
}

struct TargetInspector: View {
    @Environment(Store.self) private var store
    let target: Target

    var body: some View {
        let d = store.d
        InspectorTitle(text: target.company)
        TargetStatusMenu(target: target)
        if let role = target.role { InspectorField(label: "Role", value: role) }
        InspectorField(label: "Where", value: [target.city, target.country].compactMap { $0 }.joined(separator: ", "))
        InspectorField(label: "List", value: target.list.label)
        let when = [target.start, target.duration].compactMap { $0 }.joined(separator: ", ")
        if !when.isEmpty { InspectorField(label: "When", value: when) }
        if let language = target.language { InspectorField(label: "Language", value: language) }
        if let graduate = target.graduateOk { InspectorField(label: "Open to graduates", value: graduate ? "Yes" : "Needs a convenio") }
        if let eligibility = target.eligibility { InspectorField(label: "Eligibility", value: eligibility) }
        if let fit = target.fit { InspectorField(label: "Fit", value: fit) }
        if let deadline = target.deadline, let days = d.daysLeft(deadline) {
            InspectorField(label: "Deadline", value: "\(d.cal.weekdayDay(deadline.date)), \(days < 0 ? "closed" : Derived.plural(days, "day"))")
        }
        if let notes = target.notes { InspectorField(label: "Notes", value: notes) } else if let next = target.next { InspectorField(label: "Next step", value: next) }
        LinkButton(title: target.list == .applyNow ? "Apply" : "Open posting", url: Links.web(target.url), primary: true)
        LinkButton(title: "Open board", url: Links.web(d.data.settings.links.internshipBoard))
        LinkButton(title: "Open in Claude", url: Links.safeID(target.id).flatMap { Links.claude(seed: "Help me with internship target \($0) in \(VaultData.boardFile) in my vault.") })
    }
}
