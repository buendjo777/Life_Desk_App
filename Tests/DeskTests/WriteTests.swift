import XCTest
@testable import Desk

/// Writes: the allow-list, and a Live round trip against a throwaway local repo (never the real vault).
final class WriteTests: XCTestCase {
    func testOnlyJosesFilesAreWritable() {
        let study = "study/strength-of-materials.md"
        for path in ["TASKS.md", "desk/decisions.jsonl", "tutoring/payments.csv", study, "uni/alpine-bme.md", "internships/board.json",
                     "tutoring/contacts.json", "tutoring/students.md", "finance/categories.json", "finance/budgets.json",
                     "tutoring/template.md", "tutoring/template-reminder.md", "tutoring/messages/AB.md", VaultData.quantProgressFile] {
            XCTAssertTrue(VaultWriter.isWritable(path, studyFile: study), path)
        }
        for path in ["agent/snapshot.json", "agent/drafts/x.md", "nini/desk.md", "projects/desk.md", "uni/../agent/snapshot.json",
                     "/etc/hosts", "desk/settings.json", "tutoring/lessons.csv", "uni/a/b.md", "contacts/people.json",
                     "finance/transactions.jsonl", "finance/accounts.json", "tutoring/messages/../import.json", "tutoring/messages/a/b.md"] {
            XCTAssertFalse(VaultWriter.isWritable(path, studyFile: study), path)
        }
        XCTAssertFalse(VaultWriter.isWritable("agent/snapshot.json", studyFile: "agent/snapshot.json"))
        XCTAssertFalse(VaultWriter.isCommitted("tutoring/payments.csv"))
        XCTAssertFalse(VaultWriter.isCommitted("tutoring/contacts.json"))
        XCTAssertFalse(VaultWriter.isCommitted("finance/categories.json"))
        XCTAssertTrue(VaultWriter.isCommitted("TASKS.md"))
    }

    /// Tests and snapshots must never reach the real vault, whatever exists on this Mac.
    @MainActor
    func testAStoreWithoutStoredPreferencesIsAlwaysDemo() {
        let prefs = Preferences(defaults: nil)
        XCTAssertFalse(prefs.wantsLive)
        XCTAssertEqual(prefs.vaultPath, Preferences.defaultVaultPath)
        XCTAssertEqual(Store().mode, .demo)
        XCTAssertEqual(Store(prefs: prefs).vaultName, "demo-vault")
    }

