import XCTest
@testable import Desk

/// Questions typed into Find, and "add …", at the demo clock (Wed 11 Nov 2026). Every name and number here is invented.
final class QuestionTests: XCTestCase {
    private let cal = DeskCalendar(timeZone: "Europe/Madrid")
    private lazy var data = VaultData.load(VaultReader(root: DemoVault.url))
    private lazy var d = Derived(data: data, now: Parse.day(data.settings.demoToday, cal)!)

    private func value(_ question: String) -> String? { Ask(question, in: d)?.answer(d)?.value.map(\.text).joined(separator: " ") }

    func testWhatIsUnderstood() throws {
        let table: [(String, Ask.Measure, Ask.Shape, String?, [SpendCategory], String?)] = [
            ("how much did I spend on food last month", .spent, .total, "October", [.food, .groceries], nil),
            ("¿Cuánto gasté en comida el mes pasado?", .spent, .total, "October", [.food, .groceries], nil),
            ("What did I spend at Mercadona this year?", .spent, .total, "2026 so far", [], "mercadona"),
            ("biggest payment this month", .spent, .most, "November so far", [], nil),
            ("average spending per month this year", .spent, .per(.month), "2026 so far", [], nil),
            ("how much have I spent since September", .spent, .total, "Since 1 September 2026", [], nil),
            ("groceries in the last 3 weeks", .spent, .total, "Last 3 weeks", [.groceries], nil),
            ("cuántas horas di clase en octubre", .taught, .total, "October", [], nil),
            ("how many lessons did I teach in September", .taught, .count, "September", [], nil),
            ("how much did I earn in 2025", .earned, .total, "2025", [], nil),
            ("how many hours did I spend training this week", .trained, .total, "This week so far", [], nil),
            ("how often did I run last month", .trained, .count, "October", [], "Run"),
            ("how long did I sleep last night", .slept, .total, "Last night", [], nil),
            ("average sleep this month", .slept, .per(.week), "November so far", [], nil),
            ("who owes me money", .owed, .total, nil, [], nil),
            ("who has not paid me yet", .owed, .total, nil, [], nil),
            ("which parents owe me money", .owed, .total, nil, [], nil),
            ("¿quién me debe dinero?", .owed, .total, nil, [], nil),
            ("what is my balance", .balance, .total, nil, [], nil),
            ("when is my next deadline", .due, .total, nil, [], nil),
            ("when is my exam?", .due, .total, nil, [], "exam"),
            ("when is the Lakeside deadline", .due, .total, nil, [], "lakeside"),
            ("qué tengo que entregar", .due, .total, nil, [], nil),
            ("how much does Emma owe me for her lessons", .owed, .total, nil, [], "emma"),
            ("how much does Emma owe me", .owed, .total, nil, [], "emma"),
            ("how far did I run this month", .distance, .total, "November so far", [], "Run"),
            ("when did I last run", .trained, .last, "Since 2024", [], "Run"),
            ("last time I paid Mercadona", .spent, .last, "Since 2024", [], "mercadona"),
            ("how many times did I go to the gym", .trained, .count, nil, [], "Strength"),
            ("how well did I sleep this week", .slept, .total, "This week so far", [], nil),
            ("most expensive payment last month", .spent, .most, "October", [], nil),
            ("gasto medio al mes", .spent, .per(.month), nil, [], nil),
            ("cuánto gasté en el súper", .spent, .total, "November so far", [.groceries], nil),
            ("spent on eating out last month", .spent, .total, "October", [.food], nil),
            ("takeaway food this month", .spent, .total, "November so far", [.food], nil),
        ]
        for (question, measure, shape, period, categories, word) in table {
            guard let ask = Ask(question, in: d) else { XCTFail("not understood: \(question)"); continue }
            XCTAssertEqual(ask.measure, measure, question)
            XCTAssertEqual(ask.shape, shape, question)
            if let period { XCTAssertEqual(ask.period.name, period, question) }
            XCTAssertEqual(ask.categories, categories, question)
            XCTAssertEqual(ask.word, word, question)
            XCTAssertNotNil(ask.answer(d), question)
        }
    }

    /// A word nobody knows changes the question, so it gets no answer rather than a wrong one.
    func testWhatIsNotUnderstoodGetsNoAnswer() {
        for question in ["how much did I spend on presents in Paris", "how much did my sister spend last month", "weather tomorrow", "how tall is the Eiffel tower",
                         "how much can I spend today", "how much did I save last month", "how much do I owe my parents", "am I spending too much", "I haven't paid the rent", "hanna w", "email from the lab", "write a poem about money", "", "a", "how much", "2026", "last month"] {
            XCTAssertNil(Ask(question, in: d), question)
        }
        // The language model dropped the time: the one he typed counts.
        XCTAssertEqual(Ask("spent taxis", in: d, said: "¿Se me ha ido la mano con los taxis este año?")?.period.name, "2026 so far")
        XCTAssertEqual(Ask("spent taxis october", in: d, said: "taxis, este año")?.period.name, "October")
        XCTAssertEqual(Ask("spent restaurants october", in: d, said: "Was October an expensive month for food?")?.categories, [.food, .groceries])
        XCTAssertEqual(Ask("spent restaurants october", in: d, said: "Did I burn a lot on dinners out in October?")?.categories, [.food])
        // Nothing breaks on an empty Desk.
        let empty = Derived(data: VaultData(), now: d.now)
        for question in ["how much did I spend last month", "who owes me money", "what is my balance", "next deadline", "how long did I sleep last night"] {
            _ = Ask(question, in: empty)?.answer(empty)
        }
    }

