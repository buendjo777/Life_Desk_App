import Foundation

/// A piece of one of his notes, for `NoteBlocks` to draw. The words may still hold bold, code and links.
enum NoteBlock: Hashable {
    enum Mark: Hashable { case dot, number(String), box(Bool) }

    case heading(Int, String)
    /// A line of a list, `depth` levels in.
    case line(Mark, depth: Int, String)
    case table(header: [String], rows: [[String]])
    case quote(String)
    case code(String)
    case text(String)
}

/// A note is read as what stands before its first `##` and then heading by heading.
struct NoteSection: Hashable {
    /// `nil`: the start of the note.
    var title: String?
    var blocks: [NoteBlock] = []

    /// It only names other notes, one a line.
    var isIndex: Bool {
        !blocks.isEmpty && blocks.allSatisfy { block in
            switch block {
            case .table(_, let rows): !rows.isEmpty && rows.allSatisfy { $0.first?.contains("[[") == true }
            case .line(_, _, let text): text.contains("[[")
            default: false
            }
        }
    }
}

extension Parse {
    /// The headings of one level, in their order.
    static func headings(_ text: String, level: Int) -> [String] {
        guard text.contains("#") else { return [] }
        return splitLines(text).compactMap { heading($0, level: level).map(bare) }
    }

    /// A title as plain words, since it is drawn as it is: without the marks of bold and code, and with the words of a link alone.
    private static func bare(_ title: String) -> String {
        plainWikilinks(title).replacing(/\[([^\[\]\n]*)\]\([^()\n]*\)/) { String($0.1) }
            .replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
    }

    /// The part a link to a heading leads to: the `##` of that name, or the one that heading stands in. `nil`: the note has no such heading.
    static func part(_ heading: String, of text: String) -> String? {
        func key(_ title: String) -> String { nameKey(bare(title)).filter { $0.isLetter || $0.isNumber } }
        // `[[Note#Books#Free ones]]` names the way there. The last is where it ends.
        let name = key(heading.components(separatedBy: "#").last ?? heading), sections = note(text)
        return (sections.first { $0.title.map(key) == name } ?? sections.first { section in
            section.blocks.contains { if case .heading(_, let title) = $0 { key(title) == name } else { false } }
        })?.title
    }

    /// The words of a paragraph that stands wholly in italics: a remark on the note, such as who wrote it. `nil`: it is not one.
    static func aside(_ text: String) -> String? {
        guard text.count > 2, let mark = text.first, mark == "*" || mark == "_", text.last == mark else { return nil }
        let words = text.dropFirst().dropLast()
        return words.contains(mark) ? nil : String(words)
    }

    /// One of his notes, cut into sections. Its own title goes: the page has it already. So do the codes at the end of the ticks.
    static func note(_ text: String) -> [NoteSection] {
        let all = splitLines(text), lines = Array(all[frontMatter(all).bodyStart...])
        var sections = [NoteSection()], words: [String] = [], quoted: [String] = []
        func add(_ block: NoteBlock) { sections[sections.count - 1].blocks.append(block) }
        func flush() {
            // A line break of his is one on the page too, as in Obsidian.
            if !words.isEmpty { add(.text(words.joined(separator: "\n"))) }
            if !quoted.isEmpty { add(.quote(quoted.joined(separator: "\n"))) }
            (words, quoted) = ([], [])
        }
        var index = 0
        while index < lines.count {
            let raw = lines[index], line = withoutCode(raw.trimmingCharacters(in: .whitespaces))
            index += 1
            if line.hasPrefix("```") {
                flush()
                let end = lines[index...].firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") } ?? lines.count
                add(.code(lines[index..<end].joined(separator: "\n")))
                index = min(end + 1, lines.count)
            } else if line.isEmpty || isRule(line) {
                flush()
            } else if let heading = anyHeading(line) {
                flush()
                if heading.level == 2 {
                    sections.append(.init(title: bare(heading.text)))
                } else if heading.level > 1 || sections.count > 1 || !sections[0].blocks.isEmpty {
                    add(.heading(heading.level, heading.text))
                }
            } else if line.hasPrefix("|") {
                flush()
                let end = lines[index...].firstIndex { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("|") } ?? lines.count
                let rows = ([line] + lines[index..<end].map { $0.trimmingCharacters(in: .whitespaces) }).map(cells)
                index = end
                let body = rows.dropFirst().filter { !$0.allSatisfy(isRuleCell) }
                add(.table(header: rows[0], rows: body.map { row in rows[0].indices.map { $0 < row.count ? row[$0] : "" } }))
            } else if line.hasPrefix(">") {
                if !words.isEmpty { flush() }
                quoted.append(line.drop { $0 == ">" }.trimmingCharacters(in: .whitespaces))
            } else if let item = listLine(raw) {
                flush()
                add(item)
            } else if words.isEmpty, quoted.isEmpty, raw.first?.isWhitespace == true, case .line(let mark, let depth, let before) = sections[sections.count - 1].blocks.last {
                // It goes on with the line of the list above it.
                sections[sections.count - 1].blocks[sections[sections.count - 1].blocks.count - 1] = .line(mark, depth: depth, before + "\n" + line)
            } else {
                if !quoted.isEmpty { flush() }
                words.append(line)
            }
        }
        flush()
        return sections.filter { $0.title != nil || !$0.blocks.isEmpty }
    }