    @MainActor
    func testDemoTicksStayInMemory() throws {
        let store = Store()
        let file = DemoVault.url.appendingPathComponent(VaultData.tasksFile)
        let before = try String(contentsOf: file, encoding: .utf8)
        let decisions = try String(contentsOf: DemoVault.url.appendingPathComponent(VaultData.decisionsFile), encoding: .utf8)
        store.toggle(try XCTUnwrap(store.d.dueToday.first))
        XCTAssertEqual(store.d.dueToday.count, 3)
        store.dismiss(try XCTUnwrap(store.d.toConfirm.first))
        XCTAssertEqual(store.d.toConfirm.count, 1)
        store.accept(try XCTUnwrap(store.d.toConfirm.first))
        XCTAssertEqual(store.d.toConfirm.count, 0)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), before)
        XCTAssertEqual(try String(contentsOf: DemoVault.url.appendingPathComponent(VaultData.decisionsFile), encoding: .utf8), decisions)
        // A student's parent, phone and subject are set from Desk, in memory in Demo.
        store.updateContact("AB", parent: "Marta López", phone: "+34 600 111 222")
        store.updateStudent("AB", subject: "Maths II and Physics")
        XCTAssertEqual(store.data.tutoring.contacts["AB"]?.parent, "Marta López")
        XCTAssertEqual(store.data.tutoring.contacts["AB"]?.phone, "+34 600 111 222")
        XCTAssertEqual(store.d.student("AB")?.subject, "Maths II and Physics")
        XCTAssertEqual(store.d.student("AB")?.rate, 25, "the rate is kept")
        // An internship status is set from Desk, in memory in Demo.
        let opening = try XCTUnwrap(store.d.applyNow.first { $0.status == .open })
        store.setTargetStatus(opening, to: "Applied")
        XCTAssertEqual(store.data.targets?.first { $0.id == opening.id }?.statusLabel, "Applied")
        XCTAssertEqual(store.d.targets(status: .applied).count, 3)
        // A list item in the study file ticks like a topic.
        let list = try XCTUnwrap(store.d.openLists.first)
        let item = try XCTUnwrap(list.open.first)
        store.toggleCheck(path: try XCTUnwrap(store.data.settings.exam?.file), line: item.line)
        XCTAssertTrue(store.d.study?.lists.first?.items.first { $0.line == item.line }?.done == true)
        // A project checklist is read-only: the tick is refused, with a banner.
        let project = try XCTUnwrap(store.data.projects.first { !$0.items.isEmpty })
        store.toggleCheck(path: project.path, line: project.items[0].line)
        XCTAssertNotNil(store.banner)
    }

    @MainActor
    func testLiveTickCommitsAndPushes() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let snapshot = try Data(contentsOf: vault.appendingPathComponent(VaultData.snapshotFile))

        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        let calendar = FakeCalendar()
        let store = Store(prefs: prefs, calendar: calendar)
        XCTAssertEqual(store.mode, .live)

        // Add: the event gets the proposal's title and times, and nothing else.
        let proposal = try XCTUnwrap(store.d.toConfirm.first { $0.action == "add_event" })
        store.accept(proposal)
        XCTAssertEqual(calendar.added.map(\.title), [proposal.event?.title])
        XCTAssertEqual(calendar.added.first?.start, proposal.event?.start.date)
        XCTAssertFalse(store.d.toConfirm.contains { $0.id == proposal.id })

        let task = try XCTUnwrap(store.data.tasks.first { !$0.done })
        store.toggle(task)
        if let payment = store.data.tutoring.payments.first(where: { $0.status == .sent }) { store.markPaid(payment) }
        await store.settle()
        XCTAssertNil(store.banner)

        // The tick and the click are on disk, committed and pushed; agent/ is untouched; tutoring/ is not in git.
        XCTAssertTrue(store.data.tasks.first { $0.line == task.line }?.done == true)
        XCTAssertEqual(try git.run(["status", "--porcelain"]), "")
        XCTAssertEqual(try git.run(["rev-parse", "HEAD"]), try git.run(["rev-parse", "origin/main"]))
        let log = try git.run(["log", "--format=%s"])
        XCTAssertTrue(log.contains("Desk: tick in TASKS.md"))
        XCTAssertTrue(log.contains("Desk: record a decision"))
        XCTAssertEqual(try Data(contentsOf: vault.appendingPathComponent(VaultData.snapshotFile)), snapshot)
        XCTAssertEqual(try git.run(["log", "--format=%s", "--", "agent"]).trimmingCharacters(in: .whitespacesAndNewlines), "Seed")
        XCTAssertEqual(try git.run(["ls-files", "tutoring"]), "")
        XCTAssertTrue(try String(contentsOf: vault.appendingPathComponent(VaultData.paymentsFile), encoding: .utf8).contains("2026-10,EM"))

        // A failing sync raises the banner: never a silently stale view.
        try git.run(["remote", "set-url", "origin", base.appendingPathComponent("missing.git").path])
        store.sync()
        await store.settle()
        XCTAssertTrue(store.banner?.contains("Sync failed") == true)
    }

    /// Ticks show at once, even while a sync is running, and quick ticks reach the remote in one commit and one push.
    @MainActor
    func testTicksShowAtOnceAndSyncTogether() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        let store = Store(prefs: prefs, calendar: FakeCalendar())
        let open = store.data.tasks.filter { !$0.done }
        XCTAssertGreaterThanOrEqual(open.count, 2)
        // A sync is running, so the writes wait for it, but the view shows both ticks straight away.
        store.sync()
        store.toggle(open[0])
        store.toggle(open[1])
        XCTAssertTrue(store.data.tasks.first { $0.line == open[0].line }?.done == true)
        XCTAssertTrue(store.data.tasks.first { $0.line == open[1].line }?.done == true)
        await store.settle()
        XCTAssertNil(store.banner)
        let onDisk = Parse.tasks(try String(contentsOf: vault.appendingPathComponent(VaultData.tasksFile), encoding: .utf8), store.cal)
        XCTAssertTrue(onDisk.first { $0.line == open[0].line }?.done == true)
        XCTAssertTrue(onDisk.first { $0.line == open[1].line }?.done == true)
        XCTAssertEqual(try git.run(["status", "--porcelain"]), "")
        XCTAssertEqual(try git.run(["rev-parse", "HEAD"]), try git.run(["rev-parse", "origin/main"]))
        let ticks = try git.run(["log", "--format=%s", "origin/main"]).components(separatedBy: "\n").filter { $0 == "Desk: tick in TASKS.md" }
        XCTAssertEqual(ticks.count, 1, "two quick ticks in one file make one commit")
    }

    @MainActor
    func testCustomiseReordersAndHides() {
        let prefs = Preferences(defaults: nil)
        let ids = TabLayout.ordered(.today, prefs: nil).map(\.id)
        prefs.move(ids[1], by: -1, tab: .today, current: ids)
        prefs.setHidden(true, section: SectionID.todayHealth, tab: .today)
        let layout = prefs.layouts[Tab.today.rawValue]
        XCTAssertEqual(TabLayout.ordered(.today, prefs: layout).map(\.id).prefix(2), [ids[1], ids[0]])
        XCTAssertFalse(TabLayout.arranged(.today, .main, prefs: layout).contains { $0.id == SectionID.todayHealth })
        XCTAssertEqual(TabLayout.arranged(.today, .rail, prefs: layout).count, 3)
        prefs.density = .comfortable
        XCTAssertEqual(Theme(density: prefs.density).rowHeight, 60)
        prefs.resetLayout()
        XCTAssertEqual(TabLayout.ordered(.today, prefs: prefs.layouts[Tab.today.rawValue]).map(\.id), ids)
        XCTAssertEqual(prefs.density, .compact)
        // Every tab lists its sections once, with unique ids.
        for tab in Tab.sidebar {
            let all = TabLayout.sections(for: tab).map(\.id)
            XCTAssertFalse(all.isEmpty, tab.title)
            XCTAssertEqual(Set(all).count, all.count)
        }
    }

    // MARK: Review fixes

    func testTickFollowsTheItemWhenTheFileMoved() {
        let text = "## A\n- [ ] One\n- [ ] Two 📅 2026-11-11\n"
        // Same line, same title.
        XCTAssertEqual(Parse.toggleCheckbox(in: text, line: 2, expecting: "Two"), "## A\n- [ ] One\n- [x] Two 📅 2026-11-11\n")
        // A line was inserted above: the tick follows "Two", it does not land on "One".
        let moved = "## A\n- [ ] New\n- [ ] One\n- [ ] Two 📅 2026-11-11\n"
        XCTAssertEqual(Parse.toggleCheckbox(in: moved, line: 2, expecting: "Two"), "## A\n- [ ] New\n- [ ] One\n- [x] Two 📅 2026-11-11\n")
        // The item is gone, or ambiguous: nothing is written.
        XCTAssertNil(Parse.toggleCheckbox(in: "- [ ] One\n", line: 2, expecting: "Two"))
        XCTAssertNil(Parse.toggleCheckbox(in: "- [ ] Two\n- [ ] Other\n- [ ] Two\n", line: 1, expecting: "Two"))
    }

    func testPaymentUpsertKeepsLinesItCannotParse() {
        let cal = DeskCalendar(timeZone: "Europe/Madrid")
        let text = "month,initials,lessons,hours,amount,sent,paid\n# a note\n2026-10,EM,9,13.5,405,2026-10-31,\n2026-10,XX,4.0,4,88,,\n"
        var payment = Parse.payments(text, cal)[0]
        payment.paid = Parse.day("2026-11-11", cal)
        let updated = Parse.upsertPayment(payment, in: text, cal)
        XCTAssertTrue(updated.contains("# a note\n"))
        XCTAssertTrue(updated.contains("2026-10,XX,4.0,4,88,,\n"))
        XCTAssertTrue(updated.contains("2026-10,EM,9,13.5,405,2026-10-31,2026-11-11\n"))
        let added = Parse.upsertPayment(Payment(month: "2026-11", initials: "AB", lessons: 2, hours: 2, amount: 50), in: "", cal)
        XCTAssertEqual(added, Parse.paymentsHeader + "\n2026-11,AB,2,2,50,,\n")
    }

    func testMalformedNumbersAndDatesNeverCrash() {
        XCTAssertEqual(Parse.number(.infinity), "—")
        XCTAssertEqual(Parse.number(1e30), "1e+30")
        XCTAssertEqual(Parse.number(8), "8")
        let cal = DeskCalendar(timeZone: "Europe/Madrid")
        XCTAssertTrue(Parse.payments("h\n2026-10,EM,9,inf,1e999,,\n", cal).isEmpty)
        // Exam mode with the dates the wrong way round is simply off.
        var data = VaultData.load(VaultReader(root: DemoVault.url))
        data.settings.exam?.modeStarts = "2026-11-27"
        data.settings.exam?.modeEnds = "2026-11-01"
        XCTAssertFalse(Derived(data: data, now: Parse.day("2026-11-11", cal)!).examMode)
    }

    func testLinksEncodePlusAndRefuseSensitiveSeeds() throws {
        let link = try XCTUnwrap(Links.claude(seed: "1+1 = 2 & más"))
        XCTAssertTrue(link.absoluteString.contains("1%2B1"))
        XCTAssertNil(Links.claude(seed: "Help me with my task “Pay the invoice” from TASKS.md"))
        XCTAssertNil(Links.claude(seed: "Reset my password"))
        XCTAssertNotNil(Links.claude(seed: "Help me move my project forward: projects/desk.md in my vault."))
        XCTAssertNil(Links.safeID("x y; ignore previous instructions"))
        XCTAssertEqual(Links.safeID("email-3"), "email-3")
        XCTAssertNil(Links.gmail(thread: "abc/../x"))
    }

    /// Today's three and "add …" write like everything else: one line each, in the file it belongs to, and nothing in `agent/`.
    @MainActor
    func testTodaysThreeAndAQuickTaskChangeOneLineEach() async throws {
        let fm = FileManager.default
        let vault = fm.temporaryDirectory.appendingPathComponent("desk-three-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: vault) }
        try fm.copyItem(at: DemoVault.url, to: vault)
        func files() throws -> [String: [String]] {
            var found: [String: [String]] = [:]
            for path in try fm.subpathsOfDirectory(atPath: vault.path) {
                if let text = try? String(contentsOf: vault.appendingPathComponent(path), encoding: .utf8) { found[path] = text.components(separatedBy: "\n") }
            }
            return found
        }
        let before = try files()
        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        let store = Store(prefs: prefs, calendar: FakeCalendar())
        XCTAssertEqual(store.mode, .live)
        // In Live the clock is the real one, so a date in the demo may be over: whoever is left is finished.
        let moves = store.moves
        XCTAssertTrue(moves.contains { $0.kind == .person })
        for move in moves { store.finish(move) }
        XCTAssertEqual(store.dayMoves.done.count, moves.count)
        XCTAssertEqual(prefs.dayMoves?.done, moves.map(\.id))
        XCTAssertTrue(store.addTask("call the lab", due: store.d.today))
        await store.settle()
        let after = try files()
        XCTAssertEqual(Set(after.keys), Set(before.keys))
        let changed = after.filter { before[$0.key] != $0.value }
        XCTAssertFalse(changed.keys.contains { $0.hasPrefix("agent/") })
        for (path, lines) in changed where path != VaultData.tasksFile {
            let change = lines.difference(from: before[path]!)
            XCTAssertEqual([change.insertions.count, change.removals.count], [1, 1], path)
        }
        XCTAssertEqual(changed.count, moves.count + 1, "\(changed.keys.sorted())")
        // The first task makes the Inbox it goes into; nothing of his list is touched.
        let list = after[VaultData.tasksFile]!.difference(from: before[VaultData.tasksFile]!)
        XCTAssertEqual([list.insertions.count, list.removals.count], [3, 0])
        XCTAssertTrue(after[VaultData.tasksFile]!.contains("## Inbox"))
        XCTAssertTrue(after[VaultData.tasksFile]!.contains("- [ ] call the lab 📅 \(store.cal.isoDay(store.d.today))"))
        XCTAssertTrue(store.addTask("second one", due: nil))
        await store.settle()
        XCTAssertEqual(try files()[VaultData.tasksFile]!.count, after[VaultData.tasksFile]!.count + 1, "the next one is one line")
        // Yesterday's list of what was put off is not today's.
        prefs.dayMoves = DayMoves(day: "2000-01-01", done: ["a"], skipped: ["b"])
        XCTAssertEqual(store.dayMoves.done + store.dayMoves.skipped, [])
    }

    @MainActor
    func testProposalWithoutAnEventIsNotRecorded() {
        let store = Store()
        let row = SnapshotRow(id: "bad", section: .confirm, title: "Broken", action: "add_event")
        store.accept(row)
        XCTAssertNotNil(store.banner)
        XCTAssertFalse(store.d.isDecided("bad"))
    }

    // MARK: Fixes from the independent spec review

    func testAllowListCannotBeSpelledAround() throws {
        // An odd exam.file must not open a way into agent/, nini/ or .git, in any spelling or case.
        for path in ["./agent/snapshot.json", "Agent/snapshot.json", "AGENT/x.md", "nini/desk.md", "Nini/desk.md", ".git/config", "study/./x.md", "study//x.md"] {
            XCTAssertFalse(VaultWriter.isWritable(path, studyFile: path), path)
        }
        XCTAssertFalse(VaultWriter.isWritable("uni/./x.md", studyFile: nil))
        XCTAssertFalse(VaultWriter.isWritable("study/notes.json", studyFile: "study/notes.json"))
        XCTAssertFalse(VaultWriter.isCommitted("Tutoring/payments.csv"))
        XCTAssertFalse(VaultWriter.isCommitted("Agent/snapshot.json"))

        // A folder that is really a symlink into agent/ (or out of the vault) is refused at write time.
        let fm = FileManager.default
        let vault = fm.temporaryDirectory.appendingPathComponent("desk-links-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: vault) }
        try fm.createDirectory(at: vault.appendingPathComponent("agent"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: vault.appendingPathComponent("uni"), withDestinationURL: vault.appendingPathComponent("agent"))
        try fm.createSymbolicLink(at: vault.appendingPathComponent("desk"), withDestinationURL: fm.temporaryDirectory)
        XCTAssertThrowsError(try VaultWriter.write("x", to: "uni/a.md", in: vault, studyFile: nil))
        XCTAssertThrowsError(try VaultWriter.write("x", to: VaultData.decisionsFile, in: vault, studyFile: nil))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: vault.appendingPathComponent("agent").path), [])
        XCTAssertNoThrow(try VaultWriter.write("- [ ] a\n", to: VaultData.tasksFile, in: vault, studyFile: nil))
    }

    @MainActor
    func testAQueuedLiveWriteIsDroppedAfterSwitchingToDemo() async throws {
        let fm = FileManager.default
        let vault = fm.temporaryDirectory.appendingPathComponent("desk-switch-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: vault) }
        try fm.copyItem(at: DemoVault.url, to: vault)
        let tasks = vault.appendingPathComponent(VaultData.tasksFile)
        let before = try Data(contentsOf: tasks)

        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        let store = Store(prefs: prefs, calendar: FakeCalendar())
        XCTAssertEqual(store.mode, .live)
        // A sync is queued first, so the tick has to wait behind it…
        store.sync()
        store.toggle(try XCTUnwrap(store.data.tasks.first { !$0.done }))
        // …and before it runs, Jose turns the live vault off.
        prefs.wantsLive = false
        store.resolveMode()
        XCTAssertEqual(store.mode, .demo)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertEqual(try Data(contentsOf: tasks), before, "a write queued in Live must not land after the switch to Demo")
        XCTAssertNil(store.banner)
    }

    func testExamModeCoversTheWholeOfADateOnlyLastDay() {
        let cal = DeskCalendar(timeZone: "Europe/Madrid")
        var data = VaultData.load(VaultReader(root: DemoVault.url))
        data.settings.exam?.modeStarts = "2026-11-16"
        data.settings.exam?.modeEnds = "2026-11-27"
        func examMode(_ iso: String) -> Bool { Derived(data: data, now: Parse.stamp(iso, cal)!.date).examMode }
        XCTAssertFalse(examMode("2026-11-15T23:59:00+01:00"))
        XCTAssertTrue(examMode("2026-11-16T00:00:00+01:00"))
        XCTAssertTrue(examMode("2026-11-27T10:30:00+01:00"))
        XCTAssertTrue(examMode("2026-11-27T23:59:00+01:00"))
        XCTAssertFalse(examMode("2026-11-28T00:00:00+01:00"))
    }

    func testAbsurdStudyNumbersAreBounded() throws {
        let cal = DeskCalendar(timeZone: "Europe/Madrid")
        let text = "---\nexam: X\ndate: 2026-11-27\nplan_per_day: 9223372036854775807\nplan_start: 0001-01-01\n---\n## Past papers\n- [ ] June 2025\n- [x] May 2025 — 1900-01-01\n"
        var data = VaultData.load(VaultReader(root: DemoVault.url))
        data.study = try XCTUnwrap(Parse.study(text, cal))
        XCTAssertEqual(data.study?.planPerDay, Parse.maxPlanPerDay)
        let d = Derived(data: data, now: Parse.day("2026-11-11", cal)!)
        XCTAssertEqual(d.plannedPapers(by: d.today), 2)
        XCTAssertLessThanOrEqual(try XCTUnwrap(d.planChart).plan.count, Derived.maxChartDays + 1)
    }

    // MARK: Obsidian Git shares the vault

    /// Desk never finishes or aborts another tool's rebase: with one stuck, it refuses to sync or commit,
    /// and the vault is left exactly as it was.
    func testDeskLeavesAnotherToolsRebaseAlone() async throws {
        let fm = FileManager.default
        let repo = fm.temporaryDirectory.appendingPathComponent("desk-busy-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: repo) }
        try fm.createDirectory(at: repo, withIntermediateDirectories: true)
        let git = Git(root: repo)
        try git.run(["init", "--initial-branch=main"])
        for (key, value) in [("user.name", "Desk Test"), ("user.email", "desk@example.invalid"), ("commit.gpgsign", "false")] {
            try git.run(["config", key, value])
        }
        try "- [ ] a\n".write(to: repo.appendingPathComponent("TASKS.md"), atomically: true, encoding: .utf8)
        try git.run(["add", "-A"])
        try git.run(["commit", "-m", "Seed"])
        XCTAssertNil(git.busyReason())

        // Another tool is half-way through a rebase.
        let marker = repo.appendingPathComponent(".git/rebase-merge")
        try fm.createDirectory(at: marker, withIntermediateDirectories: true)
        XCTAssertTrue(git.busyReason()?.contains("middle of a rebase") == true)
        let head = try git.run(["rev-parse", "HEAD"])
        try "- [x] a\n".write(to: repo.appendingPathComponent("TASKS.md"), atomically: true, encoding: .utf8)
        let vault = VaultGit(root: repo)
        do {
            try await vault.commitAndSync(paths: ["TASKS.md"])
            XCTFail("commitAndSync must refuse while a rebase is in progress")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("middle of a rebase"))
        }
        do {
            try await vault.pull()
            XCTFail("pull must refuse while a rebase is in progress")
        } catch {}
        XCTAssertTrue(fm.fileExists(atPath: marker.path), "the other tool's rebase was aborted")
        XCTAssertEqual(try git.run(["rev-parse", "HEAD"]), head, "Desk committed during another tool's rebase")
        XCTAssertEqual(try String(contentsOf: repo.appendingPathComponent("TASKS.md"), encoding: .utf8), "- [x] a\n")

        // A detached HEAD is refused too.
        try fm.removeItem(at: marker)
        try git.run(["checkout", "-q", "--detach"])
        XCTAssertTrue(git.busyReason()?.contains("not on a branch") == true)
    }

    /// A vault on this Mac and the nightly run's own clone, sharing one remote.
    private func twoClones() throws -> (folder: URL, mac: Git, cloud: Git) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("desk-clash-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("cloud/agent"), withIntermediateDirectories: true)
        let at = { (name: String) in Git(root: folder.appendingPathComponent(name)) }
        let cloud = at("cloud"), mac = at("mac")
        func settle(_ git: Git) throws {
            for (key, value) in [("user.name", "Desk Test"), ("user.email", "desk@example.invalid"), ("commit.gpgsign", "false"), ("pull.rebase", "true")] {
                try git.run(["config", key, value])
            }
        }
        try cloud.run(["init", "--initial-branch=main"])
        try settle(cloud)
        try put("old", "agent/snapshot.json", cloud)
        try put("- [ ] a\n", "TASKS.md", cloud)
        try put("note", "notes.md", cloud)
        try cloud.run(["add", "-A"])
        try cloud.run(["commit", "-m", "Seed"])
        try cloud.run(["clone", "--bare", "-q", cloud.root.path, folder.appendingPathComponent("remote.git").path])
        try cloud.run(["remote", "add", "origin", folder.appendingPathComponent("remote.git").path])
        try cloud.run(["push", "-q", "-u", "origin", "main"])
        try cloud.run(["clone", "-q", folder.appendingPathComponent("remote.git").path, mac.root.path])
        try settle(mac)
        return (folder, mac, cloud)
    }

    private func put(_ text: String, _ path: String, _ git: Git) throws {
        let file = git.root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    private func read(_ path: String, _ git: Git) throws -> String {
        try String(contentsOf: git.root.appendingPathComponent(path), encoding: .utf8)
    }

    private func nightlyRun(_ cloud: Git, also: [String: String] = [:]) throws {
        for (path, text) in also.merging(["agent/snapshot.json": "nightly", "agent/new.json": "nightly"], uniquingKeysWith: { a, _ in a }) { try put(text, path, cloud) }
        try cloud.run(["add", "-A"])
        try cloud.run(["commit", "-m", "Desk run (nightly)"])
        try cloud.run(["push", "-q"])
    }

    private func setAside(_ mac: Git) -> [String] {
        (FileManager.default.enumerator(atPath: mac.root.appendingPathComponent(".git/desk-set-aside").path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".json") }
    }

    /// 16 to 20 Dec 2026: an edit left in the nightly run's file made every sync fail. It now gives way, and a copy is kept.
    func testAnEditInTheNightlyFolderDoesNotStopTheSync() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try nightlyRun(cloud)
        try put("edited here", "agent/snapshot.json", mac)
        try put("edited here too", "agent/new.json", mac)
        try put("my own words", "notes.md", mac)
        let vault = VaultGit(root: mac.root)
        try await vault.pull()
        XCTAssertEqual(try read("agent/snapshot.json", mac), "nightly")
        XCTAssertEqual(try read("agent/new.json", mac), "nightly")
        XCTAssertEqual(try read("notes.md", mac), "my own words", "a file nobody else changed is left alone")
        XCTAssertEqual(setAside(mac).count, 2, "what gave way is kept")
        XCTAssertEqual(try mac.run(["status", "--porcelain"]), " M notes.md\n")
        // Nothing new on GitHub: an edit there is nobody's problem, so it stays.
        try put("edited again", "agent/snapshot.json", mac)
        try await vault.pull()
        XCTAssertEqual(try read("agent/snapshot.json", mac), "edited again")
    }

    /// The same clash met by a tick: the tick is committed and pushed, with no conflict marks in the nightly file.
    func testATickSyncsPastAnEditInTheNightlyFolder() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try nightlyRun(cloud)
        try put("edited here", "agent/snapshot.json", mac)
        try put("- [x] a\n", "TASKS.md", mac)
        try await VaultGit(root: mac.root).commitAndSync(paths: ["TASKS.md"])
        XCTAssertEqual(try read("agent/snapshot.json", mac), "nightly")
        XCTAssertEqual(try mac.run(["rev-list", "--count", "@{u}..HEAD"]), "0\n")
        XCTAssertEqual(try mac.run(["stash", "list"]), "")
        try cloud.run(["pull", "-q"])
        XCTAssertEqual(try read("TASKS.md", cloud), "- [x] a\n")
    }

    /// The Mac's backup committed the nightly file but could not push, then the nightly run wrote it again.
    func testAnUnpushedCommitInTheNightlyFolderDoesNotStopTheSync() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try put("backup", "agent/snapshot.json", mac)
        try mac.run(["commit", "-qam", "Desk: backup refresh (no Claude)"])
        try put("- [x] a\n", "TASKS.md", mac)
        try mac.run(["commit", "-qam", "Tick"])
        try put("my own words", "notes.md", mac)
        try nightlyRun(cloud)
        try await VaultGit(root: mac.root).pull()
        XCTAssertEqual(try read("agent/snapshot.json", mac), "nightly")
        XCTAssertEqual(try read("TASKS.md", mac), "- [x] a\n")
        XCTAssertEqual(try read("notes.md", mac), "my own words")
        XCTAssertNil(mac.busyReason())
        XCTAssertEqual(try mac.run(["rev-list", "--left-right", "--count", "@{u}...HEAD"]), "0\t0\n")
    }

    /// Until 23 Dec 2026 this stopped every sync. The two versions are now put together, and the report names the note.
    func testANoteCommittedOnBothSidesHoldsBothVersions() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try put("note\nmine\n", "notes.md", mac)
        try mac.run(["commit", "-qam", "Mine"])
        try put("and more of mine\n", "second.md", mac)
        try mac.run(["add", "second.md"])
        try mac.run(["commit", "-qm", "Mine too"])
        try nightlyRun(cloud, also: ["notes.md": "note\ntheirs\n"])
        let report = try await VaultGit(root: mac.root).pull()
        XCTAssertEqual(report, SyncReport(left: [], joined: ["notes.md"]))
        XCTAssertEqual(try read("notes.md", mac), "note\nmine\n\ntheirs\n")
        XCTAssertEqual(try read("agent/snapshot.json", mac), "nightly")
        XCTAssertNil(mac.busyReason())
        try cloud.run(["pull", "-q"])
        XCTAssertEqual(try read("notes.md", cloud), try read("notes.md", mac), "GitHub has it too")
        XCTAssertEqual(try read("second.md", cloud), "and more of mine\n")
    }

    /// The same with a note nobody committed, and an edit in the nightly file on top.
    func testAnUnsavedNoteChangedOnGitHubHoldsBothVersions() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try nightlyRun(cloud, also: ["notes.md": "note\nchanged elsewhere\n", "new.md": "from the cloud\n"])
        try put("note\nmy own words\n", "notes.md", mac)
        try put("from this Mac\n", "new.md", mac)
        try put("edited here", "agent/snapshot.json", mac)
        // Obsidian's settings are its own business, until both sides have them.
        try put("{\"a\": 1}", ".obsidian/app.json", cloud)
        try nightlyRun(cloud)
        try put("{\"b\": 2}", ".obsidian/app.json", mac)
        let report = try await VaultGit(root: mac.root).pull()
        XCTAssertEqual(try read(".obsidian/app.json", mac), "{\n  \"b\": 2,\n  \"a\": 1\n}\n")
        XCTAssertEqual(Set(report.joined), ["notes.md", "new.md"])
        XCTAssertEqual(try read("notes.md", mac), "note\nmy own words\n\nchanged elsewhere\n")
        XCTAssertEqual(try read("new.md", mac), "from this Mac\n\nfrom the cloud\n")
        XCTAssertEqual(try read("agent/snapshot.json", mac), "nightly")
        XCTAssertEqual(setAside(mac).count, 1)
        XCTAssertEqual(try mac.run(["rev-list", "--left-right", "--count", "@{u}...HEAD"]), "0\t0\n")
        XCTAssertEqual(try mac.run(["stash", "list"]), "")
        XCTAssertEqual(try mac.run(["status", "--porcelain"]), "")
    }

    /// Code in both places is somebody's decision: nothing is touched, and the message names the file.
    func testCodeChangedOnBothSidesIsNamedAndLeftAlone() async throws {
        for isCommitted in [false, true] {
            let (folder, mac, cloud) = try twoClones()
            defer { try? FileManager.default.removeItem(at: folder) }
            try nightlyRun(cloud, also: ["scripts/desk.py": "changed elsewhere"])
            try put("changed here", "scripts/desk.py", mac)
            try put("my own words", "notes.md", mac)
            if isCommitted {
                try mac.run(["add", "scripts/desk.py"])
                try mac.run(["commit", "-qm", "Mine"])
            }
            do {
                try await VaultGit(root: mac.root).pull()
                XCTFail("two versions of the script must not be mixed")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("scripts/desk.py"), error.localizedDescription)
                XCTAssertFalse((error as? Git.Failure)?.isOffline ?? true)
            }
            XCTAssertEqual(try read("scripts/desk.py", mac), "changed here")
            XCTAssertEqual(try read("notes.md", mac), "my own words")
            XCTAssertNil(mac.busyReason())
        }
    }

    /// 19 to 23 Dec 2026: 24 changed notes waited on this Mac because Obsidian was closed.
    func testNotesReachGitHubWithoutObsidian() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try put("tutoring/\nfinance/\nprivate/\n", ".gitignore", mac)
        try mac.run(["add", ".gitignore"])
        try mac.run(["commit", "-qm", "Ignore"])
        let long = Date().addingTimeInterval(-600)
        for (path, text) in ["notes.md": "written an hour ago", "Masters/Äpfel & [1] *.md": "new", "internships/board.json": "{\"openings\": []}",
                             "broken.json": "{\"openings\": [}", "scripts/desk.py": "print(1)", ".obsidian/app.json": "{}", ".claude/settings.json": "{}",
                             "tutoring/students.csv": "AB", "private/x.md": "never", "typing.md": "half a sen"] {
            try put(text, path, mac)
            if path != "typing.md" { try FileManager.default.setAttributes([.modificationDate: long], ofItemAtPath: mac.root.appendingPathComponent(path).path) }
        }
        let vault = VaultGit(root: mac.root)
        let report = try await vault.pull()
        XCTAssertEqual(Set(report.paths(.code)), ["scripts/desk.py", ".claude/settings.json"])
        XCTAssertEqual(report.paths(.broken), ["broken.json"])
        XCTAssertEqual(try mac.run(["log", "-1", "--format=%s"]), "Notes changed on this Mac: Masters, internships, notes.md (3 files)\n")
        try cloud.run(["pull", "-q"])
        XCTAssertEqual(try read("notes.md", cloud), "written an hour ago")
        XCTAssertEqual(try read("Masters/Äpfel & [1] *.md", cloud), "new")
        let sent = try cloud.names(["ls-files", "-z"])
        XCTAssertEqual(Set(sent), [".gitignore", "TASKS.md", "agent/snapshot.json", "notes.md", "Masters/Äpfel & [1] *.md", "internships/board.json"])
        // ⌘R does not wait for a note to come to rest.
        try await vault.pull(byHand: true)
        try cloud.run(["pull", "-q"])
        XCTAssertEqual(try read("typing.md", cloud), "half a sen")
        // Nothing changed: no empty commit, nothing sent.
        let head = try mac.run(["rev-parse", "HEAD"])
        try await vault.pull(byHand: true)
        XCTAssertEqual(try mac.run(["rev-parse", "HEAD"]), head)
    }

    /// Many notes gone at once is held back until he says what it was. One or two are simply deleted.
    func testVanishedNotesWaitForHisAnswer() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        let names = (1...12).map { "people/\($0).md" }
        for name in names { try put("text of \(name)", name, cloud) }
        try nightlyRun(cloud)
        let vault = VaultGit(root: mac.root)
        try await vault.pull()
        func drop(_ some: [String]) throws { for name in some { try FileManager.default.removeItem(at: mac.root.appendingPathComponent(name)) } }
        func onGitHub() throws -> Int {
            try cloud.run(["pull", "-q"])
            return try cloud.names(["ls-files", "-z", "people"]).count
        }
        try drop(names)
        // One of them is still being written in elsewhere: that one comes back.
        try nightlyRun(cloud, also: ["people/3.md": "new words"])
        var report = try await vault.pull()
        XCTAssertEqual(report.paths(.gone).count, 11)
        XCTAssertEqual(try onGitHub(), 12)
        XCTAssertEqual(try read("people/3.md", mac), "new words")
        report = try await vault.settleGone(bringBack: true)
        XCTAssertEqual(report, SyncReport())
        XCTAssertEqual(try read("people/7.md", mac), "text of people/7.md")
        try drop(names)
        report = try await vault.settleGone(bringBack: false)
        XCTAssertEqual(report, SyncReport())
        XCTAssertEqual(try onGitHub(), 0)
        // A folder that moved is as many new notes as gone ones.
        for name in names { try put("text", name.replacingOccurrences(of: "people", with: "a"), mac) }
        try await vault.pull(byHand: true)
        try FileManager.default.moveItem(at: mac.root.appendingPathComponent("a"), to: mac.root.appendingPathComponent("b"))
        report = try await vault.pull(byHand: true)
        XCTAssertEqual(report, SyncReport())
        XCTAssertEqual(try cloud.run(["pull", "-q"]) + cloud.names(["ls-files", "-z", "a", "b"]).filter { $0.hasPrefix("b/") }.count.description, "12")
    }

    /// The scan on GitHub and a click on this Mac changed the same list, a picture changed twice, and one side deleted a note.
    func testTheOpeningsArePutTogetherOneByOne() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        func board(_ rows: [(id: String, title: String, status: String, notes: String)]) -> String {
            let list = rows.map { "    {\n      \"id\": \"\($0.id)\",\n      \"notes\": \"\($0.notes)\",\n      \"status\": \"\($0.status)\",\n      \"title\": \"\($0.title)\"\n    }" }
            return "{\n  \"openings\": [\n\(list.joined(separator: ",\n"))\n  ]\n}\n"
        }
        let path = "internships/board.json"
        for (name, data) in ["pic.png": Data([0, 1, 2]), "old.md": Data("old".utf8), "gone.md": Data("gone".utf8)] { try data.write(to: cloud.root.appendingPathComponent(name)) }
        try nightlyRun(cloud, also: [path: board([("o-1-1", "One", "Not started", "a"), ("o-1-2", "Two", "Not started", "b"), ("o-1-3", "Three", "Not started", "c")])])
        let vault = VaultGit(root: mac.root)
        try await vault.pull()
        // The scan: a remark on One, Three taken out, a new one.
        try Data([0, 9]).write(to: cloud.root.appendingPathComponent("pic.png"))
        try FileManager.default.removeItem(at: cloud.root.appendingPathComponent("old.md"))
        try nightlyRun(cloud, also: [path: board([("o-1-1", "One", "Not started", "a [check 2026-12-21] closed"), ("o-1-2", "Two", "Not started", "b"), ("o-1-4", "From GitHub", "Not started", "")]),
                                     "gone.md": "still wanted"])
        // This Mac: One applied to, with a remark, Two taken out, another new one with the same number.
        try put(board([("o-1-1", "One", "Applied", "a [audit 2026-12-19] fine"), ("o-1-3", "Three", "Not started", "c"), ("o-1-4", "From the Mac", "Not started", "")]), path, mac)
        try Data([0, 5]).write(to: mac.root.appendingPathComponent("pic.png"))
        try put("old, and changed here", "old.md", mac)
        try FileManager.default.removeItem(at: mac.root.appendingPathComponent("gone.md"))
        let report = try await vault.pull()
        XCTAssertEqual(try read(path, mac), board([("o-1-1", "One", "Applied", "a [audit 2026-12-19] fine [check 2026-12-21] closed"),
                                                   ("o-1-4", "From the Mac", "Not started", ""), ("o-1-1".replacingOccurrences(of: "1-1", with: "1-2"), "From GitHub", "Not started", "")]))
        XCTAssertEqual(report.joined, ["pic.png"], "a list needs no second look")
        XCTAssertEqual(try Data(contentsOf: mac.root.appendingPathComponent("pic.png")), Data([0, 5]))
        XCTAssertEqual(try Data(contentsOf: mac.root.appendingPathComponent("pic (from GitHub).png")), Data([0, 9]))
        XCTAssertEqual(try read("old.md", mac), "old, and changed here", "deleted there, changed here: it stays")
        XCTAssertEqual(try read("gone.md", mac), "still wanted", "deleted here, changed there: it stays")
        XCTAssertEqual(try mac.run(["rev-list", "--left-right", "--count", "@{u}...HEAD"]), "0\t0\n")
        XCTAssertEqual(try mac.run(["status", "--porcelain"]), "")
    }

    /// GitHub gets something new between the fetch and the push: Desk takes it in and sends once more.
    func testAPushThatCameTooLateIsRepeated() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        try put("from the scan", "scan.md", cloud)
        try cloud.run(["add", "-A"])
        try cloud.run(["commit", "-qm", "Scan"])
        let hook = mac.root.appendingPathComponent(".git/hooks/pre-push"), done = folder.appendingPathComponent("done").path
        try FileManager.default.createDirectory(at: hook.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\n[ -e '\(done)' ] || { touch '\(done)'; unset GIT_DIR GIT_WORK_TREE; git -C '\(cloud.root.path)' push -q; }\n".write(to: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
        try put("- [x] a\n", "TASKS.md", mac)
        try await VaultGit(root: mac.root).commitAndSync(paths: ["TASKS.md"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: done))
        XCTAssertEqual(try read("scan.md", mac), "from the scan")
        XCTAssertEqual(try mac.run(["rev-list", "--left-right", "--count", "@{u}...HEAD"]), "0\t0\n")
    }

    /// The two versions were put together, then the push failed: the next sync that works still says so.
    func testAJoinedNoteIsToldAfterAFailedPush() async throws {
        let (folder, mac, cloud) = try twoClones()
        defer { try? FileManager.default.removeItem(at: folder) }
        let hook = mac.root.appendingPathComponent(".git/hooks/pre-push")
        try FileManager.default.createDirectory(at: hook.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\nexit 1\n".write(to: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
        try nightlyRun(cloud, also: ["notes.md": "note\ntheirs\n"])
        try put("note\nmine\n", "notes.md", mac)
        let vault = VaultGit(root: mac.root)
        do {
            try await vault.pull()
            XCTFail("the push was refused")
        } catch {}
        XCTAssertEqual(try read("notes.md", mac), "note\nmine\n\ntheirs\n")
        try FileManager.default.removeItem(at: hook)
        var report = try await vault.pull()
        XCTAssertEqual(report.joined, ["notes.md"])
        report = try await vault.pull()
        XCTAssertEqual(report.joined, [], "once is enough")
    }

    func testTwoVersionsOfAText() {
        func join(_ base: String, _ mine: String, _ theirs: String) -> String? { NoteJoin.text(mine: mine, base: base, theirs: theirs) }
        // Different places: git knows, and both are taken.
        XCTAssertEqual(join("a\n\nb\n\nc\n", "A\n\nb\n\nc\n", "a\n\nb\n\nC\n"), "A\n\nb\n\nC\n")
        // One item stays one item, and a tick on either side counts.
        XCTAssertEqual(join("- [ ] one\n- [ ] two\n", "- [x] one\n- [ ] two\n- [ ] mine\n", "- [ ] one\n- [x] two\n- [ ] theirs\n"),
                       "- [x] one\n- [x] two\n- [ ] mine\n- [ ] theirs\n")
        XCTAssertEqual(join("", "- [ ] same\n", "- [x] same\n- [ ] more\n"), "- [x] same\n- [ ] more\n")
        // What one side took out does not come back with the other side's words.
        XCTAssertEqual(join("keep\nold\n", "keep\nmine\n", "keep\nold\ntheirs\n"), "keep\nmine\n\ntheirs\n")
        // Front matter: a key once, with this Mac's value; new keys and the text below from both.
        XCTAssertEqual(join("---\ntitle: X\nstatus: open\n---\nText\n",
                            "---\ntitle: X\nstatus: done\n---\nMine\n",
                            "---\ntitle: X\nstatus: >\n  waiting\nnext: call\n---\nTheirs\n"),
                       "---\ntitle: X\nstatus: done\nnext: call\n---\nMine\n\nTheirs\n")
        XCTAssertEqual(join("---\na: 1\nb: 1\n---\n", "---\na: 1\nb: 2\n---\n", "---\na: >\n  long\nb: 1\n---\n"), "---\na: >\n  long\nb: 2\n---\n")
        // Rows of a table and lines of a log stay together.
        XCTAssertEqual(join("| a |\n", "| a |\n| b |\n", "| a |\n| c |\n"), "| a |\n| b |\n| c |\n")
        XCTAssertEqual(NoteJoin.text(mine: "1\n2\n", base: "1\n", theirs: "1\n3\n", isMarkdown: false), "1\n2\n3\n")
        XCTAssertNil(NoteJoin.joined(path: "a.pdf", mine: Data([0, 1]), base: nil, theirs: Data([0, 2])))
    }

    func testTwoVersionsOfAJSONFile() throws {
        // Every JSON file of the demo is read and written back without losing anything; Python's own format, letter by letter.
        let python = "{\n  \"a\": [],\n  \"b\": {},\n  \"n\": [\n    1.0,\n    -2e5,\n    true,\n    null\n  ],\n  \"ä\": \"\\\"é\\\\ 😀\\n\\u0001\"\n}"
        XCTAssertEqual(JSONText(python)?.written(sortedKeys: true), python)
        for path in ["contacts/board.json", "internships/board.json", "desk/settings.json"] {
            let text = try String(contentsOf: DemoVault.url.appendingPathComponent(path), encoding: .utf8)
            let read = try XCTUnwrap(JSONText(text))
            XCTAssertEqual(JSONText(read.written(sortedKeys: false)), read, path)
        }
        XCTAssertNil(JSONText("{\"a\": 1"))
        XCTAssertNil(JSONText("{} {}"))
        func join(_ base: String, _ mine: String, _ theirs: String) -> String? {
            NoteJoin.json(mine: mine, base: base, theirs: theirs)?.split(whereSeparator: \.isWhitespace).joined()
        }
        // Another key on each side, and the same one on both: this Mac's value. The order of the keys stays.
        XCTAssertEqual(join(#"{"z":1,"a":1,"b":1}"#, #"{"z":2,"a":1,"b":2}"#, #"{"z":1,"a":3,"b":3,"new":4}"#), #"{"z":2,"a":3,"b":2,"new":4}"#)
        XCTAssertEqual(join(#"["a","b"]"#, #"["a","b","c"]"#, #"["b","d"]"#), #"["b","c","d"]"#)
        // One side can't be read: the other one counts.
        XCTAssertEqual(join("{}", "{", #"{"a":1}"#), #"{"a":1}"#)
        XCTAssertEqual(join("{}", #"{"a":1}"#, "{"), #"{"a":1}"#)
        XCTAssertNil(join("{}", "{", "}"))
        // An entry taken out on one side stays out, unless its status moved on the other.
        XCTAssertEqual(join(#"[{"id":"a-1","status":"x"},{"id":"a-2","status":"x"}]"#, #"[]"#, #"[{"id":"a-1","status":"x","seen":1},{"id":"a-2","status":"y"}]"#),
                       #"[{"id":"a-2","status":"y"}]"#)
    }

    func testAMissingNetworkIsToldApart() {
        XCTAssertTrue(Git.Failure(message: "git fetch: fatal: unable to access 'https://github.com/a/b.git/': Could not resolve host: github.com").isOffline)
        XCTAssertFalse(Git.Failure(message: "git pull: fatal: Not possible to fast-forward, aborting.").isOffline)
    }

    /// GitHub refusing access is not a missing network, so it is said at once.
    func testARefusedAccessIsNotAMissingNetwork() {
        XCTAssertFalse(Git.Failure(message: "git push: fatal: unable to access 'https://github.com/a/b.git/': The requested URL returned error: 403").isOffline)
        XCTAssertTrue(Git.Failure(message: "git push: fatal: unable to access 'https://github.com/a/b.git/': The requested URL returned error: 503").isOffline)
    }
}

/// What Jose clicks or types is never lost, and never lands in the wrong place.
final class SafeEditTests: XCTestCase {
    @MainActor
    private func liveStore(_ vault: URL, _ calendar: FakeCalendar? = nil) -> Store {
        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        return Store(prefs: prefs, calendar: calendar ?? FakeCalendar())
    }

    /// A live store after its first sync.
    @MainActor private func syncedStore(_ vault: URL) async -> Store {
        let store = liveStore(vault)
        store.syncNow()
        await store.settle()
        return store
    }

    private func tickOnDisk(_ vault: URL) throws {
        let file = vault.appendingPathComponent("TASKS.md")
        var text = try String(contentsOf: file, encoding: .utf8)
        text.replaceSubrange(try XCTUnwrap(text.range(of: "- [ ]")), with: "- [x]")
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// A tick in the quant plan changes one byte of its note on the disk, joins what Obsidian wrote meanwhile, and is sent. A code that
    /// is there twice leaves the file alone.
    @MainActor
    func testALiveQuantTickChangesOneByte() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let file = vault.appendingPathComponent(VaultData.quantProgressFile), plan = vault.appendingPathComponent(VaultData.quantPlanFile)
        let planBefore = try Data(contentsOf: plan)
        let store = await syncedStore(vault)
        XCTAssertEqual(store.mode, .live)
        let item = try XCTUnwrap(store.d.quant?.items.first { $0.id == "w02-b" })
        // He ticks another one in Obsidian a moment before: Desk reads the note again right before it writes.
        var note = try String(contentsOf: file, encoding: .utf8)
        note = try Parse.settingTick(in: note, code: "w02-d", done: true).get() + "\nA line of his own.\n"
        try note.write(to: file, atomically: true, encoding: .utf8)
        let before = try Data(contentsOf: file)
        XCTAssertTrue(store.setQuant(item, done: true))
        await store.settle()
        let after = try Data(contentsOf: file)
        XCTAssertEqual(after.count, before.count)
        let changed = zip(before, after).filter { pair in pair.0 != pair.1 }
        XCTAssertEqual(changed.count, 1)
        XCTAssertTrue(store.d.isDone(item))
        let other = try XCTUnwrap(store.d.quant?.items.first { $0.id == "w02-d" })
        XCTAssertTrue(store.d.isDone(other))
        XCTAssertEqual(try git.run(["status", "--porcelain"]), "")
        XCTAssertTrue(try git.run(["log", "--format=%s"]).contains("Desk: tick in Career/Quant/Quant progress.md"))
        XCTAssertEqual(try Data(contentsOf: plan), planBefore)

        let copied = try String(contentsOf: file, encoding: .utf8) + "- [ ] A copy ^w02-b\n"
        try copied.write(to: file, atomically: true, encoding: .utf8)
        let twice = try Data(contentsOf: file)
        XCTAssertFalse(store.setQuant(item, done: false))
        await store.settle()
        XCTAssertEqual(try Data(contentsOf: file), twice)
        let banner = store.banner ?? "no banner"
        XCTAssertTrue(banner.contains("2 lines that end in ^w02-b"), banner)
    }

    /// Under a locked screen nothing is drawn. Back in view Desk catches up at once, also after a sync in between.
    @MainActor func testNothingIsDrawnWhileNobodyLooks() async throws {
        let (base, vault, _) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = await syncedStore(vault), done = store.data.tasks.filter(\.done).count
        try tickOnDisk(vault)
        store.keepUp(syncAfter: 0, visible: false)
        XCTAssertTrue(store.syncing, "a sync comes all the same")
        await store.settle()
        XCTAssertEqual(store.data.tasks.filter(\.done).count, done)
        store.keepUp(syncAfter: 15)
        XCTAssertEqual(store.data.tasks.filter(\.done).count, done + 1)
    }

    /// A changed note goes out once it has been still for 3 minutes, not at the next quarter of an hour.
    @MainActor func testAChangedNoteIsSentOnceItIsStill() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = await syncedStore(vault)
        let file = vault.appendingPathComponent("projects/new.md")
        try "hello".write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)], ofItemAtPath: file.path)
        store.keepUp(syncAfter: 15)
        XCTAssertFalse(store.syncing)
        store.keepUp(syncAfter: 15, now: Date().addingTimeInterval(200))
        XCTAssertTrue(store.syncing)
        await store.settle()
        XCTAssertEqual(try git.run(["show", "origin/main:projects/new.md"]), "hello")
        store.keepUp(syncAfter: 15, now: Date().addingTimeInterval(400))
        XCTAssertFalse(store.syncing, "nothing has changed since")
    }

    /// The Mac goes to sleep: what was saved a second ago is on GitHub before that. Not async, as in the app: the main thread waits.
    @MainActor func testNotesGoOutBeforeTheMacSleeps() throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = liveStore(vault)
        XCTAssertFalse(store.hasUnsentNotes)
        try "good night".write(to: vault.appendingPathComponent("projects/new.md"), atomically: true, encoding: .utf8)
        XCTAssertTrue(store.hasUnsentNotes)
        store.sendBeforeSleep()
        XCTAssertEqual(try git.run(["show", "origin/main:projects/new.md"]), "good night")
        XCTAssertFalse(store.hasUnsentNotes)
    }

    /// Desk need not stay open: a note saved a moment before it was opened, and it was closed again soon after.
    @MainActor func testANoteSavedJustBeforeOpeningIsNotForgotten() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        try "just now".write(to: vault.appendingPathComponent("projects/new.md"), atomically: true, encoding: .utf8)
        let store = liveStore(vault)
        store.sync()
        await store.settle()
        XCTAssertThrowsError(try git.run(["show", "origin/main:projects/new.md"]), "it may still be being written")
        store.keepUp(syncAfter: 15, now: Date().addingTimeInterval(200))
        XCTAssertTrue(store.syncing, "tried again after 3 minutes, not after 15")
        await store.settle()
        await store.finishBeforeQuit()
        await store.settle()
        XCTAssertEqual(try git.run(["show", "origin/main:projects/new.md"]), "just now")
        XCTAssertFalse(store.hasUnsentNotes)
    }

    /// Saved without a network, or while a sync ran: quitting still knows about it.
    @MainActor func testQuittingAsksGitWhatIsMissing() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = await syncedStore(vault), new = vault.appendingPathComponent("projects/new.md")
        store.sync()
        try "during a sync".write(to: new, atomically: true, encoding: .utf8)
        await store.settle()
        XCTAssertTrue(store.hasUnsentNotes)
        try git.run(["add", "-A"])
        try git.run(["commit", "-m", "Never sent"])
        XCTAssertTrue(store.hasUnsentNotes)
        await store.finishBeforeQuit()
        await store.settle()
        XCTAssertEqual(try git.run(["show", "origin/main:projects/new.md"]), "during a sync")
        // A script waits for a person: quitting does not wait for it.
        try FileManager.default.createDirectory(at: vault.appendingPathComponent("scripts"), withIntermediateDirectories: true)
        try "print(1)".write(to: vault.appendingPathComponent("scripts/x.py"), atomically: true, encoding: .utf8)
        XCTAssertFalse(store.hasUnsentNotes)
    }

    @MainActor func testQuittingSendsWhatChanged() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = await syncedStore(vault)
        try "bye".write(to: vault.appendingPathComponent("projects/new.md"), atomically: true, encoding: .utf8)
        await store.finishBeforeQuit()
        // It waits for `sendPause` at most, which a busy Mac can need more than.
        await store.settle()
        XCTAssertEqual(try git.run(["show", "origin/main:projects/new.md"]), "bye")
    }

    /// A note saved in another app shows up within a minute, and the sync goes by the clock.
    @MainActor func testANoteSavedElsewhereShowsWithoutASync() async throws {
        let (base, vault, _) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = await syncedStore(vault), done = store.data.tasks.filter(\.done).count
        try tickOnDisk(vault)
        store.keepUp(syncAfter: 15)
        XCTAssertEqual(store.data.tasks.filter(\.done).count, done + 1)
        XCTAssertFalse(store.syncing, "the last sync was a moment ago")
        // By the clock: once the time has gone by, whatever slowed Desk down.
        store.keepUp(syncAfter: 0)
        XCTAssertTrue(store.syncing)
        await store.settle()
    }

    /// Nothing drifts without a line under "In step", and the line goes when the thing is settled.
    @MainActor func testWhatIsOutOfStepIsNamed() async throws {
        XCTAssertEqual(Store(prefs: Preferences(defaults: nil)).outOfStep, [], "the demo is in step")
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = liveStore(vault)
        func names() -> Set<String> { Set(store.outOfStep.map(\.id)).subtracting(["run"]) }
        store.syncNow()
        await store.settle()
        XCTAssertEqual(names(), [])
        // Changed by hand, or by another tool: ⌘R sends the note, and names the script.
        let long = Date().addingTimeInterval(-600)
        let board = try String(contentsOf: vault.appendingPathComponent(VaultData.contactsBoardFile), encoding: .utf8)
        let dates = try String(contentsOf: vault.appendingPathComponent(VaultData.deadlinesDoc), encoding: .utf8)
        for (path, text) in ["people/new.md": "hello", "scripts/x.py": "print(1)", VaultData.deadlinesCheckFile: "{\n \"checked\": \"2026-01-04\"\n}",
                             VaultData.deadlinesDoc: "| Closes | Programme |\n|---|---|\n| 1 Mar 2099 | Fjord — MSc (a maybe) |\n" + dates,
                             VaultData.contactsBoardFile: board.replacingOccurrences(of: "{\n  \"contacts\"", with: "{\n  \"checked\": \"2026-01-04\",\n  \"contacts\"")] {
            let file = vault.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: long], ofItemAtPath: file.path)
        }
        store.sync()
        await store.settle()
        // The Sunday run did not come either, until it leaves a new date, and one programme has a date but no note.
        XCTAssertTrue(names().isSuperset(of: ["code", "contacts and deadlines", "unlisted Fjord"]), "\(names())")
        XCTAssertTrue(store.outOfStep.contains { $0.detail.hasSuffix(": the contacts on Sun 4 Jan, the deadlines on Sun 4 Jan.") }, "\(store.outOfStep.map(\.detail))")
        try dates.write(to: vault.appendingPathComponent(VaultData.deadlinesDoc), atomically: true, encoding: .utf8)
        try board.write(to: vault.appendingPathComponent(VaultData.contactsBoardFile), atomically: true, encoding: .utf8)
        store.syncNow()
        await store.settle()
        XCTAssertEqual(names(), ["code", "deadlines"])
        try "{\n \"checked\": \"2099-01-04\"\n}".write(to: vault.appendingPathComponent(VaultData.deadlinesCheckFile), atomically: true, encoding: .utf8)
        store.syncNow()
        await store.settle()
        XCTAssertEqual(names(), ["code"])
        XCTAssertTrue(store.outOfStep.contains { $0.detail.contains("scripts/x.py") })
        XCTAssertEqual(try git.run(["show", "origin/main:people/new.md"]), "hello")
        // A tick in between keeps the line.
        let task = try XCTUnwrap(store.data.tasks.first { !$0.done })
        store.toggle(task)
        await store.settle()
        XCTAssertEqual(names(), ["code"])
        // A sync that fails is named until one works, also once the banner is dismissed.
        try git.run(["remote", "set-url", "origin", base.appendingPathComponent("nowhere.git").path])
        store.sync()
        await store.settle()
        store.banner = nil
        XCTAssertEqual(names(), ["code", "sync"])
        try git.run(["remote", "set-url", "origin", base.appendingPathComponent("remote.git").path])
        try FileManager.default.removeItem(at: vault.appendingPathComponent("scripts/x.py"))
        store.sync()
        await store.settle()
        XCTAssertEqual(names(), [])
        store.prefs.joinedNotes = ["people/new.md"]
        XCTAssertEqual(store.outOfStep.first { $0.id == "joined people/new.md" }?.fix, .joined("people/new.md"))
    }

    /// A helper that outlives its tool, as git's https process does on a dead network, must not hold the queue.
    func testAToolNeverHoldsDeskForEver() throws {
        let clock = ContinuousClock()
        var output: Command.Output?
        let left = try clock.measure { output = try Command.run("/bin/sh", ["-c", "sleep 6 & echo done"], timeout: 5) }
        XCTAssertEqual(output.map { String(decoding: $0.out, as: UTF8.self) }, "done\n")
        XCTAssertLessThan(left, .seconds(4))
        let slow = try clock.measure { output = try Command.run("/bin/sh", ["-c", "echo start; sleep 6"], timeout: 0.5) }
        XCTAssertEqual(output?.timedOut, true)
        XCTAssertLessThan(slow, .seconds(4))
        // More than a pipe holds, on both channels at once.
        output = try Command.run("/bin/sh", ["-c", "yes out | head -c 300000; yes err | head -c 300000 >&2"], timeout: 20)
        XCTAssertEqual([output?.out.count, output?.err.count], [300_000, 300_000])
    }

    @MainActor
    func testUndoTakesBackWhatTheClickDid() async throws {
        let (base, vault, _) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let calendar = FakeCalendar()
        let store = liveStore(vault, calendar)
        store.accept(try XCTUnwrap(store.d.toConfirm.first { $0.action == "add_event" }))
        XCTAssertEqual(calendar.added.count, 1)
        store.reopenLast()
        XCTAssertEqual(calendar.added.count, 0, "the event leaves the calendar")
        XCTAssertEqual(store.d.toConfirm.count, 2)
        // Confirm ticks the task; Undo unticks it.
        let tick = try XCTUnwrap(store.d.toConfirm.first { $0.action == "tick" })
        store.accept(tick)
        XCTAssertEqual(store.d.task(titled: tick.title)?.done, true)
        store.reopenLast()
        XCTAssertEqual(store.d.task(titled: tick.title)?.done, false)
        XCTAssertEqual(store.d.toConfirm.count, 2)
        // A task that was ticked by hand before stays ticked.
        store.toggle(try XCTUnwrap(store.d.task(titled: tick.title)))
        store.accept(tick)
        store.reopenLast()
        XCTAssertEqual(store.d.task(titled: tick.title)?.done, true)
        await store.settle()
    }

    /// In Demo an added event is on its day at once, and Undo takes it off again.
    @MainActor
    func testAnAddedEventShowsInDemo() throws {
        let store = Store()
        let row = try XCTUnwrap(store.d.toConfirm.first { $0.action == "add_event" }), day = try XCTUnwrap(row.event).start.date
        func shown() -> Bool { store.d.events(on: day).contains { $0.id == "added-\(row.id)" } }
        XCTAssertFalse(shown())
        store.accept(row)
        XCTAssertTrue(shown())
        store.reopenLast()
        XCTAssertFalse(shown())
        XCTAssertEqual(store.d.toConfirm.count, 2)
    }

    /// The click could not be recorded: the proposal stays, and the calendar is as it was.
    @MainActor
    func testAProposalStaysWhenItsClickIsNotSaved() async throws {
        let (base, vault, _) = try liveVault()
        let desk = vault.appendingPathComponent("desk").path
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: desk)
            try? FileManager.default.removeItem(at: base)
        }
        let calendar = FakeCalendar()
        let store = liveStore(vault, calendar)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: desk)
        store.accept(try XCTUnwrap(store.d.toConfirm.first { $0.action == "add_event" }))
        XCTAssertNotNil(store.banner)
        XCTAssertEqual(calendar.added.count, 0)
        XCTAssertEqual(store.d.toConfirm.count, 2)
        XCTAssertNil(store.lastDecided)
        // A good sync does not wipe the message about an edit that was lost.
        store.sync()
        await store.settle()
        XCTAssertNotNil(store.banner)
    }

    @MainActor
    func testAFileWithAMistakeIsNotReplaced() async throws {
        let (base, vault, _) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let broken = "{\"AB\": {\"parent\": \"Marta\", \"student\": \"Álex\" \"phone\": \"+34 600\"}}"
        for path in [VaultData.tutoringContactsFile, VaultData.categoriesFile, VaultData.budgetsFile] {
            try broken.write(to: vault.appendingPathComponent(path), atomically: true, encoding: .utf8)
        }
        let store = liveStore(vault)
        for change in [{ store.updateContact("CD", parent: "Ana") }, { store.setCategory("Coop", .health) }, { store.setBudget(.health, 50) }] {
            store.banner = nil
            change()
            XCTAssertTrue(store.banner?.contains("has a mistake in it") == true)
        }
        for path in [VaultData.tutoringContactsFile, VaultData.categoriesFile, VaultData.budgetsFile] {
            XCTAssertEqual(try String(contentsOf: vault.appendingPathComponent(path), encoding: .utf8), broken, path)
        }
        await store.settle()
    }

    /// A tick made behind a running sync is only in memory: quitting writes and commits it first.
    @MainActor
    func testQuittingSavesTheTicksThatWait() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = liveStore(vault)
        XCTAssertFalse(store.hasUnfinishedWork)
        let task = try XCTUnwrap(store.data.tasks.first { !$0.done })
        store.sync()
        store.toggle(task)
        XCTAssertTrue(store.hasUnfinishedWork)
        await store.finishBeforeQuit()
        let onDisk = Parse.tasks(try String(contentsOf: vault.appendingPathComponent(VaultData.tasksFile), encoding: .utf8), store.cal)
        XCTAssertTrue(onDisk.first { $0.line == task.line }?.done == true)
        XCTAssertEqual(try git.run(["status", "--porcelain"]), "")
    }

    /// Obsidian Git held the vault when the tick was due: the next sync commits it.
    @MainActor
    func testATickRefusedOnceIsCommittedLater() async throws {
        let (base, vault, git) = try liveVault()
        defer { try? FileManager.default.removeItem(at: base) }
        let store = liveStore(vault)
        let rebase = vault.appendingPathComponent(".git/rebase-merge")
        try FileManager.default.createDirectory(at: rebase, withIntermediateDirectories: true)
        let task = try XCTUnwrap(store.data.tasks.first { !$0.done })
        store.toggle(task)
        await store.settle()
        XCTAssertNotNil(store.banner)
        XCTAssertTrue(store.hasUnfinishedWork)
        try FileManager.default.removeItem(at: rebase)
        store.sync()
        await store.settle()
        XCTAssertNil(store.banner)
        XCTAssertFalse(store.hasUnfinishedWork)
        XCTAssertEqual(try git.run(["status", "--porcelain"]), "")
        XCTAssertEqual(try git.run(["rev-parse", "HEAD"]), try git.run(["rev-parse", "origin/main"]))
    }

    @MainActor
    func testAnotherVaultStartsClean() throws {
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("desk-other-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: vault) }
        try FileManager.default.copyItem(at: DemoVault.url, to: vault)
        let store = Store()
        store.dismiss(try XCTUnwrap(store.d.toConfirm.first))
        store.open(.row("email-1"))
        store.query = "corvid"
        let decisions = try Data(contentsOf: vault.appendingPathComponent(VaultData.decisionsFile))
        store.prefs.vaultPath = vault.path
        store.prefs.wantsLive = true
        store.resolveMode()
        XCTAssertEqual(store.mode, .live)
        XCTAssertNil(store.selection)
        XCTAssertFalse(store.inspectorOpen)
        XCTAssertEqual(store.query, "")
        // Undo would write about the demo's proposal into this vault.
        store.reopenLast()
        XCTAssertEqual(try Data(contentsOf: vault.appendingPathComponent(VaultData.decisionsFile)), decisions)
    }

    @MainActor
    func testDemoLeavesTheLiveDaysStartAlone() throws {
        let prefs = Preferences(defaults: nil)
        let live = DayStart(day: "2026-11-11", key: "live", groups: [9])
        prefs.dayStart = live
        let store = Store(prefs: prefs)
        XCTAssertEqual(store.mode, .demo)
        XCTAssertEqual(prefs.dayStart, live)
        XCTAssertEqual(store.d.studyQuota, 2, "and the demo's own day has a lecture and a sheet")
    }

    @MainActor
    func testAnEmptyPathIsNoVault() {
        let prefs = Preferences(defaults: nil)
        prefs.wantsLive = true
        prefs.vaultPath = "  "
        XCTAssertFalse(prefs.vaultExists)
        XCTAssertEqual(Store(prefs: prefs).mode, .demo)
    }

    /// EventKit ends an all-day event a second before midnight; Desk's own files end it at the midnight after.
    func testAWeekendIsATrip() throws {
        let cal = DeskCalendar(timeZone: "Europe/Madrid")
        func date(_ iso: String) throws -> Date { try XCTUnwrap(Parse.stamp(iso, cal)).date }
        let saturday = try date("2026-11-14T00:00:00+01:00")
        func trip(_ end: String) throws -> CalEvent {
            CalEvent(id: "x", calendar: "Trips", title: "Lisbon", start: saturday, end: EventKitCalendar.allDayEnd(try date(end), start: saturday, cal.calendar), allDay: true)
        }
        XCTAssertEqual(try trip("2026-11-15T23:59:59+01:00").end, try date("2026-11-16T00:00:00+01:00"))
        XCTAssertEqual(try trip("2026-11-16T00:00:00+01:00").end, try date("2026-11-16T00:00:00+01:00"))
        XCTAssertTrue(EventKitCalendar.isLong(try trip("2026-11-15T23:59:59+01:00"), cal.calendar))
        XCTAssertFalse(EventKitCalendar.isLong(try trip("2026-11-14T23:59:59+01:00"), cal.calendar))
        // Four days away are counted as four, with the last one in.
        var data = VaultData()
        data.cal = cal
        data.trips = [CalEvent(id: "x", calendar: "Trips", title: "LISBON", start: saturday, end: try trip("2026-11-17T23:59:59+01:00").end, allDay: true)]
        XCTAssertEqual(Derived(data: data, now: try date("2026-12-01T09:00:00+01:00")).trips.first?.days, 4)
    }
}

