import Foundation

/// The one place that decides what Desk may write, and writes it. One writer per file:
/// `agent/` belongs to the nightly run, so it is never written (nor `nini/`, the old Project mirror).
enum VaultWriter {
    static let tutoringFolder = "tutoring/"
    static let financeFolder = "finance/"

    /// Jose's own files: ticks in `TASKS.md`, the study file, the quant plan's progress note and `uni/*.md`; clicks in
    /// `desk/decisions.jsonl`; `tutoring/payments.csv` and the message templates; Finance's categories and budgets. Nothing else, in either mode.
    static func isWritable(_ path: String, studyFile: String?) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        // A plain relative path: no "", "." or ".." parts, so it cannot be spelled around the checks below.
        guard !isProtected(path), !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else { return false }
        if [VaultData.tasksFile, VaultData.quantProgressFile, VaultData.decisionsFile, VaultData.paymentsFile, VaultData.boardFile, VaultData.contactsBoardFile,
            VaultData.studentsFile, VaultData.tutoringContactsFile, VaultData.categoriesFile, VaultData.budgetsFile,
            VaultData.templateFile, VaultData.reminderTemplateFile].contains(path) { return true }
        if let studyFile, path == studyFile, path.hasSuffix(".md") { return true }
        if parts.count == 3, path.hasPrefix(VaultData.messagesFolder + "/"), path.hasSuffix(".md") { return true }
        return parts.count == 2 && parts[0] == "uni" && path.hasSuffix(".md")
    }

    /// The folders Desk never writes, whatever the letter case (the Mac's file system ignores case).
    static let protectedFolders: Set<String> = ["agent", "nini", ".git"]

    static func isProtected(_ path: String) -> Bool {
        guard let first = path.split(separator: "/", omittingEmptySubsequences: false).first else { return true }
        return protectedFolders.contains(first.lowercased())
    }

    /// `tutoring/` and `finance/` stay on the Mac: written to disk, never committed.
    static func isCommitted(_ path: String) -> Bool {
        let lower = path.lowercased()
        return !lower.hasPrefix(tutoringFolder) && !lower.hasPrefix(financeFolder) && !isProtected(path)
    }

    /// What Desk saves and sends to GitHub for him, whoever changed it: his notes. Not what stays on the Mac, not hidden
    /// files, and not code.
    static func isNote(_ path: String) -> Bool {
        let parts = path.lowercased().split(separator: "/")
        // "~$" is Word's mark of a document that is open.
        return path == ".gitignore" || canBeJoined(path) && !parts.contains { $0.hasPrefix(".") || $0.hasPrefix("~$") }
    }

    /// Two versions of it may be put together: notes, and also hidden settings such as Obsidian's.
    static func canBeJoined(_ path: String) -> Bool { isCommitted(path) && !isCode(path) && !path.lowercased().hasPrefix("private/") }

    /// The nightly run's own files and other scripts. They wait for a person: a new version of the run reads no email until
    /// it has passed its check.
    static func isCode(_ path: String) -> Bool {
        [".claude", "scripts", "tests"].contains(path.lowercased().split(separator: "/").first ?? "")
    }

    /// Live mode only. Demo never reaches this: its edits stay in memory.
    static func write(_ text: String, to path: String, in root: URL, studyFile: String?) throws {
        guard isWritable(path, studyFile: studyFile) else {
            throw Git.Failure(message: "Desk does not write \(path).")
        }
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // A symlinked folder must not lead the write out of the vault or into a protected folder.
        let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
        let folder = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        let inside = folder == rootPath || folder.hasPrefix(rootPath + "/")
        let relative = inside && folder != rootPath ? String(folder.dropFirst(rootPath.count + 1)) : ""
        guard inside, relative.isEmpty || !isProtected(relative) else {
            throw Git.Failure(message: "Desk does not write \(path): it resolves outside Jose's own files.")
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func commitMessage(for path: String) -> String {
        switch path {
        case VaultData.decisionsFile: "Desk: record a decision"
        default: "Desk: tick in \(path)"
        }
    }
}
