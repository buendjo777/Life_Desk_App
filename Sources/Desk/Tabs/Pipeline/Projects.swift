import SwiftUI

/// The projects of one status. Ideas are many and short, so they stand side by side. The counts are in the sentence under the title.
struct ProjectColumn: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let status: ProjectStatus

    var body: some View {
        let projects = store.d.projects(status)
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: status.title)
            if projects.isEmpty {
                EmptyState(line: "Nothing \(status == .idea ? "here" : status.rawValue).")
            } else if status == .idea {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: t.programmeMin), spacing: t.gutter, alignment: .top)], spacing: 0) {
                    ForEach(projects) { ProjectCard(project: $0) }
                }
            } else {
                ForEach(projects) { ProjectCard(project: $0) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

extension ProjectStatus {
    var accent: Accent {
        switch self {
        case .active: .deep
        case .waiting: .caution
        case .frozen: .info
        case .idea: .good
        }
    }
}

struct ProjectCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let project: Project
    @State private var hovering = false

    var body: some View {
        let d = store.d
        let highlighted = store.selection == .project(project.path)
        let selected = highlighted && store.inspectorOpen
        let progress = Derived.progress(project.items)
        VStack(alignment: .leading, spacing: t.sp6) {
            Text(verbatim: project.title)
                .style(\.rowTitle, selected ? \.onSelection : \.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: project.next)
                .style(\.small, selected ? \.onSelection : \.inkMuted)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: t.sp4)
            HStack(spacing: t.sp6) {
                if let date = project.nextDate {
                    let past = d.isStale(project)
                    Chip(text: past ? "Out of date" : d.cal.weekdayDay(date), accent: past ? .alert : Derived.urgency(d.cal.days(from: d.today, to: date)), onAccent: selected)
                        .help(past ? "This next step was for \(d.cal.shortDay(date)). Write the new one in \(project.path)." : "")
                }
                Spacer(minLength: 0)
                if progress.total > 0 {
                    Text(verbatim: "\(progress.done) of \(progress.total)").style(\.small, selected ? \.onSelection : \.inkMuted)
                }
            }
            if progress.total > 0 {
                ProgressBar(value: progress.fraction, accent: project.status.accent, onCard: selected)
            }
        }
        .padding(.vertical, t.sp12)
        .frame(maxWidth: .infinity, minHeight: t.boardCardMin, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .background { RowPlate(selected: selected, hovering: highlighted || hovering || store.pointed == project.path) }
        .contentShape(Rectangle())
        .onHover {
            hovering = $0
            store.point(project.path, $0)
        }
        .onTapGesture { store.open(.project(project.path)) }
        .accessibilityAction { store.open(.project(project.path)) }
        .deskAnimation(highlighted)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A project in the inspector: its next step, the checklist and its linked doc.
struct ProjectInspector: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let project: Project

    var body: some View {
        let d = store.d
        InspectorTitle(text: project.title)
        Chip(text: project.status == .idea ? "Idea" : project.status.title, accent: project.status.accent)
        InspectorField(label: "Next", value: project.next.isEmpty ? "—" : project.next)
        if let date = project.nextDate {
            InspectorField(label: "By", value: d.cal.weekdayDay(date))
        }
        if !project.items.isEmpty {
            Text(verbatim: "Checklist").style(\.caption, \.inkMuted)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(project.items) { CheckLine(path: project.path, check: $0) }
            }
        }
        if let doc = project.doc {
            Text(verbatim: doc).style(\.caption, \.inkMuted)
            if let text = d.data.docs[doc] {
                MarkdownView(text: text)
                    .padding(t.sp12)
                    .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusNav))
            } else {
                EmptyState(line: "The linked doc is missing from the vault.", hint: doc)
            }
        }
        LinkButton(title: "Open in Obsidian", url: Links.obsidian(vault: store.vaultName, file: project.path), primary: true)
        LinkButton(title: "Open in Claude", url: Links.claude(seed: "Help me move my project forward: \(project.path) in my vault\(project.doc.map { ", background in \($0)" } ?? "")."))
    }
}
