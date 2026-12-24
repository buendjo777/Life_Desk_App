import XCTest
@testable import Desk

/// The values worked out by code, at the demo clock (Wed 11 Nov 2026, 08:12).
final class DerivedTests: XCTestCase {
    let cal = DeskCalendar(timeZone: "Europe/Madrid")
    lazy var data = VaultData.load(VaultReader(root: DemoVault.url))
    lazy var demoNow = Parse.day(data.settings.demoToday, cal)!
    lazy var d = Derived(data: data, now: demoNow)

    func at(_ iso: String) -> Derived { Derived(data: data, now: Parse.stamp(iso, cal)!.date) }

    func testTodayLists() {
        XCTAssertEqual(d.focus.count, 3)
        XCTAssertEqual(d.dueToday.count, 4)
        XCTAssertEqual(d.dueList.map(\.title), ["Renew the gym membership"])
        XCTAssertEqual(d.leftovers.count, 3)
        XCTAssertEqual(d.toConfirm.count, 2)
    }

    func testDecidedProposalsLeaveTheQueue() {
        var decided = data
        decided.decisions.append(Decision(at: Stamp(date: demoNow, hasTime: true), row: "confirm-event-corvid", action: "dismiss"))
        XCTAssertEqual(Derived(data: decided, now: demoNow).toConfirm.map(\.id), ["confirm-tick-pulsewave"])
        decided.decisions.append(Decision(at: Stamp(date: demoNow.addingTimeInterval(60), hasTime: true), row: "confirm-event-corvid", action: "reopen"))
        XCTAssertEqual(Derived(data: decided, now: demoNow).toConfirm.count, 2)
    }

    func testPastDeadlinesMoveBack() throws {
        // A minute after the exam starts it has left every countdown, to the minute, not at midnight.
        let after = at("2026-11-27T10:31:00+01:00")
        XCTAssertEqual(after.countdown(to: try XCTUnwrap(Parse.stamp("2026-11-27T10:30:00+01:00", cal)).date), -1)
        XCTAssertFalse(after.deadlines.contains(where: \.isExam))
        // Studying folds into "Expecting results": no target, a short summary.
        XCTAssertFalse(d.examDone)
        XCTAssertTrue(after.examDone)
        XCTAssertNil(after.studyTarget)
        // With a quant plan the page goes on with that (QuantTests). Without one it says the exam is done.
        var alone = data
        alone.quant = nil
        XCTAssertEqual(Derived(data: alone, now: after.now).studyingSummary.first?.text, "Exam done")
        // Closed programmes sit behind the open ones.
        let cards = at("2027-01-20T12:00:00+01:00").uniCards
        let firstClosed = try XCTUnwrap(cards.firstIndex(where: \.isClosed))
        XCTAssertGreaterThan(firstClosed, 0)
        XCTAssertTrue(cards[firstClosed...].allSatisfy(\.isClosed))
    }

    func testTimeZones() throws {
        // Shown in Miami, with Madrid as home: a written time keeps its own zone, a day stays that day in Miami.
        let miami = DeskCalendar(timeZone: "America/New_York", home: "Europe/Madrid")
        let eth = try XCTUnwrap(Parse.looseDate("**30 Nov 2026, 11:59 CET**", miami))
        XCTAssertEqual(eth.date, try XCTUnwrap(Parse.stamp("2026-11-30T11:59:00+01:00", miami)).date)
        let imperial = try XCTUnwrap(Parse.looseDate("6 Jan 2027, 23:59 UK", miami))
        XCTAssertEqual(imperial.date, try XCTUnwrap(Parse.stamp("2027-01-06T23:59:00Z", miami)).date)
        let bare = try XCTUnwrap(Parse.looseDate("15 Dec 2026, 18:00", miami))
        XCTAssertEqual(bare.date, try XCTUnwrap(Parse.stamp("2026-12-15T18:00:00+01:00", miami)).date)
        XCTAssertEqual(miami.format(try XCTUnwrap(Parse.day("2026-12-15", miami)), "d MMM HH:mm"), "15 Dec 00:00")
        // A day-only deadline is open all that day, and closes when it ends.
        let d = Derived(data: data, now: try XCTUnwrap(Parse.stamp("2026-12-15T22:00:00+01:00", cal)).date)
        let day = Stamp(date: try XCTUnwrap(Parse.day("2026-12-15", cal)), hasTime: false)
        XCTAssertEqual(d.daysLeft(day), 0)
        XCTAssertEqual(Derived(data: data, now: try XCTUnwrap(Parse.stamp("2026-12-16T00:01:00+01:00", cal)).date).daysLeft(day), -1)
    }

    func testDeadlines() {
        XCTAssertEqual(d.deadlines.prefix(3).map(\.short), ["Exam", "Alpine", "Lakeside"])
        XCTAssertEqual(d.deadlines.prefix(3).map(\.daysLeft), [16, 19, 34])
        XCTAssertEqual(d.deadlines.count, 6)
        // The master doc wins over the snapshot row for a linked programme.
        XCTAssertEqual(cal.time(d.deadlines[1].date), "11:59")
    }

    func testOneApplicationWindowShowsOnceOnTheCard() throws {
        // Two uni files can share one window: one line of the table is about both.
        var shared = data
        var twin = try XCTUnwrap(shared.unis.first { $0.path == "uni/alpine-bme.md" })
        twin.path = "uni/alpine-twin.md"
        twin.title = "Alpine Institute of Technology · MSc Robotics"
        twin.deadlineRow = "deadline-alpine-twin"
        shared.unis.append(twin)
        let derived = Derived(data: shared, now: demoNow)
        XCTAssertEqual(derived.deadlines.count, 7)
        XCTAssertEqual(derived.distinctDeadlines.prefix(3).map(\.short), ["Exam", "Alpine", "Lakeside"])
    }

    /// 17 to 23 Dec 2026: the nightly run still knew the old programme, so the new one had no date anywhere.
    /// "6 Jan, 23:59 UK" is 00:59 on the 7th in Madrid: due on the 6th, as his notes say, and open until the moment itself.
    func testADeadlineIsDueOnTheDayTheNotesName() throws {
        var notes = VaultData()
        notes.masterDeadlines = Parse.masterDeadlines("""
        | Closes | Programme |
        |---|---|
        | **6 Jan 2027, 23:59 UK** | Isle — MSc |
        | 2027-01-15 23:59 ET | Harbor — MSE |
        | **15 Jan 2027** | Dune — MEng |
        | 16 Jan 2027, 11:59 CET | Alpine — MSc |
        """, cal)
        notes.unis = ["Isle", "Harbor", "Dune", "Alpine"].map {
            UniProgramme(path: "uni/\($0).md", title: "\($0) · MSc", deadlineRow: "", comparisonHeading: "", items: [])
        }
        func look(_ time: String) throws -> Derived { Derived(data: notes, now: try XCTUnwrap(Parse.stamp(time, cal)).date) }
        let d = try look("2026-12-23T08:00:00+01:00")
        XCTAssertEqual(d.deadlines.map { cal.isoDay($0.date) }, ["2027-01-06", "2027-01-15", "2027-01-15", "2027-01-16"])
        XCTAssertEqual(d.deadlines.map(\.daysLeft), [14, 23, 23, 24])
        XCTAssertEqual(d.uniCards.map(\.daysLeft), [14, 23, 23, 24])
        XCTAssertEqual(d.uniCards.first?.closes.map(cal.isoStamp), "2027-01-07T00:59:00+01:00")
        // In the night after, it is due today until the minute it closes.
        XCTAssertEqual(try look("2027-01-07T00:30:00+01:00").deadlines.first?.daysLeft, 0)
        XCTAssertEqual(try look("2027-01-07T00:30:00+01:00").uniCards.first?.isClosed, false)
        XCTAssertEqual(try look("2027-01-07T00:59:00+01:00").deadlines.map(\.short), ["Harbor", "Dune", "Alpine"])
    }

