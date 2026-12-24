import SwiftUI

// This is the only file in the app that parses Markdown (a test checks it). Agent- and email-derived text never comes here;
// it is drawn with `Text(verbatim:)`.

private func inlineMarkdown(_ source: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
}

/// Renders trusted Markdown from Jose's own docs in the narrow details panel (the master's docs and project docs; wikilinks are
/// already plain text): headings, bullets, table rows and paragraphs.
struct MarkdownView: View {
    @Environment(\.theme) private var t
    let text: String

    private enum Block: Hashable {
        case heading(String)
        case bullet(String)
        case paragraph(String)
    }

    private var blocks: [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            paragraph = []
        }
        for raw in Parse.splitLines(text) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
            } else if line.hasPrefix("#") {
                flush()
                blocks.append(.heading(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flush()
                blocks.append(.bullet(String(line.dropFirst(2))))
            } else if line.hasPrefix("|") {
                flush()
                let cells = line.trimmingCharacters(in: CharacterSet(charactersIn: "|")).components(separatedBy: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                if !cells.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) {
                    blocks.append(.bullet(cells.filter { !$0.isEmpty }.joined(separator: " · ")))
                }
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let text):
                    Text(inlineMarkdown(text)).style(\.bodyStrong, \.ink)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: t.sp8) {
                        Circle().fill(t.inkMuted).frame(width: t.sp4, height: t.sp4).offset(y: -t.sp2)
                        Text(inlineMarkdown(text)).style(\.body, \.ink).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true)
                    }
                case .paragraph(let text):
                    Text(inlineMarkdown(text)).style(\.body, \.ink).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One of his notes at the width of a page: its headings, lists, tables and links, as Obsidian shows them.
struct NoteBlocks: View {
    @Environment(\.theme) private var t
    let blocks: [NoteBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                piece(block).padding(.top, index == 0 ? 0 : above(block, after: blocks[index - 1]))
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func piece(_ block: NoteBlock) -> some View {
        switch block {
        case .heading(let level, let text): words(text, level < 3 ? \.section : \.bodyStrong)
        case .line(let mark, let depth, let text):
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                self.mark(mark).frame(width: t.sp20, alignment: .leading)
                words(text)
            }
            .padding(.leading, CGFloat(depth) * t.sp20)
            .accessibilityElement(children: .combine)
        case .table(let header, let rows): NoteTable(header: header, rows: rows)
        case .quote(let text): words(text, color: \.inkMuted).padding(.leading, t.sp20)
        case .code(let text):
            Text(verbatim: text).style(\.mono, \.ink).fixedSize(horizontal: false, vertical: true).padding(t.sp12)
                .frame(maxWidth: .infinity, alignment: .leading).background(t.raised, in: RoundedRectangle(cornerRadius: t.radiusNav))
        case .text(let text): if let aside = Parse.aside(text) { words(aside, \.small, color: \.inkMuted) } else { words(text) }
        }
    }

    @ViewBuilder private func mark(_ mark: NoteBlock.Mark) -> some View {
        switch mark {
        case .dot: Circle().fill(t.inkMuted).frame(width: t.sp4, height: t.sp4).offset(y: -t.sp2)
        case .number(let number): Text(verbatim: "\(number).").style(\.small, \.inkMuted)
        case .box(let done):
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: t.symbolSmall, weight: .medium)).foregroundStyle(done ? t.good : t.inkMuted)
                .accessibilityLabel(Text(verbatim: done ? "Done" : "Not done"))
        }
    }

    private func words(_ text: String, _ style: KeyPath<Theme, TextStyle> = \.body, color: KeyPath<Theme, Color> = \.ink) -> some View {
        NoteWords(text: text).style(style, color).lineSpacing(t.sp2).fixedSize(horizontal: false, vertical: true)
    }

    /// Headings keep their distance, the lines of a list stand together.
    private func above(_ block: NoteBlock, after before: NoteBlock) -> CGFloat {
        switch (before, block) {
        case (_, .heading): t.sp24
        case (.heading, _), (.line, .line): t.sp6
        default: t.sp12
        }
    }
}

/// Words with their bold, code and links. A link looks like the text it stands in, underlined: colour is for what is now.
private struct NoteWords: View {
    @Environment(\.theme) private var t
    let text: String

    var body: some View {
        var words = inlineMarkdown(Parse.linkingNotes(text))
        for run in words.runs where run.link != nil {
            words[run.range].foregroundColor = t.ink
            words[run.range].underlineStyle = .single
        }
        return Text(words)
    }
}

/// A table with a hairline over each row, and columns as wide as what is in them asks for.
private struct NoteTable: View {
    @Environment(\.theme) private var t
    let header: [String]
    let rows: [[String]]