    func testTheAnswersAreCounted() throws {
        XCTAssertEqual(value("how much did I spend on eating out last month"), "259 €")
        let october = -d.spending.filter { $0.date.hasPrefix("2026-10") }.map(\.amount).reduce(0, +)
        let food = -d.spending.filter { $0.date.hasPrefix("2026-10") && [.food, .groceries].contains($0.category) }.map(\.amount).reduce(0, +)
        XCTAssertEqual(value("how much did I spend on food last month"), d.money(food.rounded()))
        XCTAssertEqual(Ask("food last month", in: d)?.answer(d)?.title, "spent on eating out and groceries")
        XCTAssertEqual(value("how much did I spend in October"), d.money(october.rounded()))
        XCTAssertEqual(value("spent last month"), value("cuánto gasté en octubre"))
        let lessons = d.taughtDays.filter { cal.monthKey($0.date) == "2026-09" }
        XCTAssertEqual(value("how many lessons did I teach in September"), "\(lessons.count) lessons")
        XCTAssertEqual(value("how many hours did I teach in September"), "\(Parse.number(lessons.map(\.hours).reduce(0, +))) h")
        // Two lessons in the note without a date: the month still has all its hours, and a week only what is dated.
        var undated = data
        undated.tutoring.lessonDates = Array(d.taughtDays.filter { cal.monthKey($0.date) == "2026-09" }.dropLast(2))
        let some = Derived(data: undated, now: d.now)
        XCTAssertEqual(Ask("how many lessons did I teach in September", in: some)?.answer(some)?.value.first?.text, "\(lessons.count)")
        XCTAssertEqual(Ask("how much did I earn in September", in: some)?.answer(some)?.value.first?.text, value("how much did I earn in September"))
        XCTAssertEqual(value("who owes me money"), d.money(d.owedAmount))
        XCTAssertEqual(value("how long did I sleep last night"), "6 h 22")
        let runs = data.activities.filter { $0.type == "Run" && cal.monthKey($0.date.date) == "2026-10" }
        XCTAssertEqual(value("how often did I run last month"), "\(runs.count) \(runs.count == 1 ? "session" : "sessions")")
        XCTAssertEqual(value("how much did I earn in 2025"), d.money(d.earnings(inYear: "2025").amount.rounded()))
        XCTAssertEqual(value("when did I last run"), "Today")
        XCTAssertEqual(value("when is my exam"), "16 days")
        let ran = runsThisMonth.compactMap(\.distanceM).reduce(0, +) / 1000
        XCTAssertEqual(value("how far did I run this month"), "\(Parse.number((ran * 10).rounded() / 10)) km")
        // A time with nothing in it says so.
        XCTAssertEqual(try XCTUnwrap(Ask("how much did I spend in 2019", in: d)?.answer(d)).note, "Nothing recorded in that time.")
    }

    private var runsThisMonth: [Activity] { data.activities.filter { $0.type == "Run" && cal.monthKey($0.date.date) == "2026-11" } }

    func testAQuickTask() {
        let table: [(String, String, String?)] = [
            ("add call the lab tomorrow", "call the lab", "2026-11-12"),
            ("add pay the rent on Friday", "pay the rent", "2026-11-13"),
            ("add run on Wednesday", "run", "2026-11-18"),
            ("add send the CV by 15 Nov", "send the CV", "2026-11-15"),
            ("add dentist 3/12", "dentist", "2026-12-03"),
            ("add renew the card in 10 days", "renew the card", "2026-11-21"),
            ("todo birthday 2 January", "birthday", "2027-01-02"),
            ("añade llamar a Ana mañana", "llamar a Ana", "2026-11-12"),
            ("+ milk", "milk", nil),
            ("add read pages 4 of 12", "read pages 4 of 12", nil),
        ]
        for (typed, title, due) in table {
            let task = QuickTask(typed, d)
            XCTAssertEqual(task?.title, title, typed)
            XCTAssertEqual(task?.due.map(cal.isoDay), due, typed)
        }
        for typed in ["add ", "address book", "add tomorrow", "call the lab tomorrow"] { XCTAssertNil(QuickTask(typed, d), typed) }
    }

    func testATaskGoesToTheEndOfTheInbox() throws {
        let text = "# Tasks\n\n## Inbox\n- [ ] First\n\n## Later\n- [ ] Second\n"
        let added = try XCTUnwrap(Parse.addTask(text, title: " Call\nthe lab ", due: "2026-11-12"))
        XCTAssertEqual(added, "# Tasks\n\n## Inbox\n- [ ] First\n- [ ] Call the lab 📅 2026-11-12\n\n## Later\n- [ ] Second\n")
        let read = try XCTUnwrap(Parse.tasks(added, cal).first { $0.title == "Call the lab" })
        XCTAssertEqual(read.due.map(cal.isoDay), "2026-11-12")
        XCTAssertEqual(Parse.addTask("# Tasks\n", title: "A", due: nil), "# Tasks\n\n## Inbox\n- [ ] A\n")
        XCTAssertEqual(Parse.addTask("", title: "A", due: nil), "# Tasks\n\n## Inbox\n- [ ] A\n")
        XCTAssertNil(Parse.addTask(text, title: " \n ", due: nil))
    }
}
