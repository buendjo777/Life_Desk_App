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
        XCTAssertEqual(after.studyingSummary.first?.text, "Exam done")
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
        // Two uni files can share one window (ETH BME and ITET): the agent writes a row for each.
        var shared = data
        let alpine = try XCTUnwrap(shared.rows.first { $0.id == "deadline-alpine-bme" })
        shared.rows.append(SnapshotRow(id: "deadline-alpine-twin", section: .deadline, rank: 9, title: alpine.title,
                                       when: alpine.when, source: alpine.source))
        let derived = Derived(data: shared, now: demoNow)
        XCTAssertEqual(derived.deadlines.count, 7)
        XCTAssertEqual(derived.distinctDeadlines.prefix(3).map(\.short), ["Exam", "Alpine", "Lakeside"])
    }

    func testSummarySentence() {
        XCTAssertEqual(d.greeting, "Good morning, Jose")
        XCTAssertEqual(
            d.todaySummary.map(\.text).joined(),
            "Wednesday 11 November. 4 due today, 3 leftovers and 2 to confirm. 2 study items today. 16 days to the exam, 19 to Alpine. Last run 06:34, all green."
        )
        XCTAssertEqual(at("2026-11-11T19:00:00+01:00").greeting, "Good evening, Jose")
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

    func testRunwayLabelsTakeTurnsAboveAndBelow() {
        // Three labels 60 pt wide, close together: below, above, then a second row below.
        XCTAssertEqual(Derived.runwayLanes([100, 120, 140], labelWidth: 60, gap: 4, occupied: 0), [0, 1, 2])
        // Far apart: all on the first lane. The "Today" label reserves its start.
        XCTAssertEqual(Derived.runwayLanes([100, 300, 500], labelWidth: 60, gap: 4, occupied: 0), [0, 0, 0])
        XCTAssertEqual(Derived.runwayLanes([30], labelWidth: 60, gap: 4, occupied: 40), [1])
        // Programmes of one school closing the same day share one mark.
        XCTAssertEqual(Set(d.uniRunwayMarks.map(\.id)).count, d.uniRunwayMarks.count)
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

    /// Markdown is parsed in exactly one file, used only for trusted `nini/` docs.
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
        XCTAssertEqual(d.listSubtitle(list), "Due Sun 15 Nov · 5 days left · 5 to go")
        // Five days for 2 lectures and 3 sheets: one of each today, so both groups end on Sunday.
        XCTAssertEqual(d.todaysShare(list).map(\.title), ["Lecture 6 · Beam deflection · 110 min", "Sheet 2 · Torsion of shafts"])
        let target = try XCTUnwrap(d.studyTarget)
        XCTAssertEqual(target.headline, "2 items today")
        XCTAssertEqual(target.detail, "5 left, due Sunday · 1 h 50 of video today.")
        XCTAssertEqual(target.checks.count, 2)
        XCTAssertEqual(Derived.minutesLeft(list.groups[0]), 210)
        XCTAssertTrue(d.studyingSummary.map(\.text).joined().contains("This week: 2 of 7 done (due Sunday 15 Nov)."))
        // On the due day everything left is today's.
        let sunday = at("2026-11-15T09:00:00+01:00")
        XCTAssertEqual(sunday.todaysShare(list).count, 5)
        XCTAssertEqual(sunday.listSubtitle(list), "Due Sun 15 Nov · due today · 5 to go")
        // After it the list shows as late and leads the target, ahead of the paper plan.
        let monday = at("2026-11-16T09:00:00+01:00")
        XCTAssertEqual(monday.listSubtitle(list), "Due Sun 15 Nov · 1 day late · 5 to go")
        XCTAssertEqual(monday.studyTarget?.headline, "5 overdue")
        XCTAssertEqual(monday.studyTarget?.detail, "Next: Recorded lectures. Then the past papers.")
    }

    // MARK: Tutoring

    func testTutoringMoney() throws {
        XCTAssertEqual(d.thisMonth.map(\.lessons), [3, 1, 3, 1])
        XCTAssertEqual(d.thisMonth.map(\.amount), [75, 22, 135, 22])
        XCTAssertEqual(d.receivedThisMonth, 398)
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
        XCTAssertEqual(d.studentHistory("LR"), "Since Oct 2026 · 6 lessons · 132 €")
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
        let link = try XCTUnwrap(d.whatsAppLink(for: payment, reminder: true))
        XCTAssertEqual(link.host, "wa.me")
        XCTAssertTrue(link.path.dropFirst().allSatisfy(\.isNumber))
        // Nobody on file: WhatsApp still opens with the message, and asks for the chat.
        let stranger = Payment(month: "2026-10", initials: "ZZ", lessons: 1, hours: 1, amount: 1)
        for reminder in [true, false] {
            let open = try XCTUnwrap(d.whatsAppLink(for: stranger, reminder: reminder))
            XCTAssertTrue(open.absoluteString.hasPrefix("https://wa.me/?text="), open.absoluteString)
            let text = try XCTUnwrap(d.tutoringMessage(for: stranger, reminder: reminder))
            XCTAssertFalse(text.contains("{") || text.contains(" !") || text.contains(" ,"), text)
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
}
