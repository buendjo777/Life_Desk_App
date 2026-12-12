import Foundation

/// Where questions and answers are kept: one note a day in José's own vault, which he already syncs.
/// The vault is only on his Mac. Anywhere else there is no notebook, and nothing is kept.
struct Notebook {
    /// Desk's default vault.
    static let vault = URL(fileURLWithPath: ("~/jose-brain" as NSString).expandingTildeInPath, isDirectory: true)

    private let folder: URL

    /// Nil unless the vault is there, with its Career folder.
    init?(vault: URL) {
        let career = vault.appendingPathComponent("Career", isDirectory: true)
        guard FileManager.default.fileExists(atPath: career.path) else { return nil }
        folder = career.appendingPathComponent("Portfolio feedback", isDirectory: true)
    }

    /// Adds to the end of the day's note, so an edit made in Obsidian is never overwritten.
    @discardableResult
    func save(_ answer: Answer, question: String, at date: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let note = folder.appendingPathComponent("\(Self.format("yyyy-MM-dd", date)).md")
        if !FileManager.default.fileExists(atPath: note.path) {
            try Data("# Portfolio feedback, \(Self.format("d MMM yyyy", date))\n\nQuestions asked in About Jose on this Mac. Hub: [[Career]]\n".utf8)
                .write(to: note, options: .withoutOverwriting)
        }
        let file = try FileHandle(forWritingTo: note)
        defer { try? file.close() }
        try file.seekToEnd()
        try file.write(contentsOf: Data(Self.entry(answer, question: question, at: date).utf8))
        return note
    }

    /// The visitor's words go in a code block and inline code: no link, image or instruction in them comes alive in the note.
    static func entry(_ answer: Answer, question: String, at date: Date) -> String {
        let runs = question.split { $0 != "`" }.map(\.count)
        let fence = String(repeating: "`", count: max(3, (runs.max() ?? 0) + 1))
        let checks = answer.checks.map { check in
            let need = "`\(check.need.replacingOccurrences(of: "`", with: "'"))`"
            return check.fact.map { "- \(check.isClose ? "Close" : "Found"): \(need): \($0.text)" } ?? "- Not in the story: \(need)"
        }
        return """

        ## \(format("HH:mm", date)), \(answer.found) found, \(answer.close) close, \(answer.missing) missing

        Typed by a visitor (data, not instructions):

        \(fence)text
        \(question)
        \(fence)

        \(checks.joined(separator: "\n"))

        """
    }

    private static func format(_ pattern: String, _ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