    /// Two more things that could drift where nobody looks: a section the comparison does not have, and a scan that did not come.
    func testAMissingSectionAndAMissedScan() throws {
        var notes = VaultData()
        notes.docs[VaultData.comparisonDoc] = "### Lakeside Tech — MS BMED — LIVE (16 Dec 2026)\ngood\n### Harbor\nbad"
        notes.unis = [("Lakeside Tech", "Lakeside Tech — MS BMED"), ("Isle", "Isle — MSc"), ("Dune", "")].map {
            UniProgramme(path: "uni/\($0.0).md", title: "\($0.0) · MSc", deadlineRow: "", comparisonHeading: $0.1, items: [])
        }
        notes.openingsChecked = Parse.lastChecked("[check the site] [scan 2026-12-07] [check 2026-12-14] page gone", cal)
        func look(_ day: String) throws -> Derived { Derived(data: notes, now: try XCTUnwrap(Parse.stamp("\(day)T09:00:00+01:00", cal)).date) }
        XCTAssertEqual(try look("2026-12-21").uncomparedProgrammes.map(\.school), ["Isle"])
        XCTAssertNil(try look("2026-12-21").scanMissedSince, "it comes this morning")
        XCTAssertEqual(try look("2026-12-22").scanMissedSince.map(cal.isoDay), "2026-12-14")
        XCTAssertEqual(Parse.lastChecked("{\n  \"checked\": \"2026-12-28\",\n  \"openings\": [\"[check 2026-12-21]\"]\n}", cal).map(cal.isoDay), "2026-12-28")
        XCTAssertNil(Parse.lastChecked("{\"openings\": []}", cal))
        // What the Sunday run compares, the same way.
        notes.contactsChecked = Parse.lastChecked("{\n  \"checked\": \"2026-12-13\",\n  \"contacts\": []\n}", cal)
        XCTAssertEqual(try look("2026-12-20").sundayMissed.map(\.what), [], "it comes this afternoon")
        XCTAssertEqual(try look("2026-12-21").sundayMissed.map(\.what), ["contacts"])
        notes.deadlinesChecked = Parse.lastChecked("{\n \"checked\": \"2026-12-12\",\n \"calendar\": [\"| 6 Jan 2027 | Isle |\"]\n}", cal)
        XCTAssertEqual(try look("2026-12-21").sundayMissed.map(\.what), ["contacts", "deadlines"])
        XCTAssertEqual(try look("2026-12-21").sundayMissed.map { cal.isoDay($0.since) }, ["2026-12-13", "2026-12-12"])
    }

    func testASwappedProgrammeNeedsOnlyTheNotes() throws {
        let table = """
        ## The calendar, in order

        | Closes | Programme | Round |
        |---|---|---|
        | **3 Nov 2026** | Dune — MEng BME | Round 1 |
        | **16 Dec 2026** | Not used: Lakeside Tech — MS ECE | dropped |
        | **6 Jan 2027, 23:59 UK** | Isle, London — MSc BME | Round 2 |
        | **1 Feb 2027** | **Lakeside Tech — MS BMED** | this one |
        | **15 Mar 2027** | Dune — MEng BME | Round 3 |
        | **19 Jan 2027** | Dune — MEng BME | Round 2 |
        | **10 Mar 2027** | Älpine — MSc | Round 2 |
        | **2 Nov 2026** | Harbor — MSE | closed |
        | **15 Jul 2027** | *(Northbridge — MSc, not on the list)* | single date |

        ## Other schools

        | Programme | Closes |
        |---|---|
        | Lakeside Tech — MS Something | 20 Dec 2026 |
        """
        func uni(_ title: String, _ row: String = "", submitted: Bool = false) -> UniProgramme {
            UniProgramme(path: "uni/\(title.prefix(4)).md", title: title, deadlineRow: row, comparisonHeading: "",
                         items: submitted ? [Check(title: "Submitted", done: true, line: 1)] : [])
        }
        var notes = VaultData()
        notes.masterDeadlines = Parse.masterDeadlines(table, cal)
        notes.unis = [uni("Lakeside Tech · MS BMED", "deadline-lakeside-bmed"), uni("Isle · MSc"), uni("Dune · MEng"), uni("Harbor · MSE"),
                      uni("Alpine · MSc", "deadline-alpine", submitted: true), uni("Tech · MSc")]
        // What the run still says: a programme that is gone, one that is submitted, and the exam.
        let old = try XCTUnwrap(Parse.stamp("2026-12-24", cal))
        notes.rows = [
            SnapshotRow(id: "deadline-lakeside-ece", section: .deadline, title: "Lakeside Tech · MS ECE", when: old, source: VaultData.deadlinesDoc),
            SnapshotRow(id: "deadline-alpine", section: .deadline, title: "Alpine · MSc", when: old, source: VaultData.deadlinesDoc),
            SnapshotRow(id: "deadline-exam", section: .deadline, title: "Retake", when: old, source: "study/x.md"),
        ]
        let d = Derived(data: notes, now: try XCTUnwrap(Parse.stamp("2026-12-23T08:00:00+01:00", cal)).date)
        XCTAssertEqual(d.deadlines.map(\.short), ["Exam", "Isle", "Dune", "Lakeside"])
        XCTAssertEqual(d.deadlines.map(\.daysLeft), [1, 14, 27, 40])
        let cards = Dictionary(uniqueKeysWithValues: d.uniCards.map { ($0.school, $0) })
        XCTAssertEqual(cards["Lakeside Tech"]?.daysLeft, 40)
        XCTAssertEqual(cards["Harbor"]?.isClosed, true, "every round has passed")
        XCTAssertNil(cards["Alpine"]?.deadline, "sent: nothing left to close")
        XCTAssertNil(cards["Tech"]?.deadline, "half a name is no match")
        XCTAssertEqual(d.unlistedSchools, [])
        // Without any note, the run's rows are all there is, and the open programmes of the table are named.
        notes.unis = []
        XCTAssertEqual(Derived(data: notes, now: d.now).deadlines.count, 3)
        XCTAssertEqual(Derived(data: notes, now: d.now).unlistedSchools, ["Isle, London", "Lakeside Tech", "Dune", "Älpine"])
    }

