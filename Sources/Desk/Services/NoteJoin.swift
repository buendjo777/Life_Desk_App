import Foundation

/// Two versions of one note, this Mac's and GitHub's, put together over the version both came from (`nil`: there was none).
/// What only one side changed is taken as it is. Where both changed the same thing, both stay when that makes sense
/// (two new lines, two dated remarks), and this Mac's comes first; a single value can only be this Mac's.
enum NoteJoin {
    /// `nil` when it is no text: a picture or a PDF has no lines to put together.
    static func joined(path: String, mine: Data, base: Data?, theirs: Data) -> String? {
        guard let mine = plainText(mine), let theirs = plainText(theirs), let base = plainText(base ?? Data()) else { return nil }
        return path.lowercased().hasSuffix(".json") ? json(mine: mine, base: base, theirs: theirs)
            : text(mine: mine, base: base, theirs: theirs, isMarkdown: path.lowercased().hasSuffix(".md"))
    }

    private static func plainText(_ data: Data) -> String? {
        data.contains(0) ? nil : String(data: data, encoding: .utf8)
    }

    // MARK: Text, line by line

    static func text(mine: String, base: String, theirs: String, isMarkdown: Bool = true) -> String? {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("desk-join-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        // A mark no note contains.
        let size = 61
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, text) in [("mine", mine), ("base", base), ("theirs", theirs)] {
                try Data(text.utf8).write(to: folder.appendingPathComponent(name))
            }
            let result = try Command.run("/usr/bin/git", ["-C", folder.path, "merge-file", "-p", "--diff3", "--marker-size=\(size)", "mine", "base", "theirs"],
                                         timeout: Git.timeout)
            // The status is the number of places in conflict (127 at most), and 255 is a failure.
            guard !result.timedOut, (0...127).contains(result.status), let merged = String(data: result.out, encoding: .utf8) else { return nil }
            return settled(merged.components(separatedBy: "\n"), size: size, isMarkdown: isMarkdown).joined(separator: "\n")
        } catch {
            return nil
        }
    }

    /// Goes through git's answer and settles each place it could not decide.
    private static func settled(_ lines: [String], size: Int, isMarkdown: Bool) -> [String] {
        var out: [String] = [], sides: [[String]] = [], side: Int?
        for line in lines {
            func isMark(_ character: Character) -> Bool { line.hasPrefix(String(repeating: character, count: size)) }
            if isMark("<") {
                (sides, side) = ([[], [], []], 0)
            } else if side != nil, isMark("|") {
                side = 1
            } else if side != nil, isMark("=") {
                side = 2
            } else if side != nil, isMark(">") {
                let isFrontMatter = isMarkdown && out.first == "---" && !out.dropFirst().contains("---")
                out += settle(mine: sides[0], base: sides[1], theirs: sides[2], isFrontMatter: isFrontMatter, isMarkdown: isMarkdown)
                side = nil
            } else if let side {
                sides[side].append(line)
            } else {
                out.append(line)
            }
        }
        return out
    }

    /// One place that both sides changed. A line that either side added or rewrote stays, one that either side took out
    /// goes. An item of a checklist stays one item, ticked if either side ticked it, and so does a front matter key.
    static func settle(mine: [String], base: [String], theirs: [String], isFrontMatter: Bool, isMarkdown: Bool) -> [String] {
        if isFrontMatter, let a = mine.firstIndex(of: "---"), let b = theirs.firstIndex(of: "---") {
            // The end of the front matter is in here too: its keys and the text after it are two places.
            let c = base.firstIndex(of: "---") ?? base.endIndex
            func part(_ range: (([String], Int) -> [String]), _ inside: Bool) -> [String] {
                settle(mine: range(mine, a), base: range(base, c), theirs: range(theirs, b), isFrontMatter: inside, isMarkdown: isMarkdown)
            }
            return part({ Array($0.prefix($1)) }, true) + ["---"] + part({ Array($0.dropFirst($1 + 1)) }, false)
        }
        func isBlank(_ line: String?) -> Bool { line?.allSatisfy(\.isWhitespace) ?? false }
        let before = Set(base), here = Set(mine), there = Set(theirs)
        /// GitHub's line about the same thing: the same item, or the same key with the lines of its value.
        func twin(_ line: String) -> [String] {
            let title = check(line)?.title, key = isFrontMatter ? key(line) : nil
            guard title != nil || key != nil, let i = theirs.firstIndex(where: { title == nil ? self.key($0) == key : check($0)?.title == title }) else { return [] }
            return [theirs[i]] + theirs[(i + 1)...].prefix { key != nil && $0.first?.isWhitespace == true }
        }
        var taken: Set<String> = []
        var out = mine.flatMap { line -> [String] in
            if isBlank(line) || !before.contains(line) || there.contains(line) { return [line] }
            // Only GitHub's side touched this line: its new version stands in the same place, or the line is gone.
            let new = twin(line)
            taken.formUnion(new)
            return new
        }
        var added: [String] = [], blankBefore = false, dropsIndented = false
        for line in theirs {
            if isBlank(line) {
                if added.isEmpty { blankBefore = true } else if !isBlank(added.last) { added.append("") }
                continue
            }
            if dropsIndented, line.first?.isWhitespace == true { continue }
            dropsIndented = false
            guard !before.contains(line), !here.contains(line), !taken.contains(line) else { continue }
            if let item = check(line), let i = out.firstIndex(where: { check($0)?.title == item.title }) {
                if item.done { out[i] = line }
                continue
            }
            if isFrontMatter, let key = key(line), out.contains(where: { self.key($0) == key }) {
                // Its value may go on in the lines below it.
                dropsIndented = true
                continue
            }
            added.append(line)
        }
        while isBlank(added.last) { added.removeLast() }
        let endsBlank = isMarkdown && (isBlank(mine.last) || isBlank(theirs.last))
        if let first = added.first, let last = out.last(where: { !isBlank($0) }) {
            while isBlank(out.last) { out.removeLast() }
            // Two paragraphs stay two; two items of a list or two rows of a table stay together.
            if isMarkdown, !isFrontMatter, blankBefore || (isProse(first) && isProse(last)) { out.append("") }
        }
        out += added
        if endsBlank, !out.isEmpty, !isBlank(out.last) { out.append("") }
        return out
    }

    private static func check(_ line: String) -> (title: String, done: Bool)? {
        guard let match = line.wholeMatch(of: /\s*[-*+] \[([ xX])\] (.+?)\s*/) else { return nil }
        return (String(match.2), match.1 != " ")
    }

    private static func key(_ line: String) -> String? { line.prefixMatch(of: /([A-Za-z_][\w-]*):(?:\s|$)/).map { String($0.1) } }

    private static func isProse(_ line: String) -> Bool { line.prefixMatch(of: /\s*(?:[-*+] |\d+[.)] |[|#>]|```)|\s{2,}/) == nil }

    // MARK: JSON, value by value

    static func json(mine: String, base: String, theirs: String) -> String? {
        guard let here = JSONText(mine) else { return JSONText(theirs) == nil ? nil : theirs }
        guard let there = JSONText(theirs), let joined = value(here, JSONText(base), there) else { return mine }
        let sorted = here.written(sortedKeys: true) == mine.trimmingCharacters(in: .newlines)
        return joined.written(sortedKeys: sorted) + "\n"
    }

    /// `nil` stands for "not there": taken out, or never written.
    private static func value(_ mine: JSONText?, _ base: JSONText?, _ theirs: JSONText?) -> JSONText? {
        if mine == theirs || theirs == base { return mine }
        if mine == base { return theirs }
        switch (mine, theirs) {
        case let (.object(a)?, .object(b)?):
            let keys = a.map(\.key) + b.map(\.key).filter { key in !a.contains { $0.key == key } }
            return .object(keys.compactMap { key in
                value(mine?.member(key), base?.member(key), theirs?.member(key)).map { .init(key: key, value: $0) }
            })
        case let (.list(a)?, .list(b)?):
            guard case .list(let c) = base ?? .list([]) else { return mine }
            return .list(list(a, c, b))
        case let (.string(a)?, .string(b)?):
            // Both only added to it, as the scan and the audit add dated remarks to an opening's notes.
            guard let c = base?.text, a.hasPrefix(c), b.hasPrefix(c), !a.dropFirst(c.count).contains(b.dropFirst(c.count)) else { return mine }
            return .string(a + b.dropFirst(c.count))
        default:
            return mine ?? theirs
        }
    }

    private static func list(_ mine: [JSONText], _ base: [JSONText], _ theirs: [JSONText]) -> [JSONText] {
        guard let a = numbered(mine), let c = numbered(base), let b = numbered(theirs) else {
            guard (mine + base + theirs).allSatisfy({ if case .object = $0 { false } else if case .list = $0 { false } else { true } }) else { return mine }
            return mine.filter { theirs.contains($0) || !base.contains($0) } + theirs.filter { !mine.contains($0) && !base.contains($0) }
        }
        let here = Dictionary(uniqueKeysWithValues: a), before = Dictionary(uniqueKeysWithValues: c), there = Dictionary(uniqueKeysWithValues: b)
        var out: [JSONText] = [], more: [JSONText] = []
        for (id, entry) in a {
            if before[id] == nil, let other = there[id], !isSame(entry, other) {
                // Two new entries that got the same number on the two sides.
                out.append(entry)
                more.append(other)
            } else if there[id] == nil, let old = before[id] {
                if entry.member("status") != old.member("status") { out.append(entry) }
            } else {
                out.append(value(entry, before[id], there[id]) ?? entry)
            }
        }
        for (id, entry) in b where here[id] == nil {
            // Taken out on this Mac: it stays out, unless its status moved on GitHub.
            if let old = before[id], entry.member("status") == old.member("status") { continue }
            more.append(entry)
        }
        return renumbered(out + more)
    }

    /// Each entry under its `id`; `nil` when one has none. The second entry with the same id is "id#2".
    private static func numbered(_ list: [JSONText]) -> [(String, JSONText)]? {
        var seen: [String: Int] = [:], out: [(String, JSONText)] = []
        for entry in list {
            guard let id = entry.member("id")?.text else { return nil }
            seen[id, default: 0] += 1
            out.append((seen[id] == 1 ? id : "\(id)#\(seen[id] ?? 0)", entry))
        }
        return out
    }

    private static func isSame(_ one: JSONText, _ other: JSONText) -> Bool {
        for key in ["url", "title", "name", "company"] {
            if let a = one.member(key)?.text, let b = other.member(key)?.text { return a == b }
        }
        return true
    }

    /// One number, one entry: a status is set by its number. `tidy` in `scripts/check_openings.py` counts the same way.
    private static func renumbered(_ list: [JSONText]) -> [JSONText] {
        var used = Set(list.compactMap { $0.member("id")?.text }), seen: Set<String> = []
        return list.map { entry in
            guard case .object(var members) = entry, let i = members.firstIndex(where: { $0.key == "id" }), let id = members[i].value.text,
                  !seen.insert(id).inserted else { return entry }
            let stem = id.lastIndex(of: "-").map { String(id[..<$0]) } ?? id
            let new = (1...).lazy.map { "\(stem)-\($0)" }.first { !used.contains($0) } ?? id
            used.insert(new)
            seen.insert(new)
            members[i].value = .string(new)
            return .object(members)
        }
    }
}