    /// `- one`, `2. two`, `- [x] three`, each as deep as it is moved in: a tab, or two to four spaces, is a level.
    private static func listLine(_ raw: String) -> NoteBlock? {
        let indent = raw.prefix(while: \.isWhitespace).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let depth = min(3, (indent + 2) / 4), line = withoutCode(raw.trimmingCharacters(in: .whitespaces))
        if let box = checkbox(line) { return .line(.box(box.done), depth: depth, box.title) }
        if let first = line.first, "-*+".contains(first), line.dropFirst().first == " " {
            return .line(.dot, depth: depth, line.dropFirst(2).trimmingCharacters(in: .whitespaces))
        }
        let digits = line.prefix(while: \.isNumber), rest = line.dropFirst(digits.count)
        guard !digits.isEmpty, digits.count < 4, rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        return .line(.number(String(digits)), depth: depth, rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }

    private static func isRule(_ line: String) -> Bool {
        guard line.count > 2, let first = line.first, "-*_".contains(first) else { return false }
        return line.allSatisfy { $0 == first || $0 == " " }
    }

    /// Without the code of a tick or of a block at its end: "First draft ^w01-a" → "First draft".
    private static func withoutCode(_ line: String) -> String {
        guard let code = lineCode(line), code.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return line }
        return line.dropLast(code.count + 1).trimmingCharacters(in: .whitespaces)
    }

    /// A cell of the line under a table's first row: `---`, `:-:`.
    private static func isRuleCell(_ cell: String) -> Bool { cell.contains("-") && cell.allSatisfy { "-:".contains($0) } }

    /// The cells of a table's row. In a link the bar is written `\|`, and that one does not part two cells.
    private static func cells(_ line: String) -> [String] {
        let bar = "\u{1}"
        var row = line.replacingOccurrences(of: "\\|", with: bar)
        row.removeFirst()
        if row.last == "|" { row.removeLast() }
        return row.components(separatedBy: "|").map { $0.replacingOccurrences(of: bar, with: "|").trimmingCharacters(in: .whitespaces) }
    }

    /// Links between notes as links the pop-up opens: `[[Quant tests#Mock interviews|mocks]]` → "mocks", to the address `desk-note:…`.
    static func linkingNotes(_ text: String) -> String {
        guard text.contains("[[") else { return text }
        return text.replacing(/!?\[\[([^\[\]\n]+?)\]\]/) { match -> String in
            var target = String(match.1)
            let label = plainWikilinks("[[\(target)]]")
            if let bar = target.firstIndex(of: "|") { target = String(target[..<bar]) }
            if target.hasSuffix("\\") { target.removeLast() }
            guard let address = target.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return label }
            return "[\(label)](\(noteScheme):\(address))"
        }
    }

    static let noteScheme = "desk-note"

    /// The note an address of `linkingNotes` names, or a plain path such as `Quant%20tests.md`. `nil`: it goes somewhere else.
    static func noteTarget(_ url: URL) -> String? {
        guard url.scheme == nil || url.scheme == noteScheme else { return nil }
        return (url.scheme == nil ? url.relativeString : String(url.absoluteString.dropFirst(noteScheme.count + 1))).removingPercentEncoding
    }
}