    /// The run says what it could not do; one slip that it recovers from is not worth a warning, two in a row are.
    func testWhatTheRunCouldNotDo() {
        func run(_ day: Int, _ failures: [String]) -> Run {
            let start = Stamp(date: cal.date(year: 2026, month: 12, day: day, hour: 6, minute: 18) ?? Date(), hasTime: true)
            return Run(startedAt: start, finishedAt: start, status: "ok", mode: "nightly", failures: failures)
        }
        func problems(_ runs: [Run]) -> [String] {
            var data = VaultData()
            data.runs = runs
            return Derived(data: data, now: demoNow).runProblems.map { "\($0.text) x\($0.runs)" }
        }
        let date = "deadlines: no future date for deadline-lakeside"
        XCTAssertEqual(problems([run(20, [date]), run(21, [date, "calendar: 1 unreadable line(s)"])]), ["No future date for deadline-lakeside x2"])
        XCTAssertEqual(problems([run(20, ["calendar: 2 unreadable line(s)"]), run(21, ["calendar: 1 unreadable line(s)"])]), ["Calendar: 1 unreadable line(s) x2"])
        XCTAssertEqual(problems([run(20, []), run(21, ["the injection eval has not passed for this version: email skipped"])]).count, 1)
        XCTAssertEqual(problems([run(20, [date]), run(21, [])]), [], "over")
        XCTAssertEqual(problems([]), [])
    }

    func testSummarySentence() {
        XCTAssertEqual(d.greeting, "Good morning, Jose")
        XCTAssertEqual(
            d.todaySummary.map(\.text).joined(),
            "4 due today, 3 leftovers and 2 to confirm. 2 study items today."
        )
        XCTAssertEqual(at("2026-11-11T19:00:00+01:00").greeting, "Good evening, Jose")
        // The run is mentioned only when it needs a look: two days later no new one has arrived.
        XCTAssertTrue(at("2026-11-13T09:00:00+01:00").todaySummary.map(\.text).joined().hasSuffix("is stale: red."))
    }

    func testRunStatusRule() {
        XCTAssertEqual(d.runStatus.level, .green)
        XCTAssertEqual(d.runStatus.lastRunText, "06:34")
        // Before the grace ends, yesterday's schedule is the one that counts.
        XCTAssertEqual(at("2026-11-12T07:29:00+01:00").runStatus.level, .green)
        // 06:30 plus 60 minutes of grace has passed and no new run arrived.
        XCTAssertEqual(at("2026-11-12T07:31:00+01:00").runStatus.level, .red)
        XCTAssertEqual(at("2026-11-12T07:31:00+01:00").runStatus.lastRunText, "Wed 06:34")

        var manual = data
        manual.rows = manual.rows.map { row in
            var row = row
            if row.section == .run { row.mode = "manual" }
            return row
        }
        XCTAssertEqual(Derived(data: manual, now: demoNow).runStatus.level, .amber)

        var none = data
        none.rows.removeAll { $0.section == .run }
        none.runs = []
        XCTAssertEqual(Derived(data: none, now: demoNow).runStatus.level, .red)
    }

    func testRunStatusFallsBackToRunsFile() {
        var noRow = data
        noRow.rows.removeAll { $0.section == .run }
        XCTAssertEqual(Derived(data: noRow, now: demoNow).runStatus.lastRunText, "06:34")
    }

    func testExamMode() {
        XCTAssertFalse(d.examMode)
        XCTAssertTrue(at("2026-11-16T09:00:00+01:00").examMode)
        XCTAssertTrue(at("2026-11-27T12:59:00+01:00").examMode)
        XCTAssertFalse(at("2026-11-27T13:01:00+01:00").examMode)
    }

    func testCalendarHelpers() {
        XCTAssertEqual(d.events(on: demoNow).map(d.displayTitle),
                       ["Morning run", "Deep work · Grad-CAM figures", "Call · Prof. Hanna Weber", "Tutoring · AB", "Tutoring · CD"])
        XCTAssertEqual(cal.weekNumber(demoNow), 46)
        XCTAssertEqual(cal.isoDay(cal.weekStart(demoNow)), "2026-11-09")
    }

    @MainActor
    func testStoreStartsInDemoWithThePinnedClock() {
        let store = Store()
        XCTAssertEqual(store.mode, .demo)
        XCTAssertEqual(store.cal.isoStamp(store.now), "2026-11-11T08:12:00+01:00")
        XCTAssertEqual(store.tab, .today)
        XCTAssertEqual(store.selection, .row("today-1"))
        XCTAssertEqual(store.vaultName, "demo-vault")
    }

    // MARK: Studying

    func testStudying() {
        XCTAssertEqual(d.examDaysLeft, 16)
        XCTAssertEqual(d.theoryProgress.text, "3/8")
        XCTAssertEqual(d.problemsProgress.text, "2/8")
        XCTAssertEqual(d.papersProgress.text, "3/12")
        XCTAssertEqual(d.studyProgress.percent, "29%")
        // Overall counts his own lists too: 3 + 2 + 3 + 2 done of 8 + 8 + 12 + 7.
        XCTAssertEqual(d.listsProgress.text, "2/7")
        XCTAssertEqual(d.studyProgress.text, "10/35")
        // `## Review` concepts are tracked apart and stay out of the meter.
        XCTAssertEqual(d.reviewProgress.text, "1/3")
        // `counts: Sheets = Sheet, Lectures = Lecture` adds figures over the lists.
        XCTAssertEqual(d.extraCounts.map(\.caption), ["Sheets", "Lectures"])
        XCTAssertEqual(d.extraCounts.map(\.progress.text), ["1/4", "1/3"])
        XCTAssertEqual(Parse.studyCounts("A = x, broken, = y, B=z").map(\.caption), ["A", "B"])
        // The plan: 3 a day from 16 Nov, capped at the 12 papers.
        XCTAssertEqual(d.plannedPapers(by: demoNow), 0)
        XCTAssertEqual(at("2026-11-17T09:00:00+01:00").plannedPapers(by: Parse.day("2026-11-17", cal)!), 6)
        XCTAssertEqual(d.planChart?.plan.last, 12)
        XCTAssertEqual(d.planChart?.done.last, 3)
        // Without a list in play, the target comes from the paper plan.
        var plain = data
        plain.study?.lists = []
        XCTAssertEqual(Derived(data: plain, now: demoNow).studyTarget?.headline, "Plan starts Mon 16 Nov")
        func plainAt(_ iso: String) -> Derived { Derived(data: plain, now: Parse.stamp(iso, cal)!.date) }
        XCTAssertEqual(plainAt("2026-11-16T09:00:00+01:00").studyTarget?.headline, "On plan")
        XCTAssertEqual(plainAt("2026-11-17T09:00:00+01:00").studyTarget?.headline, "3 papers today")
        // Today's papers can be ticked from the card; an empty list never reads as "all done".
        XCTAssertEqual(plainAt("2026-11-17T09:00:00+01:00").studyTarget?.checks.map(\.title), ["January 2024", "June 2023", "January 2023"])
        // A list left unfinished past its due day leads the card, and the day's papers follow it.
        let late = at("2026-11-17T09:00:00+01:00").studyTarget
        XCTAssertEqual(late?.headline, "5 overdue")
        XCTAssertEqual(late?.checks.count, 5)
        // Each paper has a day: 3 a day from Mon 16 in file order. On Wed 18 Tuesday's three are late.
        let wednesday = plainAt("2026-11-18T09:00:00+01:00")
        XCTAssertEqual(wednesday.latePapers.map(\.title), ["January 2024", "June 2023", "January 2023"])
        XCTAssertEqual(wednesday.todaysPapers.count, 3)
        XCTAssertEqual(wednesday.studyTarget?.headline, "3 papers late")
        XCTAssertEqual(wednesday.studyTarget?.detail, "Then today's 3.")
        XCTAssertEqual(wednesday.study?.papers.last.flatMap(wednesday.plannedDay).map { cal.isoDay($0) }, "2026-11-19")
        var noPapers = data
        noPapers.study?.papers = []
        noPapers.study?.lists = []
        XCTAssertEqual(Derived(data: noPapers, now: Parse.stamp("2026-11-17T09:00:00+01:00", cal)!.date).studyTarget?.headline, "No past papers listed")
        XCTAssertNil(d.emptyState(for: .studying))
        var none = data
        none.study = nil
        XCTAssertNil(Derived(data: none, now: demoNow).emptyState(for: .studying), "the quant plan is still there")
        none.quant = nil
        XCTAssertNotNil(Derived(data: none, now: demoNow).emptyState(for: .studying))
    }

