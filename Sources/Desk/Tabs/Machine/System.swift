import SwiftUI

/// The latest run: how it went, how long it took, what it read and wrote, and the agent's own note.
struct LatestRunCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.listGap) {
            if let run = d.lastRun {
                Readout(title: "Latest run", note: d.runTimes(run) + (run.mode.map { ", \($0)" } ?? ""), value: [.init(text: run.isOK ? "OK" : Derived.label(run.status))])
                Readout(title: "Duration", value: [.init(text: Derived.runDuration(run))])
                Readout(title: "Messages scanned", note: Derived.plural(run.drafts ?? 0, "draft") + " written", value: [.init(text: String(run.messagesScanned ?? 0))])
                // Agent-written text: verbatim.
                if let note = run.usageNote { Text(verbatim: note).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true).block() }
            } else {
                EmptyState(line: d.data.hint(VaultData.runsFile) ?? "No runs recorded yet.")
            }
        }
    }
}

/// The models used in the latest run.
struct ModelsCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "Models", subtitle: "Latest run")
            if d.modelsUsed.isEmpty { EmptyState(line: "No agents listed.") }
            ForEach(d.modelsUsed) { use in
                ListRow(leading: .plain, title: use.model, subtitle: use.agents.joined(separator: ", ")) { _ in
                    FigureText(parts: [.init(text: String(use.agents.count)), .init(text: use.agents.count == 1 ? "agent" : "agents", unit: true)], style: \.rowFigure)
                }
            }
        }
    }
}

/// Whether his notes, GitHub and the morning run agree, and what does not: each thing in plain words, with what can be
/// done about it here. Normally one line.
struct InStepList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var asks = false

    var body: some View {
        let items = store.outOfStep
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "In step", subtitle: store.lastSync.map { "Synced \(store.cal.time($0))" } ?? "Not synced yet")
            if items.isEmpty {
                ListRow(leading: .symbol("checkmark", .neutral), title: "Everything is in step", subtitle: "Your notes on this Mac, GitHub and the morning run agree.") { _ in }
            }
            ForEach(items) { item in
                // File names and the run's own words: ListRow draws them verbatim.
                ListRow(leading: .symbol(item.symbol, .caution), title: item.title, subtitle: item.detail) { _ in
                    HStack(spacing: t.sp8) { fix(item.fix) }.buttonStyle(.deskSecondary)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private func fix(_ fix: StepItem.Fix) -> some View {
        switch fix {
        case .none: EmptyView()
        case .retry: Button("Retry") { store.syncNow() }
        case .gone:
            Button("Bring back") { store.settleGone(bringBack: true) }
            Button("Remove there too…") { asks = true }
                .confirmationDialog("Remove these notes on GitHub too?", isPresented: $asks) {
                    Button("Remove them", role: .destructive) { store.settleGone(bringBack: false) }
                } message: {
                    Text("Only the history on GitHub will still have them.")
                }
        case .joined(let path):
            Button("Open") { Links.open(Links.obsidian(vault: store.vaultName, file: path)) }
            Button("Seen") { store.prefs.joinedNotes.removeAll { $0 == path } }
        }
    }
}

/// Every run, the latest first. Only a problem has a colour or a word of its own.
struct RunHistory: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var expanded = false

    var body: some View {
        let d = store.d
        let runs = d.runHistory
        let shown = expanded ? runs.count : min(runs.count, t.listRows)
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "Run history", subtitle: "agent/runs.jsonl")
            if runs.isEmpty { EmptyState(line: "No runs recorded yet.", hint: d.data.hint(VaultData.runsFile)) }
            ForEach(runs.prefix(shown)) { run in
                let failures = run.failures ?? []
                ListRow(leading: .symbol(run.isOK ? (failures.isEmpty ? "checkmark" : "exclamationmark") : "xmark", run.isOK ? .neutral : .alert),
                        title: "\(d.cal.format(run.startedAt.date, "EEE d MMM, HH:mm")), \(Derived.runDuration(run))",
                        // Failure lines and usage notes are agent-written: ListRow draws them verbatim.
                        subtitle: failures.isEmpty ? [Derived.modelsText(run), run.usageNote].compactMap { $0 }.joined(separator: ", ") : failures.joined(separator: ", ")) { _ in
                    Text(verbatim: "\(run.messagesScanned ?? 0) scanned, \(Derived.plural(run.drafts ?? 0, "draft"))").style(\.small, \.inkMuted)
                    if run.mode == "manual" { Chip(text: "Manual") }
                    if !run.isOK || !failures.isEmpty { Chip(text: run.isOK ? "Recovered" : Derived.label(run.status), accent: run.isOK ? .caution : .alert) }
                }
            }
            if runs.count > shown {
                MoreLine(phrases: [.init(text: "+ "), .init(text: String(runs.count - shown), strong: true), .init(text: runs.count - shown == 1 ? " earlier run" : " earlier runs")]) { expanded = true }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The way to the page that shows Desk to someone else.
struct PortfolioLink: View {
    @Environment(Store.self) private var store

    var body: some View {
        ListRow(leading: .plain, title: "Portfolio page", subtitle: "What this app is, for someone else to read. Invented data only.", action: { store.show(.portfolio) }) { _ in
            Button("Open") { store.show(.portfolio) }.buttonStyle(.deskSecondary)
        }
    }
}
