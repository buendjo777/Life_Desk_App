import SwiftUI

/// Programmes against steps: what is done, what is missing, and the step that helps most of them. A click ticks it in the programme's file.
struct StepGridBlock: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    /// The step under the pointer.
    @State private var over: Int?

    var body: some View {
        let grid = store.d.stepGrid
        let open = grid.steps.map { $0.of - $0.done }
        // Handing it in is the end of every list, so it is no advice.
        let best = open.indices.filter { !grid.steps[$0].title.lowercased().hasPrefix("submit") }.max { (open[$0], $1) < (open[$1], $0) }
        VStack(alignment: .leading, spacing: t.sp12) {
            SectionHeader(title: "Steps") {
                if let index = over ?? best, open[index] > 0 {
                    PhraseText(phrases: [.init(text: grid.steps[index].title, strong: true),
                                         .init(text: over == nil ? " helps the most: \(Derived.plural(open[index], "programme"))" : " is open for \(Derived.plural(open[index], "programme"))", strong: false)], style: \.small)
                        .lineLimit(1)
                }
            }
            if grid.rows.isEmpty {
                EmptyState(line: "No programmes yet.")
            } else {
                // Names too long for their columns take two lines; where that is too wide as well, they stand upright.
                ViewThatFits(in: .horizontal) {
                    table(grid, .oneLine)
                    table(grid, .twoLines)
                    table(grid, .upright)
                }
            }
        }
        .deskAnimation(over)
    }

    private enum Names { case oneLine, twoLines, upright }

    /// A name on two lines, broken where the longer of them is shortest.
    static func twoLines(_ name: String) -> String {
        let words = name.split(separator: " ")
        let lines = (1..<max(1, words.count)).map { (words.prefix($0).joined(separator: " "), words.dropFirst($0).joined(separator: " ")) }
        return lines.min { max($0.0.count, $0.1.count) < max($1.0.count, $1.1.count) }.map { "\($0.0)\n\($0.1)" } ?? name
    }

    private func table(_ grid: Derived.StepGrid, _ names: Names) -> some View {
        let titles = grid.steps.map { names == .oneLine ? $0.title : Self.twoLines($0.title) }
        return VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                Color.clear.frame(width: t.stepNames, height: 0)
                ForEach(grid.steps.indices, id: \.self) { index in
                    let step = grid.steps[index]
                    VStack(spacing: t.sp2) {
                        let title = Text(verbatim: titles[index]).style(\.micro, over == index ? \.ink : \.inkMuted)
                        if names == .upright {
                            title.lineLimit(2).frame(width: t.stepNames * 0.6, alignment: .leading).fixedSize().rotationEffect(.degrees(-90))
                                .frame(width: t.sp20 + t.sp6, height: t.stepNames * 0.6)
                        } else {
                            // The columns are equally wide, so each asks for the room of the longest name.
                            ZStack(alignment: .bottom) {
                                ForEach(titles.indices, id: \.self) { Text(verbatim: titles[$0]).style(\.micro, \.inkMuted).fixedSize().frame(height: 0).hidden() }
                                title.multilineTextAlignment(.center).fixedSize()
                            }
                        }
                        Text(verbatim: "\(step.done)/\(step.of)").style(\.micro, step.done == step.of ? \.inkMuted : \.ink)
                    }
                    .padding(.horizontal, t.sp2)
                    .padding(.bottom, t.sp6)
                    .frame(maxWidth: .infinity)
                }
            }
            ForEach(grid.rows) { row in
                Rectangle().fill(t.line).frame(height: t.hairline)
                HStack(spacing: 0) {
                    name(row.card)
                    ForEach(row.cells.indices, id: \.self) { index in cell(row.cells[index], row: row, index: index) }
                }
            }
        }
    }

    private func name(_ card: Derived.UniCard) -> some View {
        Button {
            store.open(.uni(card.id))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: card.school).style(\.rowTitle, card.isClosed ? \.inkMuted : \.ink).lineLimit(1)
                Text(verbatim: card.isSubmitted ? "Submitted" : card.daysLeft.map { $0 < 0 ? "Closed" : "\(Derived.plural($0, "day")) left" } ?? card.degree)
                    .style(\.small, \.inkMuted).lineLimit(1)
            }
            .frame(width: t.stepNames, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func cell(_ check: Check?, row: Derived.StepGrid.Row, index: Int) -> some View {
        if let check {
            Button {
                store.toggleCheck(path: row.card.programme.path, line: check.line)
            } label: {
                Image(systemName: check.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: t.symbol + t.sp2, weight: check.done ? .medium : .light))
                    .foregroundStyle(check.done ? t.ink : over == index ? t.ink : t.inkMuted)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(maxWidth: .infinity)
                    .frame(height: t.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { on in
                if on { over = index } else if over == index { over = nil }
            }
            .help(Text(verbatim: check.title))
            .accessibilityLabel(Text(verbatim: "\(row.card.school): \(check.title)"))
            .accessibilityAddTraits(check.done ? .isSelected : [])
        } else {
            Rectangle().fill(t.inkFaint).frame(width: t.sp6, height: t.hairline).frame(maxWidth: .infinity).frame(height: t.rowHeight).accessibilityHidden(true)
        }
    }
}