    // MARK: Pipeline

    func testProjectsBoard() {
        XCTAssertEqual(ProjectStatus.allCases.map { d.projects($0).count }, [2, 1, 1, 3])
        XCTAssertEqual(d.projects(.active).first?.title, "AF detection from ECG")
    }

    func testInternships() {
        XCTAssertEqual(Derived.targetStatuses.map { d.targets(status: $0).count }, [3, 2, 1, 1])
        XCTAssertEqual(d.applyNow.count, 7)
        XCTAssertEqual(d.allTargets.count, 12)
        XCTAssertEqual(d.applyNow.first?.company, "Meridian Health AI")
        // A status card shows its targets, in the Apply now order.
        XCTAssertEqual(d.filteredTargets(status: .applied).map(\.company), ["Helix Diagnostics", "Pulsewave"])
        XCTAssertEqual(d.filteredTargets(status: .rejected).count, 1)
        // Today's summary carries today's study share.
        XCTAssertTrue(d.todaySummary.map(\.text).joined().contains("2 study items today."))
        XCTAssertEqual(Derived.label("not_contacted"), "Not contacted")
    }

    func testUniCards() {
        let cards = d.uniCards
        XCTAssertEqual(cards.map(\.school).first, "Alpine Institute of Technology")
        XCTAssertEqual(cards.map(\.daysLeft), [19, 34, 56, 65, 81])
        XCTAssertEqual(cards[0].progress.text, "3/8")
        XCTAssertEqual(cards[0].status, "In progress")
        XCTAssertEqual(cards[4].status, "Not started")
        XCTAssertTrue(d.comparison(for: cards[0].programme)?.contains("90 ECTS") == true)
        XCTAssertEqual(PersonStatus.allCases.map { d.people(status: $0).count }.reduce(0, +), d.data.people?.count)
    }