    var body: some View {
        let named = header.contains { !$0.isEmpty }
        TableColumns(count: header.count, gap: t.sp16, pad: t.sp6) {
            if named { row(header, \.inkMuted, line: .clear) }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, cells in row(cells, \.ink, line: index == 0 && !named ? .clear : t.line) }
        }
    }

    @ViewBuilder private func row(_ cells: [String], _ color: KeyPath<Theme, Color>, line: Color) -> some View {
        Rectangle().fill(line).frame(height: t.hairline)
        ForEach(Array(cells.enumerated()), id: \.offset) {
            NoteWords(text: $0.element).style(\.small, color).fixedSize(horizontal: false, vertical: true).layoutValue(key: LongestWord.self, value: Self.longestWord($0.element))
        }
    }

    /// How much of a cell's longest line its longest word takes.
    private static func longestWord(_ cell: String) -> CGFloat {
        let lines = String(inlineMarkdown(cell).characters).split(separator: "\n")
        let word = lines.flatMap { $0.split(separator: " ") }.map(\.count).max() ?? 0
        return CGFloat(word) / CGFloat(max(1, lines.map(\.count).max() ?? 1))
    }
}

private struct LongestWord: LayoutValueKey { static let defaultValue: CGFloat = 0 }

/// Lays out rows of one line and `count` cells each. The columns share the width by what they hold, not evenly.
struct TableColumns: Layout {
    let count: Int
    let gap: CGFloat
    /// Over and under the words of a row.
    let pad: CGFloat

    /// What a column would take on one line, and what its longest word needs.
    struct Wish: Equatable {
        var line: CGFloat = 0
        var word: CGFloat = 0
    }

    /// A column that asks for less than its fair share gets all it asks for. The longer ones share the rest: twice the text gets more
    /// room, but not twice as much, and none gets so little that it has to cut a word, as long as there is room for that.
    static func widths(_ wishes: [Wish], room: CGFloat) -> [CGFloat] {
        var widths = wishes.map(\.line), open = Array(wishes.indices), room = room
        func close(_ column: Int, at width: CGFloat) {
            widths[column] = width
            room -= width
            open.removeAll { $0 == column }
        }
        while let small = open.first(where: { wishes[$0].line <= room / CGFloat(open.count) }) { close(small, at: wishes[small].line) }
        let tight = min(1, max(0, room) / max(1, open.map { wishes[$0].word }.reduce(0, +)))
        while !open.isEmpty {
            let all = open.map { wishes[$0].line.squareRoot() }.reduce(0, +)
            for column in open { widths[column] = max(0, room) * wishes[column].line.squareRoot() / max(all, 1) }
            guard open.count > 1, let narrow = open.first(where: { widths[$0] < wishes[$0].word * tight }) else { break }
            close(narrow, at: wishes[narrow].word * tight)
        }
        return widths
    }

    func makeCache(subviews: Subviews) -> [Wish] {
        (0..<count).map { column in
            stride(from: column + 1, to: subviews.count, by: count + 1).reduce(into: Wish()) { wish, index in
                let line = subviews[index].sizeThatFits(.unspecified).width.rounded(.up)
                wish.line = max(wish.line, line)
                // Counted in letters, and letters are not all as wide.
                wish.word = max(wish.word, min(line, line * subviews[index][LongestWord.self] * 1.15))
            }
        }
    }

    private func frames(_ width: CGFloat, _ subviews: Subviews, _ wishes: [Wish]) -> (cells: [CGRect], height: CGFloat) {
        let widths = Self.widths(wishes, room: width - gap * CGFloat(max(0, count - 1)))
        var cells: [CGRect] = [], y: CGFloat = 0
        for start in stride(from: 0, to: subviews.count, by: count + 1) {
            cells.append(CGRect(x: 0, y: y, width: width, height: 1))
            var x: CGFloat = 0, tall: CGFloat = 0
            for column in 0..<count where start + 1 + column < subviews.count {
                let height = subviews[start + 1 + column].sizeThatFits(ProposedViewSize(width: widths[column], height: nil)).height
                cells.append(CGRect(x: x, y: y + pad, width: widths[column], height: height))
                x += widths[column] + gap
                tall = max(tall, height)
            }
            y += tall + 2 * pad
        }
        return (cells, y)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [Wish]) -> CGSize {
        let width = proposal.width ?? cache.map(\.line).reduce(0, +) + gap * CGFloat(max(0, count - 1))
        return CGSize(width: width, height: frames(width, subviews, cache).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [Wish]) {
        for (view, frame) in zip(subviews, frames(bounds.width, subviews, cache).cells) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }
}
