import XCTest
@testable import Desk

/// The blocks that look across Desk's areas, at the demo clock (Wed 11 Nov 2026, 08:12). Every name and number here is invented.
final class BlocksTests: XCTestCase {
    private let cal = DeskCalendar(timeZone: "Europe/Madrid")
    private lazy var data = VaultData.load(VaultReader(root: DemoVault.url))
    private lazy var now = Parse.day(data.settings.demoToday, cal)!
    private lazy var d = Derived(data: data, now: now)

    private func day(_ iso: String) -> Date { Parse.day(iso, cal)! }

    /// The same "random" numbers in every run.
    private struct Dice {
        var state: UInt64
        mutating func roll() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / 9_007_199_254_740_992
        }
    }

    // MARK: Today's three

    func testOneOfEachPile() throws {
        let moves = d.moves()
        XCTAssertEqual(moves.map(\.kind), [.target, .person, .step])
        XCTAssertEqual(moves.map(\.title), ["Meridian Health AI", "Prof. Amara Okafor", "Statement"])
        XCTAssertEqual(moves.last?.why, "3 programmes still need it")
        XCTAssertEqual(d.pile?.count, 28)
        XCTAssertEqual(d.pile?.done, cal.add(days: 9, to: d.today), "28 at three a day: today and nine days more")
        // What was put off does not come back, until a pile is through.
        var skipped: Set<String> = []
        for _ in 0..<200 {
            let next = d.moves(skipping: skipped)
            XCTAssertTrue(skipped.isDisjoint(with: next.map(\.id)))
            XCTAssertEqual(Set(next.map(\.kind)).count, next.count, "one of each kind at most")
            if next.isEmpty { break }
            skipped.formUnion(next.map(\.id))
        }
        XCTAssertTrue(d.moves(skipping: skipped).isEmpty)
        XCTAssertTrue(Derived(data: VaultData(), now: now).moves().isEmpty)
        XCTAssertNil(Derived(data: VaultData(), now: now).pile)
    }

    // MARK: Step grid

    func testTheScansLogIsNoNextStep() throws {
        var target = try XCTUnwrap(data.targets?.first { $0.next != nil })
        XCTAssertEqual(target.nextStep, target.next)
        target.next = "[scan 2026-11-05] Added. Closes soon."
        XCTAssertNil(target.nextStep)
        target.next = nil
        XCTAssertNil(target.nextStep)
    }

    func testLongStepNamesBreakInTheMiddle() {
        XCTAssertEqual(StepGridBlock.twoLines("Statement / motivation letter"), "Statement /\nmotivation letter")
        XCTAssertEqual(StepGridBlock.twoLines("Referees confirmed (0/3)"), "Referees\nconfirmed (0/3)")
        XCTAssertEqual(["Transcript", ""].map(StepGridBlock.twoLines), ["Transcript", ""])
    }

    func testTheGridHoldsWhatTheChecklistsSay() {
        let grid = d.stepGrid
        XCTAssertEqual(grid.rows.map(\.id), d.uniCards.map(\.id))
        XCTAssertLessThanOrEqual(grid.steps.count, Derived.gridSteps)
        for (index, step) in grid.steps.enumerated() {
            let cells = grid.rows.compactMap { $0.cells[index] }
            XCTAssertEqual(step.of, cells.count)
            XCTAssertEqual(step.done, cells.filter(\.done).count)
            XCTAssertGreaterThan(step.of, 0, step.title)
        }
        for row in grid.rows {
            XCTAssertEqual(row.cells.count, grid.steps.count)
            for cell in row.cells.compactMap({ $0 }) { XCTAssertTrue(row.card.programme.items.contains(cell), "a tick lands on the right line") }
        }
        let steps = Set(d.uniCards.flatMap { card in card.programme.items.map { Derived.key(card.stepName($0)) } })
        XCTAssertEqual(grid.steps.count + grid.more, steps.count, "what is left out is counted")
        XCTAssertEqual(grid.steps.filter { $0.title.hasPrefix("Letters") }.map(\.title), ["Letters"], "(0/3) and (0/2) are notes, not other steps")
    }

    func testANoteBehindAStepIsNotPartOfItsName() throws {
        func names(_ steps: [String]) throws -> [String] {
            let path = try XCTUnwrap(d.uniCards.first).programme.path, note = try XCTUnwrap(VaultReader(root: DemoVault.url, overlay: [:]).text(path))
            let lines = note.components(separatedBy: "\n"), first = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("- [") })
            let text = (lines[..<first] + steps.map { "- [ ] \($0)" } + lines[first...].filter { !$0.hasPrefix("- [") }).joined(separator: "\n")
            let card = try XCTUnwrap(Derived(data: VaultData.load(VaultReader(root: DemoVault.url, overlay: [path: text])), now: now).uniCards.first { $0.programme.path == path })
            return card.programme.items.map(card.stepName)
        }
        XCTAssertEqual(try names(["Letters (0/3)", "Fee paid — waived", "Pre-check", "(optional) Essay"]), ["Letters", "Fee paid", "Pre-check", "(optional) Essay"])
        XCTAssertEqual(try names(["Letter (thesis)", "Letter (work)", "CV - one page"]), ["Letter (thesis)", "Letter (work)", "CV"])
    }

    // MARK: The year

    func testTheRingsAddUp() {
        let year = d.year(2026)
        XCTAssertEqual(year.count, 365)
        XCTAssertEqual(d.year(2028).count, 366)
        XCTAssertEqual(Set(year.map { cal.isoDay($0.date) }).count, 365, "the clock change makes no day twice")
        // The demo has one payment dated tomorrow; it waits for tomorrow.
        let spent = -d.spending.filter { $0.date.hasPrefix("2026") && $0.date <= "2026-11-11" }.map(\.amount).reduce(0, +)
        XCTAssertEqual(year.map(\.spent).reduce(0, +), spent, accuracy: 0.01)
        XCTAssertEqual(year.map(\.trained).reduce(0, +), Double(data.activities.map(\.durationS).reduce(0, +)) / 3600, accuracy: 0.001)
        let taught = data.tutoring.lessons.filter { $0.month >= "2026-01" && $0.month < "2026-11" }.map(\.hours).reduce(0, +)
        XCTAssertEqual(year.filter { $0.date < day("2026-11-01") }.map(\.taught).reduce(0, +), taught, accuracy: 0.001)
        XCTAssertTrue(year.filter { $0.date > d.today }.allSatisfy { $0.spent == 0 && $0.taught == 0 && $0.trained == 0 })
        XCTAssertLessThanOrEqual(d.firstYear, 2026)
        XCTAssertEqual(Derived(data: VaultData(), now: now).firstYear, 2026)
        // Without a watch there is no training to show, which is not the same as none.
        XCTAssertEqual(d.yearRings, [.spent, .taught, .trained])
        var without = data
        without.activities = []
        XCTAssertEqual(Derived(data: without, now: now).yearRings, [.spent, .taught])
        XCTAssertTrue(d.dayLines(d.today).contains { $0.title == "Morning run" })
    }

    // MARK: What goes with what

    func testTheRankTest() {
        XCTAssertEqual(Derived.rankTest([1, 2, 3], [1, 2, 3]), 0, accuracy: 0.0001)
        XCTAssertEqual(Derived.rankTest([5, 5, 5], [5, 5, 5]), 0, "all the same: nothing to say")
        XCTAssertEqual(Derived.rankTest([], []), 0)
        let low = (1...20).map(Double.init), high = (21...40).map(Double.init)
        XCTAssertEqual(Derived.rankTest(high, low), 5.41, accuracy: 0.01)
        XCTAssertEqual(Derived.rankTest(low, high), -Derived.rankTest(high, low), accuracy: 0.0001)
        // One enormous day among ordinary ones is not a pattern, whatever it does to the average.
        XCTAssertLessThan(abs(Derived.rankTest(low.dropLast() + [100_000], low)), 1)
        // By chance alone it speaks about once in a thousand.
        var dice = Dice(state: 7), wrong = 0
        for _ in 0..<1000 where abs(Derived.rankTest((0..<30).map { _ in dice.roll() }, (0..<60).map { _ in dice.roll() })) >= Derived.patternStrength { wrong += 1 }
        XCTAssertLessThanOrEqual(wrong, 5)
    }

    func testAPatternIsClearOrAbsent() {
        let found = d.patterns
        XCTAssertTrue(found.contains { $0.id == "slept.The night after training" }, "the demo's nights were made so")
        for pattern in found {
            XCTAssertGreaterThanOrEqual(min(pattern.days.with, pattern.days.without), Derived.patternDays)
            XCTAssertGreaterThanOrEqual(pattern.strength, Derived.patternStrength)
            XCTAssertEqual(max(pattern.share, pattern.other), 1, accuracy: 0.0001)
        }
        // Nights that have nothing to do with the days.
        var random = data, dice = Dice(state: 11)
        random.body = data.body.map { night in
            var night = night
            night.sleepS = Int(6 * 3600 + dice.roll() * 7200)
            return night
        }
        XCTAssertFalse(Derived(data: random, now: now).patterns.contains { $0.id.hasPrefix("slept") })
        XCTAssertTrue(Derived(data: VaultData(), now: now).patterns.isEmpty)
    }

    // MARK: Money ahead

    func testTheForecastMovesOnTheRightDays() throws {
        let empty = Derived(data: VaultData(), now: now)
        func run(_ fixed: [(day: Int, amount: Double)], _ choice: Derived.Ahead.Choice, owed: Double = 0) -> [String: Double] {
            let ahead = Derived.Ahead(start: 1000, from: empty.today, to: day("2027-02-28"), hourPay: 20, owed: owed, fixed: fixed, usual: choice)
            return Dictionary(empty.balances(ahead, choice).map { (cal.isoDay($0.date), $0.balance) }, uniquingKeysWith: { $1 })
        }
        let rent = run([(1, 400)], .init(hours: 0, other: 0, spending: 400))
        XCTAssertEqual(rent["2026-11-11"], 1000)
        XCTAssertEqual(try XCTUnwrap(rent["2026-11-30"]), 1000, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(rent["2026-12-01"]), 600, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(rent["2027-02-28"]), -200, accuracy: 0.001)
        let last = run([(31, 100)], .init(hours: 0, other: 0, spending: 100))
        XCTAssertEqual(try XCTUnwrap(last["2026-11-30"]), 900, accuracy: 0.001, "the 31st is the last day of a shorter month")
        XCTAssertEqual(try XCTUnwrap(last["2027-02-28"]), 600, accuracy: 0.001)
        let lessons = run([], .init(hours: 3, other: 50, spending: 0), owed: 70), month = 3 * 20 * 52.0 / 12
        XCTAssertEqual(try XCTUnwrap(lessons["2026-12-01"]), 1050, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(lessons["2026-12-05"]), 1050 + 70 + month, accuracy: 0.001, "what is owed comes with the first payday")
        XCTAssertEqual(try XCTUnwrap(lessons["2027-01-05"]), 1100 + 70 + 2 * month, accuracy: 0.001)
        // Everything else a month costs goes out evenly, and a whole month of it is the whole amount.
        let food = run([], .init(hours: 0, other: 0, spending: 310))
        XCTAssertEqual(try XCTUnwrap(food["2026-12-31"]) - (try XCTUnwrap(food["2026-11-30"])), -310, accuracy: 0.001)
        // Less than the fixed costs is still what he set.
        let little = run([(3, 400)], .init(hours: 0, other: 0, spending: 100))
        XCTAssertEqual(try XCTUnwrap(little["2026-12-31"]), 900, accuracy: 0.001)
        XCTAssertNil(empty.ahead, "no balance, no forecast")
        XCTAssertEqual(try XCTUnwrap(d.ahead).start, 1284.35, accuracy: 0.001)
    }

    // MARK: The body

    private func nights(_ last: BodyDay, before count: Int = 20) -> Derived {
        var data = VaultData()
        data.body = (1...count).reversed().map { back in
            BodyDay(date: Stamp(date: cal.add(days: -back, to: d.today), hasTime: false), sleepS: 27_000 + (back % 3) * 600, bed: "23:41", up: "07:10", hrv: 60 + Double(back % 5), restingHr: 50 + back % 3)
        } + [last]
        return Derived(data: data, now: now)
    }

    func testReadinessCountsTheSigns() throws {
        let today = Stamp(date: d.today, hasTime: false)
        let good = try XCTUnwrap(nights(BodyDay(date: today, sleepS: 28_800, hrv: 64, restingHr: 50)).readiness)
        XCTAssertEqual(good.line, "A good day to push")
        XCTAssertEqual(good.signs.map(\.id), ["Sleep", "Heart-rate variability", "Resting heart rate"], "nothing is said about what is not known")
        let bad = try XCTUnwrap(nights(BodyDay(date: today, sleepS: 18_000, hrv: 40, restingHr: 58)).readiness)
        XCTAssertEqual(bad.line, "Take it easy today")
        XCTAssertEqual(bad.detail, "0 of 3 signs are as good as usual")
        XCTAssertEqual(bad.signs.map(\.note), ["Lower than usual", "Lower than usual", "Higher than usual"])
        for sign in good.signs + bad.signs {
            XCTAssertTrue((0...1).contains(sign.place) && sign.usual.lowerBound >= 0 && sign.usual.upperBound <= 1, sign.id)
        }
        XCTAssertNil(nights(BodyDay(date: today, sleepS: 28_800, hrv: 64), before: 5).readiness, "a week of nights first")
        XCTAssertNil(nights(BodyDay(date: Stamp(date: cal.add(days: -3, to: d.today), hasTime: false), sleepS: 28_800, hrv: 64)).lastNight.flatMap { cal.days(from: $0.date.date, to: d.today) > 1 ? $0 : nil }, "an old night is not last night")
    }

    func testNightsStandOnOneClock() throws {
        let last = try XCTUnwrap(nights(BodyDay(date: Stamp(date: d.today, hasTime: false), sleepS: 25_000, bed: "00:30", up: "08:00")).nights(3).last)
        XCTAssertEqual(last.from, 12.5, accuracy: 0.001, "half past midnight, counted from noon")
        XCTAssertEqual(last.to, 20, accuracy: 0.001)
        let before = try XCTUnwrap(nights(BodyDay(date: Stamp(date: d.today, hasTime: false))).nights(3).last)
        XCTAssertEqual(before.from, 11 + 41.0 / 60, accuracy: 0.001, "a night without times is left out")
    }

    func testTheWatchFile() {
        XCTAssertGreaterThan(data.body.count, 100)
        XCTAssertEqual(data.body.map(\.date.date), data.body.map(\.date.date).sorted())
        XCTAssertNotNil(data.bodyUpdated)
        // A broken or missing file leaves the vault's own activities.
        let broken = VaultData.load(VaultReader(root: DemoVault.url, overlay: [VaultData.garminFile: "{ not json"]))
        XCTAssertTrue(broken.body.isEmpty)
        XCTAssertFalse(broken.activities.isEmpty)
        let nights = VaultData.load(VaultReader(root: DemoVault.url, overlay: [VaultData.garminFile: #"{"days":[{"date":"2026-11-11","sleep_s":25200}],"activities":[]}"#]))
        XCTAssertEqual(nights.body.map(\.sleepS), [25_200])
        XCTAssertEqual(nights.activities, broken.activities)
        XCTAssertNil(nights.bodyUpdated)
    }
}

/// Blocks in other places, tabs of his own, and what is saved about them.
@MainActor
final class LayoutTests: XCTestCase {
    private func ids(_ tab: Tab, _ slot: DeskSection.Slot, _ prefs: Preferences) -> [String] {
        TabLayout.arranged(tab, slot, prefs: prefs.layouts[tab.rawValue]).map(\.id)
    }

    func testALayoutSavedByAnOlderDeskStillLoads() throws {
        let name = "desk.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data(#"{"today":{"order":["today.emails","today.list"],"hidden":["today.drafts"]}}"#.utf8), forKey: "layouts")
        let prefs = Preferences(defaults: defaults)
        XCTAssertEqual(prefs.layouts["today"]?.hidden, ["today.drafts"])
        XCTAssertEqual(ids(.today, .main, prefs).filter { ["today.emails", "today.list"].contains($0) }, ["today.emails", "today.list"])
        XCTAssertTrue(ids(.today, .main, prefs).contains("today.three"), "a new block shows up in an old layout")
        XCTAssertEqual(prefs.gauge(on: .today), .today)
        // What is saved now is there after a restart.
        let own = try XCTUnwrap(prefs.addOwnTab("Exam week"))
        prefs.place("study.target", at: .side, tab: own)
        prefs.setGauge(.studying, on: own)
        prefs.look = .glass
        prefs.cockpit = [.health, .today, .year]
        let again = Preferences(defaults: defaults)
        XCTAssertEqual(again.title(own), "Exam week")
        XCTAssertEqual(ids(own, .side, again), ["study.target"])
        XCTAssertEqual(again.gauge(on: own), .studying)
        XCTAssertEqual(again.look, .glass)
        XCTAssertEqual(again.cockpit, [.health, .today, .year])
    }

    /// An order saved before "Today's three" was made: the block stands where it does by default, not at the foot of the page.
    func testANewBlockKeepsItsNeighbourInASavedOrder() {
        let prefs = Preferences(defaults: nil)
        prefs.layouts["today"] = TabPrefs(order: ["today.deadlines", "today.today", "today.inbox", "today.health", "today.list", "today.emails", "today.drafts",
                                                  "today.waiting", "today.calendar", "today.confirm", "today.study", "today.timeline"])
        XCTAssertEqual(ids(.today, .main, prefs), ["today.three", "today.list", "today.emails", "today.drafts", "today.waiting"])
        XCTAssertEqual(ids(.today, .rail, prefs), ["today.health", "today.calendar", "today.confirm", "today.study"], "the rest stays as he put it")
        // Whatever he put first, the new block leads it; a block from another tab goes last.
        prefs.layouts["today"]?.order = ["today.waiting", "today.emails", "today.drafts", "today.list"]
        prefs.place("study.target", at: .main, tab: .today)
        XCTAssertEqual(ids(.today, .main, prefs), ["today.three", "today.waiting", "today.emails", "today.drafts", "today.list", "study.target"])
    }

    func testTheCockpitsDials() throws {
        let store = Store()
        XCTAssertEqual(store.dials, [.studying, .today, .finance])
        let later = try XCTUnwrap(Parse.day("2026-12-22", store.cal))
        XCTAssertEqual(Derived(data: store.data, now: later).usualDials, [.uni, .today, .finance], "the exam is over, so the next deadline takes its place")
        XCTAssertEqual(Derived(data: VaultData(), now: later).usualDials.count, 3)
        store.setDial(0, .health)
        XCTAssertEqual(store.dials, [.health, .today, .finance])
        XCTAssertEqual(store.prefs.cockpit, store.dials, "his from now on")
    }

    func testABlockGoesToAnyPlaceOnAnyTab() {
        let prefs = Preferences(defaults: nil)
        prefs.place("today.list", at: .side, tab: .today)
        XCTAssertTrue(ids(.today, .side, prefs).contains("today.list"))
        XCTAssertFalse(ids(.today, .main, prefs).contains("today.list"))
        prefs.place("tutoring.owed", at: .lead, tab: .today)
        XCTAssertEqual(ids(.today, .lead, prefs), ["today.deadlines", "tutoring.owed"])
        XCTAssertTrue(ids(.tutoring, .lead, prefs).contains("tutoring.owed"), "it stays where it came from too")
        prefs.setHidden(true, section: "tutoring.owed", tab: .today)
        XCTAssertEqual(ids(.today, .lead, prefs), ["today.deadlines"])
        prefs.place("tutoring.owed", at: .rail, tab: .today)
        XCTAssertTrue(ids(.today, .rail, prefs).contains("tutoring.owed"), "placing it again shows it")
        prefs.remove("tutoring.owed", tab: .today)
        XCTAssertFalse(ids(.today, .rail, prefs).contains("tutoring.owed"))
        // A block or a place a later version does not know is left out, not a crash.
        prefs.layouts["today"]?.places = ["gone.block": "main", "today.list": "attic"]
        XCTAssertTrue(ids(.today, .main, prefs).contains("today.list"))
        let blocks = TabLayout.catalogue.flatMap(\.blocks)
        XCTAssertEqual(Set(blocks.map(\.id)).count, blocks.count, "an id means one block in the whole app")
        for slot in DeskSection.Slot.allCases { XCTAssertEqual(DeskSection.Slot(key: slot.key), slot) }
        XCTAssertEqual(DeskSection.Slot.allCases.map(\.key), ["lead", "gauge", "side", "main", "rail"], "saved in the preferences")
    }

    func testTabsOfHisOwn() {
        let store = Store(), prefs = store.prefs
        XCTAssertFalse(store.visibleTabs.contains { $0.isOwn })
        store.addOwnTab()
        XCTAssertEqual(store.tab, .own1)
        XCTAssertEqual(prefs.gauge(on: .own1), .today)
        XCTAssertEqual([prefs.addOwnTab("Two"), prefs.addOwnTab("Three"), prefs.addOwnTab("Four")], [.own2, .own3, nil])
        XCTAssertEqual(store.visibleTabs.filter(\.isOwn).map(prefs.title), ["My tab", "Two", "Three"])
        prefs.place("today.list", at: .main, tab: .own1)
        prefs.setHidden(true, section: "today.list", tab: .today)
        prefs.resetLayout()
        XCTAssertEqual(ids(.own1, .main, prefs), ["today.list"], "Reset leaves his tabs alone")
        XCTAssertTrue(ids(.today, .main, prefs).contains("today.list"))
        store.removeOwnTab(.own1)
        XCTAssertEqual(store.tab, .today)
        XCTAssertNil(prefs.layouts["own1"])
        XCTAssertEqual(prefs.addOwnTab(), .own1, "the place is free again")
    }

    func testASetupBringsEverythingBack() throws {
        let name = "desk.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = Preferences(defaults: defaults)
        prefs.wantsLive = false
        let store = Store(prefs: prefs)
        prefs.saveSetup("  ")
        XCTAssertTrue(prefs.setups.isEmpty, "no name, no setup")
        prefs.saveSetup("Normal")
        store.addOwnTab()
        prefs.place("study.target", at: .side, tab: .own1)
        prefs.setHidden(true, section: "today.emails", tab: .today)
        prefs.setShown(false, tab: .health)
        prefs.look = .glass
        prefs.saveSetup("Exam week")
        XCTAssertEqual(prefs.setups.map(prefs.isOn), [false, true])
        store.use(prefs.setups[0])
        XCTAssertEqual(prefs.setups.map(prefs.isOn), [true, false])
        XCTAssertEqual(prefs.look, .instrument)
        XCTAssertEqual(store.tab, .today, "the tab on screen is not in this setup")
        XCTAssertTrue(ids(.today, .main, prefs).contains("today.emails"))
        XCTAssertTrue(prefs.shows(.health))
        // Something new that was not saved is kept when another setup is chosen.
        prefs.palette = .saffron
        store.use(prefs.setups[1])
        XCTAssertEqual(prefs.setups.map(\.name), ["Normal", "Exam week", Preferences.lastSetup])
        XCTAssertEqual(prefs.setups[2].palette, Palette.saffron.rawValue)
        XCTAssertEqual(ids(.own1, .side, prefs), ["study.target"])
        prefs.saveSetup("exam WEEK")
        XCTAssertEqual(prefs.setups.count, 3, "the same name is saved over")
        XCTAssertEqual(Preferences(defaults: defaults).setups, prefs.setups)
    }

    /// Space on another tab must not tick a task he cannot see.
    func testTheChosenRowStaysOnItsPage() throws {
        let store = Store()
        let first = try XCTUnwrap(store.d.focus.first)
        XCTAssertEqual(store.selection, .row(first.id))
        store.show(.finance)
        XCTAssertNil(store.selection)
        let before = store.d.focus.map(store.d.isDone)
        store.tickSelection()
        XCTAssertEqual(store.d.focus.map(store.d.isDone), before)
        store.show(.today)
        XCTAssertEqual(store.selection, .row(first.id))
        store.tickSelection()
        XCTAssertNotEqual(store.d.focus.map(store.d.isDone), before)
    }

    func testWhatWasPutOffIsForTodayOnly() throws {
        let prefs = Preferences(defaults: nil)
        let store = Store(prefs: prefs)
        let move = try XCTUnwrap(store.moves.first)
        store.skip(move)
        XCTAssertFalse(store.moves.contains { $0.id == move.id })
        XCTAssertNil(prefs.dayMoves, "Demo saves nothing")
        let person = try XCTUnwrap(store.moves.first { $0.kind == .person })
        store.finish(person)
        XCTAssertEqual(store.dayMoves.done, [person.id])
        XCTAssertNotEqual(store.moves.first { $0.kind == .person }?.id, person.id)
        XCTAssertFalse(store.d.people(status: .notContacted).contains { "person.\($0.id)" == person.id })
    }
}