    /// Markdown is parsed in exactly one file, used only for trusted text: his master's and project docs and the notes of the quant plan.
    func testMarkdownIsParsedInOneFileOnly() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/Desk")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        var offenders: [String] = []
        for file in files where file.pathExtension == "swift" && file.lastPathComponent != "MarkdownView.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.contains("AttributedString(markdown") || text.contains("LocalizedStringKey(") || text.contains("Text(.init(") {
                offenders.append(file.lastPathComponent)
            }
            // Interpolated VoiceOver labels and tooltips must be verbatim too, or they parse Markdown.
            for line in text.components(separatedBy: "\n")
            where (line.contains(".accessibilityLabel(\"") || line.contains(".help(\"")) && line.contains("\\(") {
                offenders.append("\(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertEqual(offenders, [])
    }

    func testAListSetsTodaysShareUntilItsDueDay() throws {
        let list = try XCTUnwrap(d.openLists.first)
        XCTAssertEqual(list.title, "This week")
        XCTAssertEqual(d.daysLeft(list), 5)
        XCTAssertEqual(d.listSubtitle(list), "Due Sun 15 Nov, 5 to go")
        // Five days for 2 lectures and 3 sheets: one of each today, so both groups end on Sunday.
        XCTAssertEqual(d.todaysShare(list).map(\.title), ["Lecture 6 · Beam deflection · 110 min", "Sheet 2 · Torsion of shafts"])
        let target = try XCTUnwrap(d.studyTarget)
        XCTAssertEqual(target.headline, "2 items today")
        XCTAssertEqual(target.detail, "5 left, due Sunday. 1 h 50 of video today.")
        XCTAssertEqual(target.checks.count, 2)
        XCTAssertEqual(Derived.minutesLeft(list.groups[0]), 210)
        XCTAssertTrue(d.studyingSummary.map(\.text).joined().contains("This week: 2 of 7 done. "))
        // On the due day everything left is today's.
        let sunday = at("2026-11-15T09:00:00+01:00")
        XCTAssertEqual(sunday.todaysShare(list).count, 5)
        XCTAssertEqual(sunday.listSubtitle(list), "Due Sun 15 Nov, today, 5 to go")
        // After it the list shows as late and leads the target, ahead of the paper plan.
        let monday = at("2026-11-16T09:00:00+01:00")
        XCTAssertEqual(monday.listSubtitle(list), "Due Sun 15 Nov, 1 day late, 5 to go")
        XCTAssertEqual(monday.studyTarget?.headline, "5 overdue")
        XCTAssertEqual(monday.studyTarget?.detail, "Next: Recorded lectures. Then the past papers.")
    }

    // MARK: Tutoring

    func testTutoringMoney() throws {
        XCTAssertEqual(d.thisMonth.map(\.lessons), [3, 1, 3, 1])
        XCTAssertEqual(d.thisMonth.map(\.amount), [75, 22, 135, 22])
        XCTAssertEqual(d.waitingForPayment.map(\.id), ["2026-10-EM"])
        XCTAssertEqual(d.pendingAmount, 405)
        XCTAssertEqual(d.monthEnd.count, 0)
        XCTAssertEqual(d.weekLessons.count, 6)
        XCTAssertEqual(d.money(13.5), "13.5 €")
        // The money cards: this year's paid invoices, what is owed, and this month so far from the note.
        XCTAssertEqual(d.receivedThisYear, 1138)
        XCTAssertEqual(d.owedAmount, 405)
        XCTAssertEqual(d.earnedThisMonth, 254)
        XCTAssertEqual(d.toComeThisYear, 659)
        XCTAssertEqual(d.studentName("EM"), "Emma Martin")
        XCTAssertEqual(d.studentHistory("LR"), "Since Oct 2026, 6 lessons, 132 €")
        // With the archive and the note's lesson dates: every payment in the table, and the week from the note.
        var richer = data
        richer.tutoring.archive = [Payment(month: "2025-06", initials: "AB", lessons: 4, hours: 4, amount: 88, sent: nil, paid: Parse.day("2025-06-30", cal))]
        richer.tutoring.lessonDates = [LessonDate(date: try XCTUnwrap(Parse.day("2026-11-09", cal)), initials: "AB", hours: 1),
                                       LessonDate(date: try XCTUnwrap(Parse.day("2026-11-10", cal)), initials: "EM", hours: 1.5)]
        let unified = Derived(data: richer, now: demoNow)
        XCTAssertEqual(unified.paymentsTable.count, d.paymentsTable.count + 1)
        XCTAssertEqual(unified.weekLessons.prefix(2).map(\.detail), ["1 h", "1.5 h"])
        XCTAssertTrue(unified.weekLessons.dropFirst(2).allSatisfy { !$0.past }, "the calendar adds only lessons still to come")
        // On 1 December, November becomes a finished month that has not been sent.
        let december = at("2026-12-01T09:00:00+01:00")
        XCTAssertEqual(december.monthEnd.count, 4)
        XCTAssertEqual(december.monthEnd.first?.month, "2026-11")
        // Without the Classes note, the calendar is the record.
        var calendarOnly = data
        calendarOnly.tutoring.lessons = []
        let fromCalendar = Derived(data: calendarOnly, now: demoNow)
        XCTAssertFalse(fromCalendar.lessonsFromNote)
        XCTAssertEqual(fromCalendar.thisMonth.map(\.lessons), [3, 1, 3, 1])
        XCTAssertEqual(Derived(data: calendarOnly, now: december.now).monthEnd.count, 4)
    }

    func testHealthHidesWithoutData() {
        XCTAssertTrue(d.hasHealthData)
        var empty = data
        empty.activities = []
        XCTAssertTrue(Derived(data: empty, now: demoNow).hasHealthData, "nights alone are something to show")
        empty.body = []
        let none = Derived(data: empty, now: demoNow)
        XCTAssertFalse(none.hasHealthData)
        XCTAssertFalse(none.shows(SectionID.todayHealth))
        XCTAssertTrue(none.shows(SectionID.todayList))
        XCTAssertTrue(d.shows(SectionID.todayHealth))
    }

    func testHistoryFromTheClassesNote() {
        XCTAssertTrue(d.lessonsFromNote)
        XCTAssertEqual(d.allTime.amount, 15903)
        XCTAssertEqual(d.earningsByYear.map(\.key), ["2026", "2025", "2024"])
        XCTAssertEqual(d.earningsByYear.map(\.amount), [6569, 7529.5, 1804.5])
        XCTAssertEqual(d.earnings(inYear: "2026").lessons, 224)
        XCTAssertEqual(d.bestMonth?.key, "2025-02")
        XCTAssertEqual(d.historyBars.count, Derived.historyMonths)
        XCTAssertEqual(d.historyBars.first?.key, "2024-12")
        XCTAssertEqual(d.historyBars.last?.key, "2026-11")
        XCTAssertEqual(d.historyBars.last?.amount, 254)
        // August has no lessons: an empty bar, not a gap.
        XCTAssertEqual(d.historyBars.first { $0.key == "2025-08" }?.amount, 0)
        XCTAssertEqual(d.earningsByStudent.map(\.initials), ["EM", "AB", "CD", "NF", "PV", "IS", "LR"])
        XCTAssertEqual(d.earningsByStudent.filter(\.current).map(\.initials), ["EM", "AB", "CD", "LR"])
        XCTAssertEqual(d.earningsByStudent.first?.name, "Emma Martin")
        XCTAssertEqual(Derived.change(110, from: 100), "+10%")
        XCTAssertEqual(Derived.change(90, from: 100), "−10%")
        XCTAssertNil(Derived.change(90, from: 0))
    }

    func testFinanceAddsUpOnlyItsOwnCurrency() {
        XCTAssertTrue(d.hasFinanceData)
        var data = VaultData()
        data.cal = d.cal
        func pay(_ id: String, _ date: String, _ amount: Double, _ name: String = "Cafe", _ currency: String = "EUR", own: Bool? = nil) -> Transaction {
            Transaction(id: id, date: date, amount: amount, currency: currency, name: name, own: own)
        }
        XCTAssertFalse(Derived(data: data, now: demoNow).hasFinanceData)
        data.finance.transactions = [
            pay("1", "2026-08-20", -999), pay("2", "2026-09-02", -100), pay("3", "2026-10-02", -200, "Shop"),
            pay("4", "2026-11-01", -30), pay("5", "2026-11-02", 50), pay("6", "2026-11-02", -70, "Diner", "USD"),
            pay("7", "2026-11-03", -500, own: true),
        ]
        let money = Derived(data: data, now: demoNow)
        XCTAssertEqual(money.moneyThisMonth.spent, 30)
        XCTAssertEqual(money.moneyThisMonth.received, 50)
        // August is where the history starts, so it may be partial; November is not over.
        XCTAssertEqual(money.usualSpending, 150)
        XCTAssertEqual(money.topPlaces.map(\.key), ["Cafe", "Shop"])
        XCTAssertEqual(money.recentPayments.first?.id, "7")
        XCTAssertEqual(money.money(5, in: "USD"), "5 USD")
    }

    func testCategoriesGuessFromTheNameAndKind() {
        XCTAssertEqual(SpendCategory.guess(name: "Netflix", kind: "CARD_PAYMENT"), .subscriptions)
        XCTAssertEqual(SpendCategory.guess(name: "Mercadona", kind: "CARD_PAYMENT"), .groceries)
        XCTAssertEqual(SpendCategory.guess(name: "Cash at Sol", kind: "ATM"), .cash)
        XCTAssertEqual(SpendCategory.guess(name: "Ana Pérez", kind: "TRANSFER"), .people)
        XCTAssertEqual(SpendCategory.guess(name: "Zzyzx Ltd", kind: "CARD_PAYMENT"), .other)
        // His choice for a name beats the guess.
        var finance = Finance()
        finance.transactions = [Transaction(id: "1", date: "2026-11-01", amount: -9, currency: "EUR", name: "Zzyzx Ltd", kind: "CARD_PAYMENT")]
        finance.categories = ["Zzyzx Ltd": .fun]
        finance.categorise()
        XCTAssertEqual(finance.transactions[0].category, .fun)
    }

    func testTripsAreEventsNamingAPlace() {
        func event(_ title: String) -> CalEvent {
            CalEvent(id: title, calendar: "Trips", title: title, start: demoNow, end: demoNow, allDay: true)
        }
        // From the real list in data/places.txt.
        for title in ["LISBON", "MEGEVE", "Megève", "Ski Val Thorens", "Basel", "GINEBRA", "Trip to Chamonix"] {
            XCTAssertTrue(Derived.isTrip(event(title), words: []), title)
        }
        for title in ["RESIS", "LIDERAZGO", "Exams", "TFG"] {
            XCTAssertFalse(Derived.isTrip(event(title), words: []), title)
        }
        XCTAssertTrue(Derived.isTrip(event("Weekend with Alex"), words: ["alex"]))
    }

    func testFixedCostsTripsAndBudgets() {
        var data = VaultData()
        data.cal = d.cal
        func pay(_ date: String, _ amount: Double, _ name: String, orig: String? = nil) -> Transaction {
            Transaction(id: date + name, date: date, amount: amount, currency: "EUR", name: name, kind: "CARD_PAYMENT", orig: orig)
        }
        data.finance.transactions = [
            // Rent every month; a gym that changed price too much to count as fixed.
            pay("2026-07-01", -400, "Flat Rent"), pay("2026-08-01", -400, "Flat Rent"), pay("2026-09-01", -410, "Flat Rent"),
            pay("2026-10-01", -400, "Flat Rent"), pay("2026-11-01", -400, "Flat Rent"),
            pay("2026-08-05", -20, "Gym"), pay("2026-09-05", -40, "Gym"), pay("2026-10-05", -20, "Gym"),
            // Spent during a London trip, and after it.
            pay("2026-09-10", -30, "Pret"), pay("2026-09-12", -50, "Tube ride"), pay("2026-09-20", -15, "Pret"),
            pay("2026-11-09", -25, "Coop"),
            // The London flight, booked three weeks ahead.
            pay("2026-08-20", -120, "Ryanair"),
        ]
        func trip(_ title: String, _ start: String, _ end: String, at place: String? = nil) -> CalEvent {
            CalEvent(id: title, calendar: "Trips", title: title, start: Parse.day(start, d.cal)!, end: Parse.day(end, d.cal)!,
                     allDay: true, location: place)
        }
        // London and back; Zurich now; Lisbon next month. All-day events end the midnight after the last day.
        // Exam week names no place and no Alex, so it is not a trip; Alex's visit names no place but counts.
        data.trips = [trip("LONDON", "2026-09-09", "2026-09-13"), trip("Lisbon", "2026-12-19", "2026-12-24"),
                      trip("Zurich", "2026-11-08", "2026-11-15", at: "Somewhere"), trip("Exam week", "2026-06-01", "2026-06-06"),
                      trip("Weekend with Alex", "2026-05-08", "2026-05-11")]
        data.settings.tripWords = ["alex"]
        data.finance.categories = ["Flat Rent": .home]
        data.finance.budgets = ["health": 100]
        data.finance.categorise()
        let money = Derived(data: data, now: demoNow)
        XCTAssertEqual(money.fixedCosts.map(\.name), ["Flat Rent"])
        XCTAssertEqual(money.fixedCosts.first?.amount, 400)
        XCTAssertEqual(money.trips.map(\.title), ["Lisbon", "Zurich", "LONDON", "Weekend with Alex"])
        XCTAssertEqual(money.trips.map(\.upcoming), [true, false, false, false])
        XCTAssertEqual(money.trips[1].ongoing, true)
        XCTAssertEqual(money.trips[1].total, 25)  // rent on the 1st is a fixed cost, and before the trip
        XCTAssertEqual(money.trips[2].total, 200)  // the flight booked before, then 80 away
        XCTAssertEqual(money.trips[2].booked.map(\.name), ["Ryanair"])
        XCTAssertEqual(money.trips[2].during.map(\.name), ["Pret", "Tube ride"])
        XCTAssertEqual(money.trips[2].days, 4)
        XCTAssertEqual(money.tripsThisYear.count, 3)
        XCTAssertEqual(money.tripsThisYear.days, 3 + 4 + 4)  // Alex's weekend, London, and Zurich up to today
        // Rent is due in full on the 1st: home is on track, not far ahead.
        let home = money.categorySpend(.thisMonth).first { $0.category == .home }
        XCTAssertEqual(home?.spent, 400)
        XCTAssertEqual(home?.change(pace: money.monthPace) ?? 1, 0, accuracy: 0.01)
        // A set limit shows even with nothing spent.
        XCTAssertTrue(money.budgets.contains { $0.category == .health && $0.isSet && $0.spent == 0 })
    }

    @MainActor
    func testChoosingACategoryInDemoStaysInMemory() throws {
        let store = Store(isSnapshot: true)
        let file = DemoVault.url.appendingPathComponent(VaultData.categoriesFile)
        let before = try String(contentsOf: file, encoding: .utf8)
        let name = try XCTUnwrap(store.d.spending.first { $0.category != .fun }?.name)
        store.setCategory(name, .fun)
        XCTAssertEqual(store.d.category(of: name), .fun)
        store.setBudget(.fun, 50)
        XCTAssertTrue(store.d.budgets.contains { $0.category == .fun && $0.limit == 50 })
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), before)
    }

    func testWhatsAppMessageUsesTheTutoringLocale() throws {
        let payment = try XCTUnwrap(d.waitingForPayment.first)
        let reminder = try XCTUnwrap(d.tutoringMessage(for: payment, reminder: true))
        XCTAssertTrue(reminder.contains("octubre"))
        XCTAssertTrue(reminder.contains("405 €"))
        XCTAssertFalse(reminder.contains("{"))
        // Nobody on file: still a message, with no hole where the name was.
        let stranger = Payment(month: "2026-10", initials: "ZZ", lessons: 1, hours: 1, amount: 1)
        for reminder in [true, false] {
            let text = try XCTUnwrap(d.tutoringMessage(for: stranger, reminder: reminder))
            XCTAssertFalse(text.contains("{") || text.contains(" !") || text.contains(" ,"), text)
            XCTAssertTrue(text.contains("1 clase"), text)
            XCTAssertFalse(text.contains("1 clases"), text)
        }
    }

    @MainActor
    func testMarkPaidInDemoNeverTouchesTheDisk() throws {
        let store = Store(isSnapshot: true)
        let file = DemoVault.url.appendingPathComponent(VaultData.paymentsFile)
        let before = try String(contentsOf: file, encoding: .utf8)
        store.markPaid(try XCTUnwrap(store.d.waitingForPayment.first))
        XCTAssertTrue(store.d.waitingForPayment.isEmpty)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), before)
    }

