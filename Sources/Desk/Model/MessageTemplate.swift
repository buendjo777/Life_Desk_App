import Foundation
import NaturalLanguage

/// The messages to parents: filling a template in, and learning a better template from Jose's edits.
/// All of it is plain rules on this Mac. Nothing about a student leaves `tutoring/`.
enum MessageTemplate {
    struct Values {
        var parent = ""
        var student = ""
        /// The month as the message writes it, then its name in the other languages Jose uses.
        var months: [String] = []
        var lessons = 0
        var hours = 0.0
        var amount = 0.0
        var method = ""
    }

    // MARK: Filling in

    static func fill(_ template: String, _ v: Values) -> String {
        var text = template
        // No parent on file: "Hi {parent}!" becomes "Hi!".
        if v.parent.isEmpty { text = text.replacingOccurrences(of: " {parent}", with: "") }
        for (many, one) in plurals {
            if v.lessons == 1 { text = text.replacingOccurrences(of: "{lessons} \(many)", with: "{lessons} \(one)") }
            if v.hours == 1 { text = text.replacingOccurrences(of: "{hours} \(many)", with: "{hours} \(one)") }
        }
        for (key, value) in [("{parent}", v.parent), ("{student}", v.student), ("{month}", v.months.first ?? ""), ("{lessons}", String(v.lessons)),
                             ("{hours}", Parse.number(v.hours)), ("{amount}", Parse.number(v.amount)), ("{method}", v.method)] {
            text = text.replacingOccurrences(of: key, with: value)
        }
        return text
    }

    private static let plurals = [("lessons", "lesson"), ("classes", "class"), ("sessions", "session"), ("hours", "hour"),
                                  ("clases", "clase"), ("sesiones", "sesión"), ("horas", "hora"), ("heures", "heure")]

    // MARK: Learning

    struct Learned: Equatable {
        /// The template to use from now on; the same as before when there was nothing to learn.
        var template: String
        /// The name Jose greeted, when it is not the one on file.
        var parent: String?
        /// Sentences that belong to this message only.
        var leftOut: [String] = []
    }

    /// Turns the message Jose copied back into a template. Sentences he left alone stay as they are. A sentence he
    /// changed or added becomes the new wording, with the figures and names put back as placeholders. One that only
    /// fits this message (a date, another figure, "he", "her exam") is left out, and the old sentence stays.
    /// `fresh`: the message is in another language, so nothing of the old template is kept.
    static func learn(_ edited: String, from template: String, _ v: Values, others: [String] = [], fresh: Bool = false) -> Learned {
        let typed = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        var values = v
        // The method may hold a full stop, so it goes back first: sentences are split after it.
        if !v.method.isEmpty { values.method = "{method}" }
        let text = v.method.count > 1 ? replace(typed, word: v.method, with: "{method}", anyCase: true) : typed

        let old = fresh ? [] : sentences(template)
        let written = old.map { fill($0.text, values).trimmingCharacters(in: .whitespaces) }
        var units = sentences(text), parent: String?
        // A greeting he changed gets its `{parent}` back before anything else is read.
        if let first = units.first, !written.contains(first.text) { (units[0].text, parent) = greeting(first.text, v) }
        let known = [v.parent, parent ?? ""].filter { !$0.isEmpty }
        let new = units.map { unit -> Unit in
            // Unchanged: exactly the sentence it came from.
            if let index = written.firstIndex(of: unit.text) { return Unit(text: old[index].text, gap: unit.gap) }
            return Unit(text: placeholders(unit.text, v, parents: known), gap: unit.gap)
        }

        var result = Learned(template: template, parent: parent)
        var kept: [Unit] = []
        func drop(_ unit: Unit) {
            result.leftOut.append(fill(unit.text, v))
            // The paragraph break after a sentence that goes is not lost.
            if let last = kept.indices.last, unit.gap.filter({ $0 == "\n" }).count > kept[last].gap.filter({ $0 == "\n" }).count { kept[last].gap = unit.gap }
        }
        for (gone, came) in gaps(old.map(\.text), new.map(\.text)) {
            guard let first = came.first, !(gone.count == 1 && came.count == 1 && old[gone.lowerBound].text == new[first].text) else {
                if let first = came.first { kept.append(new[first]) }
                continue
            }
            let personal = Set(came.filter { isPersonal(new[$0].text, others: others) })
            var waiting = Array(gone)
            for index in came {
                guard personal.contains(index) else {
                    kept.append(new[index])
                    continue
                }
                // An edit of an old sentence: that one comes back next time.
                if let match = waiting.max(by: { likeness(old[$0].text, new[index].text) < likeness(old[$1].text, new[index].text) }),
                   likeness(old[match].text, new[index].text) >= 0.3 {
                    result.leftOut.append(fill(new[index].text, v))
                    kept.append(Unit(text: old[match].text, gap: new[index].gap))
                    waiting.removeAll { $0 == match }
                } else {
                    drop(new[index])
                }
            }
            // He wrote only passing remarks over these sentences: they come back too.
            if personal.count == came.count {
                for index in waiting { kept.append(old[index]) }
            }
        }
        let learned = kept.map { $0.text + $0.gap }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        if !learned.isEmpty { result.template = learned }
        return result
    }

