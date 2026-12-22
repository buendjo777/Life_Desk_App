import SwiftUI

/// Optional `desk/portfolio.json` in the demo vault: the numbers only Jose can supply.
struct PortfolioInfo: Decodable {
    var evaluation: Evaluation?
    var thesisUrl: String?

    struct Evaluation: Decodable {
        /// 0…1: important emails the agent failed to flag as needing a reply.
        var missedReplyRate: Double
        var sample: Int?
        var note: String?
    }
}

extension Derived {
    struct CostLine: Identifiable {
        let item: String
        let cost: String
        let note: String
        var id: String { item }
    }

    /// The zero-cost constraints from the spec, plus the agent's own latest usage note.
    var costTable: [CostLine] {
        [
            CostLine(item: "App", cost: "0 €", note: "Swift and Xcode are free; ad-hoc signature, no Developer Program"),
            CostLine(item: "Server", cost: "0 €", note: "There is none: the app reads files from a git clone"),
            CostLine(item: "Vault", cost: "0 €", note: "A private GitHub repo"),
            CostLine(item: "Nightly run", cost: "Plan", note: lastRun?.usageNote ?? "No run recorded yet"),
        ]
    }

    /// From the inbox to a click and back, in reading order.
    static let architecture: [(title: String, detail: String)] = [
        ("Nightly agents", "Read the mail and the calendar in the cloud, and write what matters into the vault."),
        ("The vault", "A private git repo: snapshot.json, runs.jsonl, the drafts and Jose's own notes. One writer per file."),
        ("Desk for Mac", "Pulls the vault and shows it in \(Tab.sidebar.count) tabs. No server, and no tokens in the app."),
        ("Jose", "Ticks, adds or dismisses. Each click goes to decisions.jsonl, which the agents read on their next run."),
    ]
}

/// What the system does.
struct PortfolioIntro: View {
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "A life desk run by nightly agents")
            Text(verbatim: "Cloud agents read the inbox and the calendar every night and write a brief into a private git vault. "
                + "Desk is the native Mac app that reads it: what is due, what needs a reply, what to confirm. "
                + "It holds no credentials, renders untrusted text as plain text, and changes nothing without a click.")
                .style(\.body, \.ink).lineSpacing(t.sp4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: t.summaryWidth, alignment: .leading)
                .block()
        }
    }
}

/// The evaluation result: the missed-reply rate, or an honest empty state.
struct PortfolioEvaluation: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "Evaluation")
            if let evaluation = store.portfolio?.evaluation {
                Readout(title: "Missed replies", note: evaluation.sample.map { "Of \($0) emails that needed one" },
                        value: [.init(text: String(format: "%.1f", evaluation.missedReplyRate * 100)), .init(text: "%", unit: true)])
                if let note = evaluation.note { Text(verbatim: note).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true).block() }
            } else {
                EmptyState(line: "Not measured yet.", hint: "It appears here once desk/portfolio.json has an evaluation.")
            }
            if let url = Links.web(store.portfolio?.thesisUrl) {
                Button("Open the thesis repo") { Links.open(url) }.buttonStyle(.deskSecondary).block()
            } else {
                EmptyState(line: "No thesis link.", hint: "Add thesis_url to desk/portfolio.json.")
            }
        }
    }
}

/// How the parts work together, left to right.
struct ArchitectureDiagram: View {
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "From the inbox to a click, and back")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: t.programmeMin), spacing: t.gutter, alignment: .top)], alignment: .leading, spacing: 0) {
                ForEach(Derived.architecture, id: \.title) { part in
                    VStack(alignment: .leading, spacing: t.sp4) {
                        Text(verbatim: part.title).style(\.rowTitle, \.ink)
                        Text(verbatim: part.detail).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, t.sp12)
                    .block()
                }
            }
            Text(verbatim: "The Mac calendar reaches Desk through EventKit. WhatsApp is never read: Desk writes a message and Jose copies it.")
                .style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true).block()
        }
        .accessibilityElement(children: .combine)
    }
}

/// The agents and their models, from the latest demo run.
struct PortfolioAgents: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let agents = store.showcase.lastRun?.agents ?? []
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "Agents", subtitle: "Cheaper models read, stronger ones write and verify")
            if agents.isEmpty { EmptyState(line: "No agents listed in the last run.") }
            ForEach(agents, id: \.self) { agent in
                ListRow(leading: .plain, title: agent.name) { _ in Chip(text: agent.model) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The cost table and the failure log.
struct PortfolioCosts: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.showcase
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "Cost")
            ForEach(d.costTable) { line in Readout(title: line.item, note: line.note, value: [.init(text: line.cost, unit: true)]) }
            SectionHeader(title: "Failure log", subtitle: "\(d.failedRuns.count) failed of \(d.data.runs.count) runs").padding(.top, t.sp32)
            if d.failureLog.isEmpty { EmptyState(line: "No failures logged.") }
            ForEach(Array(d.failureLog.enumerated()), id: \.offset) { _, entry in
                // Agent-written lines: ListRow draws them verbatim.
                ListRow(leading: .plain, title: entry.text, subtitle: d.cal.format(entry.run.startedAt.date, "EEE d MMM, HH:mm")) { _ in
                    Chip(text: entry.run.isOK ? "Recovered" : "Failed", accent: entry.run.isOK ? .caution : .alert)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