    // MARK: Health and System

    func testHealth() {
        XCTAssertEqual(d.weekActivities.count, 3)
        XCTAssertEqual(Derived.durationText(d.weekSeconds), "2 h 37")
        XCTAssertEqual(Derived.kilometres(d.weekMetres), "32.2")
        XCTAssertEqual(d.streak.map(\.trained), [true, true, true, false, false, false, false])
        XCTAssertEqual(d.weekBars.count, 12)
        XCTAssertEqual(d.weekBars.last?.sessions, 3)
        XCTAssertEqual(d.activityList.first?.name, "Morning run")
    }

    func testSystem() {
        XCTAssertEqual(d.runHistory.count, 15)
        XCTAssertEqual(d.runStrip.map(\.state).filter { $0 == .failed }.count, 1)
        XCTAssertEqual(d.runStrip.filter { $0.state == .none }.count, 0)
        XCTAssertEqual(d.runStrip.last?.state, .ok)
        XCTAssertEqual(d.modelsUsed.map(\.model), ["sonnet", "haiku"])
        XCTAssertEqual(d.lastRun.map(Derived.runDuration), "4 min 07 s")
        XCTAssertEqual(d.failureLog.count, 2)
    }

    // MARK: Days that are not one simple block

    private func event(_ id: String, _ start: String, _ end: String, allDay: Bool = false, calendar: String = "Personal") throws -> CalEvent {
        CalEvent(id: id, calendar: calendar, title: id, start: try XCTUnwrap(Parse.stamp(start, cal)).date,
                 end: try XCTUnwrap(Parse.stamp(end, cal)).date, allDay: allDay)
    }