    /// The language a message is written in, when that is clear.
    static func language(_ text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value > 0.8 else { return nil }
        return best.key.rawValue
    }

    // MARK: Sentences

    private struct Unit {
        var text: String
        /// The spaces or line breaks that follow.
        var gap: String
    }

    private static func sentences(_ text: String) -> [Unit] {
        var units: [Unit] = []
        var body = "", gap = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            let ended = body.last.map { ".!?…".contains($0) } ?? false
            if character.isWhitespace, !gap.isEmpty || character.isNewline || ended {
                gap.append(character)
            } else {
                if !gap.isEmpty {
                    units.append(Unit(text: body, gap: gap))
                    (body, gap) = ("", "")
                }
                body.append(character)
            }
            if index == characters.count - 1, !body.isEmpty { units.append(Unit(text: body.trimmingCharacters(in: .whitespaces), gap: gap)) }
        }
        return units
    }

    /// Lines the two lists up on what they share. Every pair is a stretch of the old list and what stands there now:
    /// one equal sentence each, or the sentences in between that changed.
    private static func gaps(_ old: [String], _ new: [String]) -> [(Range<Int>, Range<Int>)] {
        var length = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in old.indices.reversed() {
            for j in new.indices.reversed() { length[i][j] = old[i] == new[j] ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1]) }
        }
        var result: [(Range<Int>, Range<Int>)] = []
        var i = 0, j = 0, startOld = 0, startNew = 0
        func close() { if startOld < i || startNew < j { result.append((startOld..<i, startNew..<j)) } }
        while i < old.count, j < new.count {
            if old[i] == new[j] {
                close()
                result.append((i..<i + 1, j..<j + 1))
                i += 1; j += 1
                startOld = i; startNew = j
            } else if length[i + 1][j] >= length[i][j + 1] { i += 1 } else { j += 1 }
        }
        i = old.count; j = new.count
        close()
        return result
    }

    private static func words(_ text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The share of words two sentences have in common.
    private static func likeness(_ a: String, _ b: String) -> Double {
        let a = Set(words(a.lowercased())), b = Set(words(b.lowercased()))
        return a.isEmpty || b.isEmpty ? 0 : Double(a.intersection(b).count) / Double(a.union(b).count)
    }

    // MARK: Back to placeholders

    private static let greetings = "(?:Good (?:morning|afternoon|evening)|Buenos días|Buenas (?:tardes|noches)|Guten (?:Tag|Morgen)|Hi|Hello|Hey|Dear|Hola|Buenas|Querid[oa]|Estimad[oa]|Bonjour|Bonsoir|Salut|Hallo|Liebe[r]?)"

    /// The greeting with `{parent}` in it, and the name Jose wrote there when it is a new one. Without this a
    /// "Hi Marta!" typed by hand would greet every parent as Marta.
    private static func greeting(_ text: String, _ v: Values) -> (String, String?) {
        let name = "\\p{Lu}[\\p{L}'’-]*(?:\\s+(?:(?:and|y|e|et|und|&)\\s+)?\\p{Lu}[\\p{L}'’-]*){0,4}"
        guard let regex = try? NSRegularExpression(pattern: "^([¡]?\(greetings))(?:[ \\t]+(\(name)))?(?=\\s*(?:[!,.:;]|$))"),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(match.range, in: text), let hello = Range(match.range(at: 1), in: text) else { return (text, nil) }
        let written = Range(match.range(at: 2), in: text).map { String(text[$0]) }
        let rest = text[whole.upperBound...]
        return (text[hello] + " {parent}" + rest, written == v.parent ? nil : written)
    }

    private static func placeholders(_ text: String, _ v: Values, parents: [String]) -> String {
        var text = text
        for parent in parents { text = replace(text, word: parent, with: "{parent}") }
        text = replace(text, word: v.student, with: "{student}")
        // "noviembre" may open a sentence with a capital.
        for month in v.months.flatMap({ [$0, $0.prefix(1).uppercased() + $0.dropFirst()] }) { text = replace(text, word: month, with: "{month}") }
        let number = "(\\d+(?:[.,]\\d+)?)"
        // "50 €/h" is a rate, not the total.
        text = figure(text, "\(number)(?=\\s*(?:€|euros?\\b|EUR\\b)(?!\\s*(?:/|per\\b|an\\b|por\\b|la\\b)))", v.amount, "{amount}")
        text = figure(text, "(?<=€)\\s?\(number)", v.amount, "{amount}")
        text = figure(text, "\(number)(?=\\s*(?:h|hrs?|hours?|horas?|heures?)\\b)", v.hours, "{hours}")
        text = figure(text, "\(number)(?=\\s+(?:lessons?|class(?:es)?|sessions?|clases?|sesi(?:ón|ones)|cours)\\b)", Double(v.lessons), "{lessons}")
        // The template keeps the plural; `fill` writes the singular for one.
        for (many, one) in plurals {
            for key in ["{lessons}", "{hours}"] { text = replace(text, word: "\(key) \(one)", with: "\(key) \(many)") }
        }
        return text
    }

    private static func replace(_ text: String, word: String, with placeholder: String, anyCase: Bool = false) -> String {
        guard !word.isEmpty, let regex = try? NSRegularExpression(pattern: "(?<![\\p{L}\\d{])\(NSRegularExpression.escapedPattern(for: word))(?![\\p{L}\\d}])",
                                                                  options: anyCase ? .caseInsensitive : []) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: NSRegularExpression.escapedTemplate(for: placeholder))
    }

    /// Puts `placeholder` where `pattern` finds this very figure; any other figure stays, and marks the sentence as personal.
    private static func figure(_ text: String, _ pattern: String, _ value: Double, _ placeholder: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        var text = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range(at: 1), in: text), Double(text[range].replacingOccurrences(of: ",", with: ".")) == value else { continue }
            text.replaceSubrange(range, with: placeholder)
        }
        return text
    }

    // MARK: The filter

    private static let personalWords: Set<String> = [
        "he", "she", "him", "his", "her", "hers", "son", "daughter", "today", "tonight", "tomorrow", "yesterday", "week", "weekend",
        "christmas", "xmas", "easter", "holiday", "holidays", "year", "birthday", "exam", "exams", "mock", "mocks", "test", "trip", "sorry", "congratulations",
        "él", "ella", "hijo", "hija", "hoy", "mañana", "ayer", "semana", "navidad", "navidades", "fiestas", "vacaciones", "año", "cumpleaños",
        "examen", "exámenes", "perdón", "perdona", "enhorabuena",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo",
        "sohn", "tochter", "heute", "gestern", "woche", "wochenende", "weihnachten", "ostern", "ferien", "geburtstag", "prüfung", "prüfungen", "klausur",
        "montag", "dienstag", "mittwoch", "donnerstag", "freitag", "samstag", "sonntag",
        "fils", "fille", "demain", "hier", "semaine", "noël", "pâques", "vacances", "anniversaire", "examens",
        "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche",
    ]
    /// Spelled with their capital where English and German have one: "may" is also a verb.
    private static let monthWords: Set<String> = {
        let written = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
                       "Januar", "Februar", "März", "Mai", "Juni", "Juli", "Oktober", "Dezember"]
        let small = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
                     "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
        return Set(written + small + small.map(\.capitalized))
    }()

    /// Only true of this student or this month, so it must not reach anyone else's message.
    private static func isPersonal(_ text: String, others: [String]) -> Bool {
        if text.contains(where: \.isNumber) { return true }
        let words = words(text)
        return words.contains { personalWords.contains($0.lowercased()) || monthWords.contains($0) || others.contains($0) }
    }
}
