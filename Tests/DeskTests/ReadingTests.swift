import XCTest
@testable import Desk

/// What the gauge says on each tab, at the demo clock (Wed 11 Nov 2026, 08:12) and at awkward moments.
final class ReadingTests: XCTestCase {
    private let cal = DeskCalendar(timeZone: "Europe/Madrid")
    private lazy var data = VaultData.load(VaultReader(root: DemoVault.url))
    private lazy var d = Derived(data: data, now: Parse.day(data.settings.demoToday, cal)!)

    private func at(_ iso: String) -> Derived { Derived(data: data, now: Parse.stamp(iso, cal)!.date) }
    private func text(_ face: GaugeReading.Face) -> String { (face.value.map(\.text) + [face.title]).joined(separator: " ") }

    func testWhatTheGaugeSaysOnEachTab() throws {
        let expected: [(Tab, String, String?)] = [
            (.today, "1 h 48 until Deep work · Grad-CAM figures", "at 10:00"),
            (.studying, "16 days to the exam", "29% of the work done"),
            (.projects, "1 day to AF detection from ECG", "Thu 12 Nov"),
            (.internships, "19 days to Meridian Health AI", "Mon 30 Nov"),
            (.uni, "19 days to Alpine Institute of Technology", "Mon 30 Nov"),
            (.tutoring, "9.5 h taught in November", "of 29 planned"),
            (.history, "6569 € earned in 2026", "of 7529.5 € in 2025"),
            (.finance, "994 € spent in November", "of a usual 990 €"),
            (.health, "2 h 37 trained this week", "of a usual 3 h 34"),
            (.system, "13 of 14 nights ran", "1 failed"),
        ]
        for (tab, words, note) in expected {
            let reading = try XCTUnwrap(d.reading(for: tab), tab.title)
            XCTAssertEqual(text(reading.face), words)
            XCTAssertEqual(reading.face.note, note)
        }
        XCTAssertNil(d.reading(for: .portfolio))
    }

    /// Wherever the clock stands, nothing falls off the scale and no two parts share an id.
    func testEveryReadingStaysOnItsScale() {
        for now in ["2026-11-11T08:12:00+01:00", "2026-11-01T00:05:00+01:00", "2026-11-11T23:58:00+01:00", "2026-12-31T23:50:00+01:00",
                    "2027-01-01T00:01:00+01:00", "2026-11-27T10:31:00+01:00", "2027-08-15T12:00:00+02:00"] {
            let d = at(now)
            for tab in Tab.allCases {
                guard let reading = d.reading(for: tab) else { continue }
                let place = "\(tab.title) at \(now)"
                for arc in reading.arcs {
                    XCTAssertTrue(arc.start >= 0 && arc.start <= arc.end && arc.end <= 1.0001, "\(place): \(arc.id) \(arc.start)…\(arc.end)")
                }
                XCTAssertEqual(Set(reading.arcs.map(\.id)).count, reading.arcs.count, place)
                for spot in [reading.needle, reading.mark, reading.red].compactMap({ $0 }) + reading.ticks.map(\.at) {
                    XCTAssertTrue(spot.isFinite && spot >= 0 && spot <= 1.0001, "\(place): \(spot)")
                }
            }
        }
    }

    func testTheDayOnTheGauge() throws {
        let reading = try XCTUnwrap(d.reading(for: .today))
        XCTAssertEqual(try XCTUnwrap(reading.needle), 1.2 / 15, accuracy: 0.0001, "08:12 on a scale from 7 to 22")
        XCTAssertEqual(reading.clock, "08:12")
        XCTAssertEqual(reading.foot, "0 of 6 done today")
        // The run is over, the rest is to come. Between them the free time, from now on.
        XCTAssertEqual(reading.arcs.filter { $0.tone == .dim }.count, 1)
        XCTAssertEqual(reading.arcs.filter { $0.tone == .bright }.count, 4)
        XCTAssertEqual(reading.arcs.filter { $0.tone == .free }.map(\.face.note), ["08:12 to 10:00", "11:30 to 13:30", "14:00 to 17:00", "18:00 to 19:00", "20:00 to 22:00"])
        // During an event it counts down to its end, and the event is lit in the needle's colour.
        let busy = try XCTUnwrap(at("2026-11-11T10:45:00+01:00").reading(for: .today))
        XCTAssertEqual(text(busy.face), "45 min left of Deep work · Grad-CAM figures")
        XCTAssertEqual(busy.arcs.filter { $0.tone == .now }.count, 1)
        // Another day has no now: no needle, no clock, and nothing of it is over.
        let other = try XCTUnwrap(d.reading(for: .today, day: cal.add(days: 1, to: d.today)))
        XCTAssertNil(other.needle)
        XCTAssertNil(other.clock)
        XCTAssertFalse(other.arcs.contains { $0.tone == .dim || $0.tone == .now })
        XCTAssertEqual(other.face.note, "Thursday 12 November")
    }