    func testAnEventIsOnEveryDayItTouches() throws {
        var data = data
        data.events = []
        let empty = Derived(data: data, now: demoNow)
        data.events = [try event("Night train", "2026-11-10T22:00:00+01:00", "2026-11-11T07:30:00+01:00"),
                       try event("Call", "2026-11-11T09:00:00+01:00", "2026-11-11T09:30:00+01:00"),
                       try event("Fair", "2026-11-10T00:00:00+01:00", "2026-11-13T00:00:00+01:00", allDay: true),
                       try event("Hike", "2026-11-19T00:00:00+01:00", "2026-11-22T00:00:00+01:00", allDay: true)]
        let d = Derived(data: data, now: demoNow)
        let events = d.events(on: d.today)
        XCTAssertEqual(events.map(\.id), ["Fair", "Night train", "Call"], "all-day events lead")
        XCTAssertEqual(events.map { d.startText($0, on: d.today) }, ["All day", "00:00", "09:00"])
        XCTAssertEqual(d.events(on: cal.add(days: 1, to: d.today)).map(\.id), ["Fair"])
        XCTAssertEqual(d.events(on: cal.add(days: 2, to: d.today)).map(\.id), [], "it ends at the midnight after its last day")
        // At 08:12 the now line stands before the call: the train has arrived, and an all-day event is not a time.
        XCTAssertEqual(d.nowIndex(in: events), 2)
        XCTAssertEqual(d.stripBlocks(on: d.today).first { $0.id == "Night train" }?.start, 0, "today's part of the train starts at the left edge")
        func dots(_ d: Derived) -> [Int] { d.monthGrid(for: d.today).flatMap(\.days).filter { $0.inMonth && $0.dot != nil }.map(\.day) }
        XCTAssertEqual(Set(dots(d)).subtracting(dots(empty)).intersection([18, 19, 20, 21, 22]), [19, 20, 21])
    }

    func testTheClockReadsRightWhenItChanges() throws {
        // The clocks went forward at 02:00 on 29 March 2026 and back at 03:00 on 25 October.
        XCTAssertEqual(cal.hours(try XCTUnwrap(Parse.stamp("2026-03-29T08:30:00+02:00", cal)).date), 8.5)
        XCTAssertEqual(cal.hours(try XCTUnwrap(Parse.stamp("2026-10-25T08:30:00+01:00", cal)).date), 8.5)
    }

    func testADeadlineIsNamedByAWholeWord() throws {
        var data = data
        let deadline = SnapshotRow(id: "deadline-eth", section: .deadline, title: "ETH Biomedical Engineering", when: Stamp(date: cal.add(days: 20, to: demoNow), hasTime: false))
        func focus(_ title: String) -> SnapshotRow { SnapshotRow(id: "f", section: .today, title: title) }
        data.rows = [deadline]
        let d = Derived(data: data, now: demoNow)
        XCTAssertEqual(d.deadline(for: focus("Ask for the ETH reference letters"))?.id, "deadline-eth")
        XCTAssertNil(d.deadline(for: focus("Send something to Marta")), "\"something\" holds the letters e, t, h")
    }

    func testSearchFindsEveryKindWithoutItsAccents() {
        func hits(_ query: String) -> [String] { d.search(query, scope: .all).map { "\($0.kind) \($0.title)" } }
        XCTAssertTrue(hits("alpine").contains { $0.hasPrefix("Programme ") })
        XCTAssertTrue(hits("CORVID").contains("Internship Corvid MedTech"))
        // Álex is found by name and listed by initials, like everywhere in Tutoring.
        XCTAssertTrue(hits("alex").contains("Student AB"))
        XCTAssertFalse(hits("alex").contains { $0.contains("Álex") })
        XCTAssertEqual(d.search("alex", scope: .tasks).filter { $0.kind == "Student" }.count, 0)
    }

    @MainActor
    func testSearchKeepsToTheTabsThatAreShown() {
        let store = Store()
        store.query = "corvid"
        XCTAssertTrue(store.hits.contains { $0.tab == .internships })
        store.setTab(.internships, shown: false)
        XCTAssertFalse(store.hits.contains { $0.tab == .internships })
        XCTAssertFalse(store.hits.isEmpty, "its email is still there")
        let first = store.hits[0]
        store.go(to: first)
        XCTAssertEqual(store.tab, first.tab)
        XCTAssertEqual(store.selection, first.item)
        XCTAssertEqual(store.query, "")
    }

    func testSummariesCountWhatTheySay() throws {
        // Applied and interviewing openings are not "to apply to".
        let open = d.applyNow.filter { $0.status == .open && !d.lapsed($0) }.count
        XCTAssertLessThan(open, d.applyNow.count)
        XCTAssertEqual(d.internshipsSummary.first?.text, "\(open) openings to apply to")
        var one = data
        let ideas = one.projects.filter { $0.status == .idea }
        one.projects.removeAll { project in ideas.dropFirst().contains { $0.path == project.path } }
        XCTAssertTrue(Derived(data: one, now: demoNow).projectsSummary.map(\.text).joined().contains("1 idea"))
        XCTAssertFalse(Derived(data: one, now: demoNow).projectsSummary.map(\.text).joined().contains("1 ideas"))
    }

    // MARK: Studying, the days that went wrong

    func testAnExamWithNoHourLastsAllDay() throws {
        var data = data
        data.study?.date = Parse.day("2027-01-15", cal)
        func day(_ iso: String) throws -> Derived { Derived(data: data, now: try XCTUnwrap(Parse.stamp(iso, cal)).date) }
        XCTAssertFalse(try day("2027-01-15T09:00:00+01:00").examDone)
        XCTAssertTrue(try day("2027-01-16T00:00:00+01:00").examDone)
        let date = try XCTUnwrap(data.study?.date)
        XCTAssertEqual(d.examText(date), "Friday 15 January", "no 00:00")
        XCTAssertEqual(d.examText(try XCTUnwrap(d.examDate)), "Friday 27 November, 10:30")
    }

