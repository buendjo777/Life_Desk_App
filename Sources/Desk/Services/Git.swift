import Foundation

/// Runs `/usr/bin/git` in the vault with Jose's existing credentials. The only network access Desk has.
struct Git: Sendable {
    let root: URL
    static let timeout: TimeInterval = 90

    /// A vault that is a plain folder is never touched with git, so a Mac without git is never asked to install it.
    var isRepo: Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path) }
    /// A repository with nowhere to push: Desk commits, and leaves pull and push alone.
    var hasRemote: Bool {
        !((try? run(["remote"])) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    struct Failure: Error, LocalizedError {
        let message: String
        var errorDescription: String? { message }

        /// The Mac could not reach GitHub, as happens for a few seconds after it wakes: worth another try.
        /// "The requested URL returned error: 403" is GitHub answering no, so trying again changes nothing.
        var isOffline: Bool {
            let text = message.lowercased()
            guard !text.contains("returned error: 4") else { return false }
            return ["could not resolve host", "unable to access", "failed to connect", "couldn't connect", "connection", "network is", "timed out"]
                .contains { text.contains($0) }
        }
    }

    @discardableResult
    func run(_ arguments: [String]) throws -> String { String(data: try output(arguments, merged: true), encoding: .utf8) ?? "" }

    /// Only what git answers, without its warnings and byte for byte: lists of names, and what is in a file.
    func data(_ arguments: [String]) throws -> Data { try output(arguments, merged: false) }

    /// The names in an answer to a command with `-z`.
    func names(_ arguments: [String]) throws -> [String] { String(decoding: try data(arguments), as: UTF8.self).split(separator: "\0").map(String.init) }

    private func output(_ arguments: [String], merged: Bool) throws -> Data {
        var environment = ProcessInfo.processInfo.environment
        // Never stop to ask for a password: a missing credential is a failure, shown in the banner.
        environment["GIT_TERMINAL_PROMPT"] = "0"
        let result: Command.Output
        do {
            // A git that waits for a passphrase or a dead network must not block the queue for ever.
            result = try Command.run("/usr/bin/git", ["-C", root.path] + arguments, environment: environment, merged: merged, timeout: Self.timeout)
        } catch {
            throw Failure(message: "git could not start: \(error.localizedDescription)")
        }
        guard !result.timedOut else {
            throw Failure(message: "git \(arguments.first ?? "") timed out after \(Int(Self.timeout)) s")
        }
        guard result.status == 0 else {
            let lines = String(decoding: merged ? result.out : result.err, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
            let reason = lines.last { $0.hasPrefix("fatal:") || $0.hasPrefix("error:") } ?? lines.last ?? "exit \(result.status)"
            throw Failure(message: "git \(arguments.first { !$0.hasPrefix("-") } ?? ""): \(reason)")
        }
        return result.out
    }

    /// Why git must not be touched now: another tool's merge, rebase or command is under way, or HEAD is
    /// off a branch. Obsidian Git works in the same vault, so Desk waits instead of finishing or aborting it.
    func busyReason() -> String? {
        let gitDir = root.appendingPathComponent(".git")
        let markers = [("rebase-merge", "a rebase"), ("rebase-apply", "a rebase"), ("MERGE_HEAD", "a merge"),
                       ("CHERRY_PICK_HEAD", "a cherry-pick"), ("index.lock", "another git command")]
        for (name, what) in markers where FileManager.default.fileExists(atPath: gitDir.appendingPathComponent(name).path) {
            return "The vault is in the middle of \(what) (Obsidian Git or Terminal), so Desk didn't sync. Finish it there, then press ⌘R."
        }
        if (try? run(["symbolic-ref", "-q", "HEAD"])) == nil {
            return "The vault's HEAD is not on a branch, so Desk didn't sync. Check out main, then press ⌘R."
        }
        return nil
    }
}

/// What a sync could not bring into step by itself, and what it put together.
struct SyncReport: Equatable, Sendable {
    enum Reason: Sendable {
        /// The nightly run's files and other scripts wait for a person.
        case code
        /// More than GitHub takes in one piece.
        case tooBig
        /// JSON that no program could read.
        case broken
        /// One of many notes that vanished at once.
        case gone
    }

    struct Left: Hashable, Sendable {
        let path: String
        let reason: Reason
    }

    /// Changed on this Mac, and not sent to GitHub.
    var left: [Left] = []
    /// Notes that were changed on both sides, and now hold both versions.
    var joined: [String] = []
    /// A note was changed a moment ago and may still be being written: it goes out once it is still.
    var isFresh = false

    func paths(_ reason: Reason) -> [String] { left.filter { $0.reason == reason }.map(\.path) }
}

/// The vault's git queue: one operation at a time, off the main thread.
///
/// It keeps the vault in step by itself. Whoever changed a note on this Mac (Jose, Obsidian, Claude), the next sync saves it
/// and sends it to GitHub, and two versions of one note are put together, so nothing waits for Obsidian to be open and one
/// file changed on both sides no longer stops all the others.
actor VaultGit {
    private let git: Git
    private var left: [SyncReport.Left] = []
    private var isFresh = false
    /// Notes put together and not told yet: a sync that joined them may still have failed at the push.
    private var joined: [String] = []

    /// A note still being written is left alone until it has been untouched for this long.
    static let quiet: TimeInterval = 3 * 60
    /// More notes than this vanishing at once is more likely an accident than a wish.
    static let fewGone = 10
    static let biggestFile = 20_000_000

    init(root: URL) { git = Git(root: root) }

    /// Launch, every 15 minutes and ⌘R (`byHand`: also the notes changed a moment ago). Saves the notes, brings in what is new on
    /// GitHub and sends what is new here.
    @discardableResult
    func pull(byHand: Bool = false) throws -> SyncReport { try sync(quiet: byHand ? 0 : Self.quiet) }

    /// His answer about notes that vanished: they come back from the last commit, or they go on GitHub too.
    @discardableResult
    func settleGone(bringBack: Bool) throws -> SyncReport {
        try ensureFree()
        if bringBack {
            let gone = try changes().filter { $0.isGone && VaultWriter.isNote($0.path) }.map(\.path)
            if !gone.isEmpty { try onPaths(["checkout", "HEAD"], gone) }
        }
        return try sync(quiet: 0, sendsRemovals: !bringBack)
    }

    private func sync(quiet: TimeInterval, sendsRemovals: Bool = false) throws -> SyncReport {
        left = []
        guard git.isRepo else { return told() }
        // Checked before anything else: another tool's rebase is left alone even in a vault with no remote.
        try ensureFree()
        // A note that can't be saved must not keep out what is new on GitHub: the problem is told at the end.
        var problem: Error?
        do { try saveNotes(quiet: quiet, sendsRemovals: sendsRemovals) } catch { problem = error }
        if git.hasRemote {
            try git.run(["fetch"])
            try makeRoom()
            if try count("@{u}..HEAD") > 0 {
                try rebaseAndPush()
            } else {
                // A fast-forward never touches files that another tool has staged.
                try git.run(["merge", "--ff-only", "@{u}"])
            }
        }
        if let problem { throw problem }
        return told()
    }

    private func told() -> SyncReport {
        defer { joined = [] }
        return SyncReport(left: left, joined: joined, isFresh: isFresh)
    }

    private func ensureFree() throws {
        if let reason = git.busyReason() { throw Git.Failure(message: reason) }
    }

    private func count(_ range: String) throws -> Int {
        Int(try git.run(["rev-list", "--count", range]).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    /// Runs a git command on these files and no others: names with a star in them, and any number of them.
    private func onPaths(_ command: [String], _ paths: [String]) throws {
        let list = FileManager.default.temporaryDirectory.appendingPathComponent("desk-paths-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: list) }
        try Data(paths.joined(separator: "\0").utf8).write(to: list)
        try git.run(["--literal-pathspecs"] + command + ["--pathspec-from-file=\(list.path)", "--pathspec-file-nul"])
    }

    // MARK: Saving the notes

    private struct Change {
        let path: String
        let isGone: Bool
        let isNew: Bool
    }

    /// GitHub, and with it the morning run, lacks something of his: a note that changed, or a commit that was never sent.
    /// git is asked, on quitting and before sleep, since a note can also change while a sync runs.
    static func hasUnsent(_ root: URL, besides left: Set<String>) -> Bool {
        let git = Git(root: root)
        guard git.isRepo, git.hasRemote else { return false }
        if let ahead = try? git.run(["rev-list", "--count", "@{u}..HEAD"]), Int(ahead.trimmingCharacters(in: .whitespacesAndNewlines)) != 0 { return true }
        return ((try? changes(git)) ?? []).contains { VaultWriter.isNote($0.path) && !left.contains($0.path) }
    }

    private func changes() throws -> [Change] { try Self.changes(git) }

    /// What differs from the last commit. A file that another tool is taking out of git, but not off the disk, is that tool's business.
    private static func changes(_ git: Git) throws -> [Change] {
        try git.names(["status", "--porcelain=v1", "-z", "--no-renames", "--untracked-files=all"]).compactMap { entry in
            let state = entry.prefix(2), path = String(entry.dropFirst(3))
            guard !path.hasSuffix("/") else { return nil }
            if state.contains("U") || state == "AA" || state == "DD" {
                throw Git.Failure(message: "\(path) holds two versions that git could not put together. Keep the right one, commit it, then press ⌘R.")
            }
            let isThere = (try? FileManager.default.attributesOfItem(atPath: git.root.appendingPathComponent(path).path)) != nil
            if state.contains("D") { return isThere || state.contains("A") ? nil : Change(path: path, isGone: true, isNew: false) }
            return Change(path: path, isGone: false, isNew: state == "??" || state.contains("A"))
        }
    }

    /// Commits the notes that changed, in one commit, and notes down what stays behind.
    /// `also`: hidden files that GitHub changed too, which are otherwise left to the tool they belong to.
    private func saveNotes(quiet: TimeInterval, sendsRemovals: Bool = false, also: Set<String> = []) throws {
        left = []
        isFresh = false
        let changes = try changes()
        for change in changes where VaultWriter.isCode(change.path) { left.append(.init(path: change.path, reason: .code)) }
        let notes = changes.filter { VaultWriter.isNote($0.path) || also.contains($0.path) }
        let gone = notes.filter(\.isGone)
        let holdsBack = !sendsRemovals && gone.count - notes.filter(\.isNew).count > Self.fewGone
        if holdsBack { left += gone.map { .init(path: $0.path, reason: .gone) } }
        var ready = holdsBack ? [] : gone.map(\.path)
        for note in notes where !note.isGone {
            let file = git.root.appendingPathComponent(note.path)
            let facts = try? FileManager.default.attributesOfItem(atPath: file.path)
            if let changed = facts?[.modificationDate] as? Date, abs(changed.timeIntervalSinceNow) < quiet {
                isFresh = true
                continue
            }
            if let size = facts?[.size] as? Int, size > Self.biggestFile {
                left.append(.init(path: note.path, reason: .tooBig))
            } else if note.path.lowercased().hasSuffix(".json"),
                      (try? JSONSerialization.jsonObject(with: Data(contentsOf: file), options: .fragmentsAllowed)) == nil {
                left.append(.init(path: note.path, reason: .broken))
            } else {
                ready.append(note.path)
            }
        }
        guard !ready.isEmpty else { return }
        try onPaths(["add", "-A"], ready)
        try onPaths(["commit", "-q", "-m", Self.message(ready)], ready)
    }

    /// "Notes changed on this Mac: Masters, internships (12 files)".
    static func message(_ paths: [String]) -> String {
        var places: [String] = []
        for path in paths.sorted() {
            let place = String(path.split(separator: "/").first ?? "")
            if !places.contains(place) { places.append(place) }
        }
        let list = places.prefix(4).joined(separator: ", ") + (places.count > 4 ? " and \(places.count - 4) more" : "")
        return "Notes changed on this Mac: \(list) (\(paths.count == 1 ? "1 file" : "\(paths.count) files"))"
    }

    // MARK: Bringing in GitHub's side

    /// The folder only the nightly run writes, so GitHub's copy is always the right one.
    private static let nightly = "agent/"

    /// Git refuses to bring in a file that has an unsaved change on this Mac, and then every later sync fails too.
    /// A note is saved first, so the two versions can be put together. In `agent/` the edit is copied into
    /// `.git/desk-set-aside/` and gives way to the nightly run's file. Anything else is someone's work: nothing is touched,
    /// and the banner names it.
    private func makeRoom() throws {
        guard let base = try? git.run(["merge-base", "HEAD", "@{u}"]).trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        let incoming = Set(try git.names(["diff", "--name-only", "--no-renames", "-z", base, "@{u}"]))
        guard !incoming.isEmpty else { return }
        func unsaved() throws -> (tracked: Set<String>, all: Set<String>) {
            let tracked = Set(try git.names(["diff", "--name-only", "--no-renames", "-z", "HEAD"]))
            return (tracked, tracked.union(try git.names(["ls-files", "--others", "--exclude-standard", "-z"])))
        }
        var (tracked, all) = try unsaved()
        let ours = incoming.intersection(all).filter(VaultWriter.canBeJoined)
        if !ours.isEmpty {
            try saveNotes(quiet: 0, also: ours)
            // One of the vanished notes, and someone still writes in it on GitHub: it comes back.
            let wanted = left.filter { $0.reason == .gone && incoming.contains($0.path) }.map(\.path)
            if !wanted.isEmpty { try onPaths(["checkout", "HEAD"], wanted) }
            left.removeAll { $0.reason == .gone && wanted.contains($0.path) }
            (tracked, all) = try unsaved()
        }
        let clashes = incoming.intersection(all).sorted()

        let others = clashes.filter { !$0.hasPrefix(Self.nightly) }
        guard others.isEmpty else {
            if let broken = left.first(where: { $0.reason == .broken && others.contains($0.path) }) {
                throw Git.Failure(message: "GitHub has a newer \(broken.path), and the one on this Mac has a mistake in it. Correct it, then press ⌘R.")
            }
            let list = others.prefix(3).joined(separator: ", ") + (others.count > 3 ? " and \(others.count - 3) more" : "")
            throw Git.Failure(message: "Changed both on this Mac and on GitHub: \(list). Commit the changes on this Mac, then press ⌘R.")
        }
        guard !clashes.isEmpty else { return }
        let files = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let aside = git.root.appendingPathComponent(".git/desk-set-aside/\(stamp)-\(UUID().uuidString.prefix(4))")
        for path in clashes {
            let file = git.root.appendingPathComponent(path), copy = aside.appendingPathComponent(path)
            if files.fileExists(atPath: file.path) {
                try files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try files.copyItem(at: file, to: copy)
            }
            if tracked.contains(path) {
                // In the last commit: back to that version. Only staged: out of the index and off the disk.
                if (try? git.run(["cat-file", "-e", "HEAD:\(path)"])) != nil {
                    try git.run(["checkout", "HEAD", "--", path])
                } else {
                    try git.run(["rm", "-f", "--quiet", "--", path])
                }
            } else {
                try files.removeItem(at: file)
            }
        }
    }

    /// Puts this Mac's commits on top of GitHub's and sends them. When GitHub got something new in between (the nightly run, the
    /// scan), once more.
    private func rebaseAndPush() throws {
        for isLast in [false, true] {
            // Checked again right before: Desk only ever aborts a rebase it started itself.
            try ensureFree()
            try git.run(["fetch"])
            if try count("HEAD..@{u}") > 0 {
                // In a commit a note is safer than in git's stash, where the rebase would keep it meanwhile.
                try saveNotes(quiet: 0)
                try makeRoom()
                do {
                    try git.run(["rebase", "--autostash", "@{u}"])
                } catch {
                    // It never began: nothing to settle.
                    guard isRebasing else { throw error }
                    let code = conflicts().keys.filter(VaultWriter.isCode).sorted()
                    guard settleConflicts() else {
                        // Leave the vault as it was rather than half-way through a rebase.
                        _ = try? git.run(["rebase", "--abort"])
                        guard let first = code.first else { throw error }
                        throw Git.Failure(message: "\(first) was changed on this Mac and on GitHub, and Desk does not put code together. Do it in Terminal, then press ⌘R.")
                    }
                }
            }
            guard try count("@{u}..HEAD") > 0 else { return }
            do {
                try git.run(["push"])
                return
            } catch let problem as Git.Failure where !isLast && !problem.isOffline {}
        }
    }

    // MARK: Two versions of one file

    /// Each file in conflict, with its versions: 1 is the one both came from, 2 GitHub's, 3 this Mac's.
    private func conflicts() -> [String: [Int: String]] {
        var files: [String: [Int: String]] = [:]
        for line in (try? git.names(["ls-files", "--unmerged", "-z"])) ?? [] {
            // "100644 <object> <version>\t<path>"
            let halves = line.split(separator: "\t", maxSplits: 1), facts = halves[0].split(separator: " ")
            guard halves.count == 2, facts.count == 3, let version = Int(facts[2]) else { continue }
            files[String(halves[1]), default: [:]][version] = String(facts[1])
        }
        return files
    }

    private var isRebasing: Bool { FileManager.default.fileExists(atPath: git.root.appendingPathComponent(".git/rebase-merge").path) }

    /// Both sides changed the same lines. False when that is code, which is not decided for him.
    private func settleConflicts() -> Bool {
        // One turn per commit being replayed; the bound only guards against a rebase that does not move.
        for _ in 0..<200 {
            guard isRebasing else { return true }
            let files = conflicts()
            guard !files.isEmpty, files.allSatisfy({ (try? settle($0.key, $0.value)) == true }) else { return false }
            // Stops again, with an error, at the next commit in conflict: the loop looks at that one.
            _ = try? git.run(["-c", "core.editor=true", "rebase", "--continue"])
        }
        return false
    }

    /// In `agent/` GitHub's copy is right. Of a note, both versions stay (`NoteJoin`), and one that only one side took out stays too.
    private func settle(_ path: String, _ versions: [Int: String]) throws -> Bool {
        let isNightly = path.hasPrefix(Self.nightly)
        guard isNightly || !VaultWriter.isCode(path) else { return false }
        func onPath(_ command: [String]) throws { try git.run(["--literal-pathspecs"] + command + ["--", path]) }
        // During a rebase "ours" is the branch being replayed onto: GitHub's.
        switch (versions[2], versions[3]) {
        case (nil, nil),
             (nil, _?) where isNightly:
            try onPath(["rm", "-f", "--quiet"])
            return true
        case (_?, nil),
             (_?, _?) where isNightly:
            try onPath(["checkout", "--ours"])
        case (nil, _?):
            try onPath(["checkout", "--theirs"])
        case let (github?, mac?):
            let mine = try git.data(["cat-file", "blob", mac]), theirs = try git.data(["cat-file", "blob", github])
            let file = git.root.appendingPathComponent(path)
            if let text = NoteJoin.joined(path: path, mine: mine, base: try versions[1].map { try git.data(["cat-file", "blob", $0]) }, theirs: theirs) {
                try Data(text.utf8).write(to: file)
            } else {
                // A picture or a PDF: this Mac's stays, with GitHub's next to it.
                try onPath(["checkout", "--theirs"])
                let name = path as NSString
                let copy = name.deletingPathExtension + " (from GitHub)" + (name.pathExtension.isEmpty ? "" : ".\(name.pathExtension)")
                try theirs.write(to: git.root.appendingPathComponent(copy))
                try git.run(["--literal-pathspecs", "add", "--", copy])
            }
            if !path.lowercased().hasSuffix(".json"), !joined.contains(path) { joined.append(path) }
        }
        try onPath(["add"])
        return true
    }

    /// After writes to Jose's files: commit each file that changed (one commit per file), then sync once.
    @discardableResult
    func commitAndSync(paths: [String]) throws -> SyncReport {
        left = []
        guard git.isRepo else { return told() }
        try ensureFree()
        for path in paths {
            precondition(VaultWriter.isCommitted(path), "Desk never commits \(path)")
            if try !git.run(["status", "--porcelain", "--", path]).isEmpty {
                try git.run(["add", "--", path])
                try git.run(["commit", "-m", VaultWriter.commitMessage(for: path), "--", path])
            }
        }
        if git.hasRemote { try rebaseAndPush() }
        return told()
    }
}
