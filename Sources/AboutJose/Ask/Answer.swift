import Foundation
import NaturalLanguage

/// One line of the story the AI may point at.
struct Fact: Equatable {
    let chapter: Chapter
    let text: String
    /// How the AI points at it: the first words of the line.
    var label: String { text.split(separator: " ").prefix(6).joined(separator: " ") }
}

extension Story {
    /// The lines the AI chooses from, in reading order. Every one is made of the story's own words.
    var facts: [Fact] {
        var all: [Fact] = []
        func add(_ chapter: Chapter, _ lines: [String]) { all += lines.map { Fact(chapter: chapter, text: $0) } }
        func items(_ items: [Item]) -> [String] { items.map { "\($0.title): \($0.detail)" } }

        add(.opening, [opening.line, opening.degree])
        add(.opening, opening.languages.map { "\($0.name): \($0.level)" })
        add(.opening, opening.lived.compactMap { place in place.unit.map { "Lived in \(place.place), \(place.caption): \(place.value) \($0)" } })
        add(.thesis, [thesis.context, thesis.finding])
        add(.thesis, thesis.stations.map { "\($0.title): \($0.detail)" } + [thesis.classifier.baseline])
        for project in icai.projects {
            add(.icai, ["\(project.title). \(project.summary) \(project.tools.joined(separator: ", "))."] + items(project.facts))
        }
        add(.desk, [desk.summary])
        add(.tutoring, [tutoring.headline] + items(tutoring.facts))
        add(.next, next.goals.map { "\($0.title), \($0.value): \($0.detail)" })
        return all
    }
}

/// What a visitor asked for, and the line of the story that shows each thing.
struct Answer: Equatable {
    struct Check: Equatable {
        let need: String
        /// Nil when the story does not say.
        let fact: Fact?
        /// The line only comes near: "German: C1" for "German C2", or a pick of the AI with few words in common.
        var isClose = false
    }

    let checks: [Check]
    var found: Int { checks.count - close - missing }
    var close: Int { checks.filter(\.isClose).count }
    var missing: Int { checks.filter { $0.fact == nil }.count }
}

extension Answer {
    /// The AI lists what the visitor wants (`needs`), and picks a line where words alone do not settle it (`pick`).
    /// Everything it says is checked here:
    /// - A need the visitor never wrote is dropped.
    /// - Names ("PLC", "German") are looked up in the story word for word. The AI is not asked.
    /// - A line counts as found only when it has the names, or most of the words, and every number, level and month.
    ///   Otherwise it is the closest line, and the answer says so.
    init(needs: [String], question: String, facts: [Fact], name: String = "",
         pick: (String) async throws -> Fact?, progress: @MainActor (Answer) -> Void = { _ in }) async rethrows {
        // By their first letters: the AI sometimes misspells a word it copies.
        func stems(_ words: Set<String>) -> Set<String> { Set(words.map { String($0.prefix(4)) }) }
        let asked = stems(Self.words(question))
        let names = Self.names(in: question).subtracting(Self.words(name))
        let lines = facts.map { (fact: $0, words: Self.words($0.text, all: true)) }
        var seen = Set<String>()
        var checks: [Check] = []
        // "MATLAB and Python" is two needs, so the one that is missing shows.
        for part in needs.flatMap({ $0.split(separator: #/[,;]\s|\s(?:and|y|und|&)\s/#) }) {
            let need = part.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let words = Self.words(need)
            let all = Self.words(need, all: true)
            let named = all.intersection(names)
            let exact = all.filter(Self.isExact)
            // Mostly the visitor's own words, and not already covered.
            guard Self.most(of: stems(words), in: asked), !(named.isEmpty ? words : named.union(exact)).isSubset(of: seen) else { continue }
            seen.formUnion(all)

            var line = lines.first { words.isSubset(of: $0.words) }
            if line == nil, named.isEmpty {
                let picked = try await pick(need)
                line = lines.first { $0.fact == picked }
            } else if line == nil {
                line = lines.max { named.intersection($0.words).count < named.intersection($1.words).count }
                if let words = line?.words, named.isDisjoint(with: words) { line = nil }
            }
            if let line {
                let either = need.contains(#/\/|\s(?:or|o|oder)\s/#)
                let matches = named.isEmpty ? Self.most(of: words, in: line.words) : named.isSubset(of: line.words) || either
                checks.append(Check(need: need, fact: line.fact, isClose: !(matches && exact.isSubset(of: line.words))))
            } else {
                checks.append(Check(need: need, fact: nil))
            }
            await progress(Answer(checks: checks))
        }
        self.init(checks: checks)
    }

    private static func most(of some: Set<String>, in all: Set<String>) -> Bool {
        2 * some.intersection(all).count > some.count
    }

    private static let digits = ["two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10"]
    private static let months = Set(DateFormatter().englishMonths.map { fold($0) })

    /// Numbers, levels such as "C1", and months.
    private static func isExact(_ word: String) -> Bool {
        months.contains(word) || word.contains(where: \.isNumber) && word.filter(\.isLetter).count < 2
    }

    private static func fold(_ text: some StringProtocol) -> String {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return digits[plain] ?? plain
    }

    /// Each word, and whether it opens a sentence or a line.
    private static func tokens(_ text: String) -> [(text: String, opens: Bool)] {
        text.matches(of: #/[\p{L}\p{N}][\p{L}\p{N}+#]*/#).map { match in
            let before = text[..<match.range.lowerBound].last { $0 != " " && $0 != "\t" }
            return (String(match.output), before.map { $0.isNewline || ".!?:;•*-–¿¡".contains($0) } ?? true)
        }
    }

    /// The words that carry meaning: four letters or more, or short ones with a capital or a digit, such as "PLC" or "C1".
    private static func words(_ text: String, all: Bool = false) -> Set<String> {
        Set(tokens(text).map(\.text).filter { all || $0.count >= 4 || $0.contains { $0.isUppercase || $0.isNumber } }.map { fold($0) })
    }

    /// Words all in capitals, and those with a capital in the middle of a sentence, except in German, where every noun has one.
    /// C and R are the only single letters worth looking up.
    private static func names(in text: String) -> Set<String> {
        let tokens = tokens(text)
        let german = NLLanguageRecognizer.dominantLanguage(for: text) == .german
        return Set(tokens.filter { token in
            guard token.text.first?.isUppercase == true, token.text.count > 1 || "CR".contains(token.text) else { return false }
            return !token.text.contains(where: \.isLowercase) || !german && (!token.opens || tokens.count <= 3)
        }.map { fold($0.text) }.filter { !isExact($0) })
    }
}

private extension DateFormatter {
    var englishMonths: [String] {
        locale = Locale(identifier: "en_GB")
        return monthSymbols
    }
}