    func testEveryGroupKeepsItsShareAsTheDayGoesOn() throws {
        // 2 lectures and 3 sheets in 5 days: one of each today, from the first minute.
        let start = d.paceNow
        XCTAssertEqual(start.groups, [2, 3])
        func after(_ ticks: [(group: Int, item: Int)]) throws -> (Derived, StudyList) {
            var data = data
            for tick in ticks { data.study?.lists[0].groups[tick.group].items[tick.item].done = true }
            return (Derived(data: data, now: demoNow, dayStart: start), try XCTUnwrap(data.study?.lists.first))
        }
        var (now, list) = try after([])
        XCTAssertEqual(now.todaysShare(list).map(\.title), ["Lecture 6 · Beam deflection · 110 min", "Sheet 2 · Torsion of shafts"])
        XCTAssertEqual([now.studyQuota, now.studyDoneToday], [2, 0])
        (now, list) = try after([(1, 1)])
        XCTAssertEqual(now.todaysShare(list).map(\.title), ["Lecture 6 · Beam deflection · 110 min"])
        XCTAssertEqual([now.studyQuota, now.studyDoneToday], [2, 1])
        // A second sheet is a bonus; the lecture is still to do.
        (now, list) = try after([(1, 1), (1, 2)])
        XCTAssertEqual(now.todaysShare(list).map(\.title), ["Lecture 6 · Beam deflection · 110 min"])
        XCTAssertEqual([now.studyQuota, now.studyDoneToday], [2, 1])
    }

    private func study(_ front: String, _ body: String, at iso: String) throws -> Derived {
        var data = data
        data.study = try XCTUnwrap(Parse.study("---\nexam: Test\ndate: 2026-11-27T10:30:00+01:00\n\(front)---\n\(body)", cal))
        return Derived(data: data, now: try XCTUnwrap(Parse.stamp(iso, cal)).date)
    }

    func testTheTargetIsNeverBlank() throws {
        // The papers sit in a list that has no due day.
        let body = "## To do\n### Sheets\n- [ ] Sheet 1\n### Past papers\n- [ ] Paper A\n"
        let open = try XCTUnwrap(study("", body, at: "2026-11-11T09:00:00+01:00").studyTarget)
        XCTAssertEqual(open.headline, "2 to go")
        XCTAssertEqual(open.checks.map(\.title), ["Sheet 1", "Paper A"])
        let done = try XCTUnwrap(study("", body.replacingOccurrences(of: "[ ]", with: "[x]"), at: "2026-11-11T09:00:00+01:00").studyTarget)
        XCTAssertEqual(done.headline, "All done")
        // Papers with no plan: nothing is "on plan".
        let papers = "## Past papers\n- [ ] Paper A\n- [ ] Paper B\n"
        let unplanned = try XCTUnwrap(study("", papers, at: "2026-11-11T09:00:00+01:00").studyTarget)
        XCTAssertEqual(unplanned.headline, "2 papers to go")
        XCTAssertFalse(unplanned.detail.contains("0 a day"))
        // Past the plan's last day, with papers still open: no "today's 0".
        let late = try XCTUnwrap(study("plan_per_day: 2\nplan_start: 2026-11-09\n", papers, at: "2026-11-13T09:00:00+01:00").studyTarget)
        XCTAssertEqual(late.headline, "2 papers late")
        XCTAssertFalse(late.detail.contains("today's 0"))
    }

    func testOverdueCountsEveryLateList() throws {
        let body = "## First — due 2026-11-08\n- [ ] a\n- [ ] b\n- [ ] c\n## Second — due 2026-11-09\n- [ ] d\n- [ ] e\n- [ ] f\n- [ ] g\n"
        XCTAssertEqual(try study("", body, at: "2026-11-11T09:00:00+01:00").studyTarget?.headline, "7 overdue")
    }

    // MARK: Money, compared fairly

    private func spent(_ rows: [(String, Double, String)]) -> Derived {
        var data = VaultData()
        data.cal = cal
        data.finance.transactions = rows.map { Transaction(id: $0.0 + $0.2, date: $0.0, amount: -$0.1, currency: "EUR", name: $0.2, kind: "CARD_PAYMENT", orig: nil) }
        data.finance.categories = ["Shop": .groceries, "Airline": .travel]
        data.finance.categorise()
        return Derived(data: data, now: demoNow)
    }

    func testTwelveMonthsAreComparedWithTheMonthsTheBankKnows() throws {
        // A steady 100 € a month since July, and this month on pace: nothing has changed, whatever the period.
        let steady = ["2026-07", "2026-08", "2026-09", "2026-10"].flatMap { [("\($0)-04", 45.0, "Shop"), ("\($0)-19", 55.0, "Shop")] }
        let d = spent(steady + [("2026-11-03", 37, "Shop"), ("2026-11-04", 300, "Airline")])
        for period in Derived.SpendPeriod.allCases {
            let shop = try XCTUnwrap(d.categorySpend(period).first { $0.category == .groceries })
            XCTAssertEqual(try XCTUnwrap(d.change(shop, period)), 0, accuracy: 0.05, period.rawValue)
        }
        // A first flight has no usual to be compared with.
        let flight = try XCTUnwrap(d.categorySpend(.thisMonth).first { $0.category == .travel })
        XCTAssertNil(d.change(flight, .thisMonth))
    }

    func testACancelledChargeIsNotAFixedCost() throws {
        let months = ["2026-06", "2026-07", "2026-08", "2026-09"]
        let d = spent(months.map { ("\($0)-05", 12, "Old Stream") } + (months + ["2026-10", "2026-11"]).map { ("\($0)-02", 30, "Phone") })
        XCTAssertEqual(d.fixedCosts.map(\.name), ["Phone"])
        // Old bank data: still a fixed cost, and its next day is not in the past.
        let stale = spent((months.map { ("\($0)-02", 30, "Phone") }))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(stale.fixedCosts.first?.next), stale.today)
    }

    func testDaysAgoInWords() {
        XCTAssertEqual([0, 1, 9].map { d.ago(cal.add(days: -$0, to: d.today)) }, ["today", "yesterday", "9 days ago"])
    }

    func testLessonsFromTheCalendarAreRounded() throws {
        var data = data
        data.tutoring.lessons = []
        data.tutoring.students = [Student(initials: "AB", level: "", subject: "", rate: 35, paysBy: "Bizum")]
        data.events = [try event("AB", "2026-11-10T16:00:00+01:00", "2026-11-10T17:40:00+01:00", calendar: data.settings.tutoringCalendar)]
        let month = try XCTUnwrap(Derived(data: data, now: demoNow).thisMonth.first)
        XCTAssertEqual(month.hours, 1.67)
        XCTAssertEqual(month.amount, 58.33)
    }

    func testAMessageInAnotherLanguageStillLearnsTheMonth() {
        let payment = Payment(month: "2026-10", initials: "AB", lessons: 4, hours: 4, amount: 100, sent: nil, paid: nil)
        let learned = d.learned(from: "Hallo! Hier die Zusammenfassung für Oktober.", payment: payment, reminder: false).learned
        XCTAssertFalse(learned.template.contains("Oktober"))
    }
}
