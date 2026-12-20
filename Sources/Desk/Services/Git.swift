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
        var isOffline: Bool {
            ["could not resolve host", "unable to access", "failed to connect", "couldn't connect", "connection", "network is", "timed out"]
                .contains { message.lowercased().contains($0) }
        }
    }

    @discardableResult
    func run(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", root.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        // Never stop to ask for a password: a missing credential is a failure, shown in the banner.
        environment["GIT_TERMINAL_PROMPT"] = "0"
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw Failure(message: "git could not start: \(error.localizedDescription)")
        }
        // A git that waits for a passphrase or a dead network must not block the queue for ever.
        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.timeout, execute: watchdog)
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        watchdog.cancel()
        if process.terminationReason == .uncaughtSignal {
            throw Failure(message: "git \(arguments.first ?? "") timed out after \(Int(Self.timeout)) s")
        }
        guard process.terminationStatus == 0 else {
            let lines = output.split(whereSeparator: \.isNewline).map(String.init)
            let reason = lines.last { $0.hasPrefix("fatal:") || $0.hasPrefix("error:") } ?? lines.last ?? "exit \(process.terminationStatus)"
            throw Failure(message: "git \(arguments.first ?? ""): \(reason)")
        }
        return output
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

/// The vault's git queue: one operation at a time, off the main thread.
actor VaultGit {
    private let git: Git

    init(root: URL) { git = Git(root: root) }

    /// Launch, every 15 minutes and ⌘R.
    /// If an earlier push failed, the clone is ahead of the remote and a fast-forward is impossible:
    /// then the unpushed Desk commits are rebased and pushed, as after a write.
    func pull() throws {
        guard git.isRepo else { return }
        // Checked before anything else: another tool's rebase is left alone even in a vault with no remote.
        try ensureFree()
        guard git.hasRemote else { return }
        try git.run(["fetch"])
        try makeRoom()
        do {
            // `--no-rebase`: with `pull.rebase` set, git refuses to pull while another tool has files staged,
            // even when there is nothing to pull. A fast-forward never touches those files.
            try git.run(["pull", "--ff-only", "--no-rebase"])
        } catch {
            let ahead = (try? git.run(["rev-list", "--count", "@{u}..HEAD"]))?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let ahead, let count = Int(ahead), count > 0 else { throw error }
            try rebaseAndPush()
        }
    }

    private func ensureFree() throws {
        if let reason = git.busyReason() { throw Git.Failure(message: reason) }
    }

    /// The folder only the nightly run writes, so GitHub's copy is always the right one.
    private static let nightly = "agent/"

    /// Git refuses a pull that would overwrite a file edited on this Mac, and then every later pull fails too.
    /// In `agent/` the edit is copied into `.git/desk-set-aside/` and gives way to the nightly run's file.
    /// Any other file is someone's work: nothing is touched, and the banner names it.
    private func makeRoom() throws {
        func names(_ arguments: [String]) throws -> Set<String> { Set(try git.run(arguments).split(separator: "\0").map(String.init)) }
        guard let base = try? git.run(["merge-base", "HEAD", "@{u}"]).trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        let incoming = try names(["diff", "--name-only", "--no-renames", "-z", base, "@{u}"])
        guard !incoming.isEmpty else { return }
        let tracked = try names(["diff", "--name-only", "--no-renames", "-z", "HEAD"])
        let new = try names(["ls-files", "--others", "--exclude-standard", "-z"])
        let clashes = incoming.intersection(tracked.union(new)).sorted()

        let others = clashes.filter { !$0.hasPrefix(Self.nightly) }
        guard others.isEmpty else {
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

    /// The Mac's backup job also commits in `agent/`. If that commit could not be pushed before the next nightly
    /// run, the two collide: GitHub's copy wins there too. Returns false when any other file is in conflict.
    private func settleNightlyConflicts() -> Bool {
        let marker = git.root.appendingPathComponent(".git/rebase-merge").path
        // One turn per commit being replayed; the bound only guards against a rebase that does not move.
        for _ in 0..<100 {
            guard FileManager.default.fileExists(atPath: marker) else { return true }
            guard let listed = try? git.run(["diff", "--name-only", "--diff-filter=U", "-z"]) else { return false }
            let paths = listed.split(separator: "\0").map(String.init)
            guard !paths.isEmpty, paths.allSatisfy({ $0.hasPrefix(Self.nightly) }) else { return false }
            for path in paths {
                // During a rebase "ours" is the branch being replayed onto: GitHub's.
                if (try? git.run(["checkout", "--ours", "--", path])) != nil {
                    guard (try? git.run(["add", "--", path])) != nil else { return false }
                } else if (try? git.run(["rm", "-f", "--quiet", "--", path])) == nil {
                    return false
                }
            }
            // Stops again, with an error, at the next commit in conflict: the loop looks at that one.
            _ = try? git.run(["-c", "core.editor=true", "rebase", "--continue"])
        }
        return false
    }

    private func rebaseAndPush() throws {
        // Checked again right before: Desk only ever aborts a rebase it started itself.
        try ensureFree()
        try git.run(["fetch"])
        try makeRoom()
        do {
            try git.run(["pull", "--rebase", "--autostash"])
        } catch {
            guard settleNightlyConflicts() else {
                // Leave the vault as it was rather than half-way through a rebase.
                _ = try? git.run(["rebase", "--abort"])
                throw error
            }
        }
        try git.run(["push"])
    }

    /// After writes to Jose's files: commit each file that changed (one commit per file), then `pull --rebase`
    /// and `push` once.
    func commitAndSync(paths: [String]) throws {
        guard git.isRepo else { return }
        try ensureFree()
        for path in paths {
            precondition(VaultWriter.isCommitted(path), "Desk never commits \(path)")
            if try !git.run(["status", "--porcelain", "--", path]).isEmpty {
                try git.run(["add", "--", path])
                try git.run(["commit", "-m", VaultWriter.commitMessage(for: path), "--", path])
            }
        }
        if git.hasRemote { try rebaseAndPush() }
    }
}