    func testFreeTimeSkipsShortGapsAndOverlaps() {
        func busy(_ from: Double, _ to: Double) -> GaugeReading.Arc {
            .init(id: "\(from)", start: (from - 7) / 15, end: (to - 7) / 15, face: .init(value: [], title: ""))
        }
        // 9 to 11 and 10 to 12 overlap; 12:20 is too soon after 12 to count; the day ends busy.
        let free = Derived.free(around: [busy(10, 12), busy(9, 11), busy(12.0 + 1.0 / 3, 21), busy(21, 22)], from: 0)
        XCTAssertEqual(free.map(\.face.note), ["07:00 to 09:00"])
        XCTAssertEqual(free.first?.face.value.map(\.text), ["2", "h"])
        XCTAssertTrue(Derived.free(around: [], from: 1).isEmpty)
    }

    func testTheNearestArcAnswers() throws {
        let reading = try XCTUnwrap(d.reading(for: .uni))
        let first = try XCTUnwrap(reading.arcs.first)
        XCTAssertEqual(reading.arc(at: first.end + 0.01)?.id, first.id, "a thin mark can be caught from just beside it")
        XCTAssertNil(reading.arc(at: 0.02))
        XCTAssertEqual(reading.arcs.map(\.opens), d.seasonDates(.uni).map(\.opens), "a mark opens what its row opens")
    }

    func testTheSeasonLooksAhead() {
        for tab in [Tab.projects, .internships, .uni] {
            let dates = d.seasonDates(tab)
            XCTAssertFalse(dates.isEmpty)
            XCTAssertEqual(dates.map(\.date), dates.map(\.date).sorted())
            XCTAssertTrue(dates.allSatisfy { cal.days(from: d.today, to: $0.date) >= 0 })
        }
        XCTAssertTrue(d.seasonDates(.finance).isEmpty)
        // Long after the last date the scale is still there, and it says so.
        XCTAssertEqual(at("2027-08-15T12:00:00+02:00").reading(for: .uni)?.face.title, "No deadlines ahead")
    }

    func testRoundScales() {
        XCTAssertEqual(GaugeReading.round(to: 1188).compactMap(\.text), ["0", "500", "1000"])
        XCTAssertEqual(GaugeReading.round(to: 4.3).compactMap(\.text), ["0", "1", "2", "3", "4"])
        XCTAssertTrue(GaugeReading.round(to: 0).isEmpty)
        XCTAssertTrue(GaugeReading.round(to: .infinity).isEmpty)
    }

    func testMoneyKeepsItsUnitApart() {
        XCTAssertEqual(Derived.moneyParts("1284.35 €"), [.init(text: "1284.35"), .init(text: "€", unit: true)])
        XCTAssertEqual(Derived.moneyParts("—"), [.init(text: "—")])
    }

    @MainActor func testLongFiguresAreSetSmaller() {
        XCTAssertEqual(GaugeView.fit([.init(text: "994"), .init(text: "€", unit: true)]), 1)
        XCTAssertLessThan(GaugeView.fit([.init(text: "12345"), .init(text: "€", unit: true)]), 0.7)
    }

    // MARK: The sentences under the titles