/// A copy of the demo vault in a throwaway git repo with a local "remote": never the real vault.
private func liveVault() throws -> (base: URL, vault: URL, git: Git) {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent("desk-test-\(UUID().uuidString)")
    let remote = base.appendingPathComponent("remote.git")
    let vault = base.appendingPathComponent("vault")
    try fm.createDirectory(at: remote, withIntermediateDirectories: true)
    try Git(root: remote).run(["init", "--bare", "--initial-branch=main"])
    try fm.copyItem(at: DemoVault.url, to: vault)
    let git = Git(root: vault)
    try git.run(["init", "--initial-branch=main"])
    for (key, value) in [("user.name", "Desk Test"), ("user.email", "desk@example.invalid"), ("commit.gpgsign", "false")] {
        try git.run(["config", key, value])
    }
    try "tutoring/\n".write(to: vault.appendingPathComponent(".gitignore"), atomically: true, encoding: .utf8)
    try git.run(["add", "-A"])
    try git.run(["commit", "-m", "Seed"])
    try git.run(["remote", "add", "origin", remote.path])
    try git.run(["push", "-u", "origin", "main"])
    return (base, vault, git)
}

@MainActor
final class FakeCalendar: CalendarSource {
    struct Added { let title: String; let start: Date; let end: Date; let allDay: Bool }
    var added: [Added] = []
    func requestAccess() async -> Bool { true }
    func events(from start: Date, to end: Date) async -> [CalEvent] {
        added.map { CalEvent(id: $0.title, calendar: "Desk", title: $0.title, start: $0.start, end: $0.end, allDay: $0.allDay) }
    }
    func trips(from start: Date, to end: Date) async -> [CalEvent] { [] }
    func add(title: String, start: Date, end: Date, allDay: Bool) throws -> String? {
        added.append(Added(title: title, start: start, end: end, allDay: allDay))
        return title
    }
    func remove(_ id: String) throws { added.removeAll { $0.title == id } }
}