    func testTheSentencesAddWhatTheGaugeDoesNotSay() {
        func sentence(_ d: Derived, _ tab: Tab) -> String { d.summary(for: tab).map(\.text).joined() }
        XCTAssertEqual(sentence(d, .uni), "5 programmes. Next for Alpine Institute of Technology: motivation letter.")
        XCTAssertEqual(sentence(d, .history), "594 lessons with 7 students since September 2024.")
        XCTAssertEqual(sentence(d, .finance), "22 payments in November so far. At this pace the month ends near 1890 €.")
        XCTAssertEqual(sentence(d, .system), "14 of 15 runs succeeded since 29 Oct. Scheduled daily at 06:30.")
        XCTAssertTrue(sentence(d, .tutoring).hasSuffix(", today, 17:00–18:00."), sentence(d, .tutoring))
        XCTAssertEqual(sentence(at("2026-11-15T21:00:00+01:00"), .tutoring), "No more lessons this week.")
        // In its first days a month says nothing about its end.
        XCTAssertNil(at("2026-11-02T09:00:00+01:00").projectedSpending)
    }

    func testAnEventLineSaysPlaceAndEnd() throws {
        func event(_ json: String) throws -> CalEvent { try XCTUnwrap(d.events(on: d.today).first { $0.id.contains(json) || $0.title.contains(json) }) }
        XCTAssertEqual(d.eventSubtitle(try event("Morning run")), "Retiro park, until 07:45")
        XCTAssertEqual(d.eventSubtitle(try event("Deep work")), "Until 11:30")
    }
}

/// The page around the gauge.
final class PageTests: XCTestCase {
    func testTheGridKeepsTheGaugeInTheMiddle() {
        let t = Theme(look: .instrument)
        let wide = PageGrid(CGSize(width: 1440, height: 744), t)
        XCTAssertTrue(wide.wide)
        XCTAssertEqual(wide.left, wide.rail, "the same room on each side")
        XCTAssertEqual(wide.left + wide.gauge + wide.rail + 2 * t.gutter, wide.content, accuracy: 0.01)
        let narrow = PageGrid(CGSize(width: 1100, height: 548), t)
        XCTAssertFalse(narrow.wide)
        XCTAssertEqual(narrow.gauge, t.gaugeMin)
        XCTAssertEqual(narrow.left + narrow.gauge + t.gutter, narrow.content, accuracy: 0.01)
        XCTAssertEqual(PageGrid(CGSize(width: 3000, height: 1600), t).content, t.pageMax)
        XCTAssertEqual(PageGrid(CGSize(width: 3000, height: 1600), t).gauge, t.gaugeMax)
        // While a window opens it can have no size at all.
        XCTAssertGreaterThanOrEqual(PageGrid(.zero, t).left, 0)
    }

    /// Hidden and moved sections are saved by id: an id that changes would bring them back.
    @MainActor func testSectionIdsStay() {
        let kept: [Tab: [String]] = [
            .today: ["today.deadlines", "today.today", "today.list", "today.emails", "today.drafts", "today.waiting", "today.timeline", "today.confirm", "today.study", "today.calendar", "today.health"],
            .studying: ["study.hero", "study.target", "study.done", "study.lists", "study.review", "study.theory", "study.problems", "study.plan", "study.papers"],
            .tutoring: ["tutoring.hours", "tutoring.thisMonth", "tutoring.owed", "tutoring.donut", "tutoring.waiting", "tutoring.monthEnd", "tutoring.month", "tutoring.payments", "tutoring.week"],
            .finance: ["finance.spent", "finance.balance", "finance.received", "finance.usual", "finance.categories", "finance.insights", "finance.budgets", "finance.fixed", "finance.calendar", "finance.trips", "finance.months", "finance.places", "finance.payments"],
            .health: ["health.sessions", "health.time", "health.distance", "health.streak", "health.weeks", "health.activities"],
            .system: ["system.latest", "system.strip", "system.models", "system.history"],
            .uni: ["uni.runway", "uni.programmes", "uni.contacts"],
        ]
        for (tab, ids) in kept {
            XCTAssertEqual(Set(ids).subtracting(TabLayout.sections(for: tab).map(\.id)), [], tab.title)
        }
    }

    @MainActor func testNeighboursInCustomiseAreNeighboursOnThePage() {
        for tab in Tab.allCases {
            let sections = TabLayout.sections(for: tab), grouped = TabLayout.bySlot(sections)
            XCTAssertEqual(Set(grouped.map(\.id)), Set(sections.map(\.id)))
            let slots = grouped.map(\.slot)
            XCTAssertEqual(zip(slots, slots.dropFirst()).filter { $0 != $1 }.count, Set(slots).count - 1, "\(tab.title): each place once")
            XCTAssertLessThanOrEqual(sections.filter { $0.slot == .gauge }.count, 1)
        }
    }
}
