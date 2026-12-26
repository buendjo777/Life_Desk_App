import XCTest
@testable import Desk

/// Messages to parents: what an edit teaches, and what it must not. All names are invented.
final class MessageTests: XCTestCase {
    private let template = """
    Hi {parent}! I hope you and your family are doing well. I'm writing to send you a quick summary of my classes with {student} over the month of {month}: {lessons} lessons ({hours} h), {amount} € in total.

    Payment: {method}

    I'm looking forward to keeping it up!

    Kind regards, Jose
    """
    private let values = MessageTemplate.Values(parent: "", student: "Nora", months: ["November", "noviembre"], lessons: 4, hours: 4.5, amount: 225, method: "bank transfer")

    private func learn(_ change: (inout String) -> Void, _ v: MessageTemplate.Values? = nil) -> MessageTemplate.Learned {
        var text = MessageTemplate.fill(template, v ?? values)
        change(&text)
        return MessageTemplate.learn(text, from: template, v ?? values)
    }

    func testAnUntouchedMessageTeachesNothing() {
        for lessons in [1, 4] {
            var v = values
            v.lessons = lessons
            v.hours = Double(lessons)
            for parent in ["", "Marta", "Marta and Luis"] {
                v.parent = parent
                XCTAssertEqual(learn({ _ in }, v), .init(template: template), "\(lessons) \(parent)")
            }
        }
    }

    func testNewWordingIsKeptWithTheFiguresPutBack() {
        let learned = learn {
            $0 = $0.replacingOccurrences(of: "I'm writing to send you a quick summary of my classes with Nora over the month of November: 4 lessons (4.5 h), 225 € in total.",
                                         with: "Here is Nora's November: 4 lessons, 4.5 hours, 225€.")
            $0 = $0.replacingOccurrences(of: "I'm looking forward to keeping it up!\n\n", with: "")
        }
        XCTAssertEqual(learned.template, "Hi {parent}! I hope you and your family are doing well. Here is {student}'s {month}: {lessons} lessons, {hours} hours, {amount}€.\n\nPayment: {method}\n\nKind regards, Jose")
        XCTAssertEqual(learned.leftOut, [])
        XCTAssertNil(learned.parent)
        // And it reads well for a student with one lesson.
        let one = MessageTemplate.Values(parent: "Ana", student: "Bruno", months: ["December"], lessons: 1, hours: 1, amount: 50, method: "cash")
        XCTAssertTrue(MessageTemplate.fill(learned.template, one).contains("Hi Ana! I hope you and your family are doing well. Here is Bruno's December: 1 lesson, 1 hour, 50€."))
    }

    func testOnlyWhatIsTrueThisTimeStaysOut() {
        for remark in ["Sorry about Tuesday.", "The next class is on 12 January.", "Happy holidays!", "From January the price goes up.",
                       "DECEMBER:", "We only had one lesson.", "Solo tuvimos una clase."] {
            let learned = learn { $0 = $0.replacingOccurrences(of: "\n\nPayment", with: " \(remark)\n\nPayment") }
            XCTAssertEqual(learned.template, template, remark)
            XCTAssertEqual(learned.leftOut, [remark])
        }
        // The template is that family's own: what he writes about them stays, and so do his account, phone and links.
        for remark in ["She works very hard.", "Say hi to Bruno.", "IBAN: ES00 0000 0000 0000 0000 0000", "IBAN: CH00 0000 0000 0000 0000 0", "Bizum: 600 000 000", "Pay at https://pay.example/jose1"] {
            let learned = learn { $0 = $0.replacingOccurrences(of: "\n\nPayment", with: " \(remark)\n\nPayment") }
            XCTAssertEqual(learned.template, template.replacingOccurrences(of: "\n\nPayment", with: " \(remark)\n\nPayment"))
            XCTAssertEqual(learned.leftOut, [])
        }
        // A figure Jose corrects by hand: the sentence comes back as it was.
        let corrected = learn { $0 = $0.replacingOccurrences(of: "225 €", with: "200 €") }
        XCTAssertEqual(corrected.template, template)
        XCTAssertEqual(corrected.leftOut.count, 1)
    }

    // MARK: Two months in one

    private func two(_ first: (Int, Double), _ second: (Int, Double)) -> MessageTemplate.Values {
        .init(parent: "Marta", student: "Nora", months: ["November and December", "noviembre y diciembre"], lessons: first.0 + second.0, hours: Double(first.0 + second.0),
              amount: first.1 + second.1, method: "cash",
              parts: [.init(months: ["November", "noviembre"], lessons: first.0, hours: Double(first.0), amount: first.1),
                      .init(months: ["December", "diciembre"], lessons: second.0, hours: Double(second.0), amount: second.1)])
    }

    func testTheFirstMessageAboutTwoMonths() {
        let start = MessageTemplate.spread(template, over: 2)
        XCTAssertTrue(MessageTemplate.fill(start, two((1, 50), (3, 150))).contains("""
        over the months of November and December: 4 lessons (4 h), 200 € in total.

        NOVEMBER: 1 lesson (1 h), 50 €
        DECEMBER: 3 lessons (3 h), 150 €

        Payment: cash
        """))
        // A family whose message has a line for the month, or a total at the foot.
        XCTAssertEqual(MessageTemplate.spread("Hi!\n{MONTH}: {amount}€\nTOTAL: {amount}€", over: 2), "Hi!\n{MONTH1}: {amount1}€\n{MONTH2}: {amount2}€\nTOTAL: {amount}€")
        XCTAssertEqual(MessageTemplate.spread("Hola, {lessons} clases.\n\nTotal: {amount} €", over: 2),
                       "Hola, {lessons} clases.\n\n{MONTH1}: {lessons1} clases, {amount1} €\n{MONTH2}: {lessons2} clases, {amount2} €\n\nTotal: {amount} €")
    }

    func testHisWordingForTwoMonthsIsKept() {
        let start = MessageTemplate.spread(template, over: 2)
        // His own layout. The second pair has two months that read the same, which must not be mixed up.
        for (values, months) in [(two((1, 50), (3, 150)), ["1 lesson, 50€", "3 lessons, 150€"]), (two((1, 50), (1, 50)), ["1 lesson, 50€", "1 lesson, 50€"])] {
            let typed = "Hi Marta! This is for November and December.\n\nNOVEMBER:\n\(months[0])\n\nDECEMBER:\n\(months[1])\n\nTOTAL: \(Parse.number(values.amount))€\n\nSorry about Tuesday.\n\nKind regards, Jose"
            let learned = MessageTemplate.learn(typed, from: start, values)
            XCTAssertEqual(learned.leftOut, ["Sorry about Tuesday."])
            XCTAssertEqual(learned.template, "Hi {parent}! This is for {month}.\n\n{MONTH1}:\n{lessons1} lessons, {amount1}€\n\n{MONTH2}:\n{lessons2} lessons, {amount2}€\n\nTOTAL: {amount}€\n\nKind regards, Jose")
            // Copied again with nothing changed, and with one line changed.
            let again = MessageTemplate.fill(learned.template, values)
            XCTAssertEqual(MessageTemplate.learn(again, from: learned.template, values), .init(template: learned.template))
            let closed = MessageTemplate.learn(again + ", and thank you", from: learned.template, values)
            XCTAssertEqual(closed.template, learned.template + ", and thank you")
        }
        // All in one sentence, with the figures before their month or after it.
        for last in [(3, 150.0), (1, 50.0)] {
            let values = two((1, 50), last), sum = Parse.number(values.amount)
            XCTAssertEqual(MessageTemplate.learn("1 lesson in November and \(last.0) in December, \(sum) €.", from: "x", values).template,
                           "{lessons1} lessons in {month1} and {lessons2} in {month2}, {amount} €.")
            XCTAssertEqual(MessageTemplate.learn("\(sum) € for November (1 h) and December (\(last.0) h).", from: "x", values).template,
                           "{amount} € for {month1} ({hours1} h) and {month2} ({hours2} h).")
        }
    }

    func testANameInTheGreetingBelongsToThatParent() {
        let hello = learn { $0 = $0.replacingOccurrences(of: "Hi!", with: "Hello Marta and Luis,") }
        XCTAssertEqual(hello.parent, "Marta and Luis")
        XCTAssertTrue(hello.template.hasPrefix("Hello {parent}, I hope"), hello.template)
        var known = values
        known.parent = "Marta"
        let gone = learn({ $0 = $0.replacingOccurrences(of: "Hi Marta!", with: "Hey!") }, known)
        XCTAssertNil(gone.parent)
        XCTAssertTrue(gone.template.hasPrefix("Hey {parent}!"), gone.template)
        // The name sits inside a longer sentence, and nobody is on file yet.
        let spanish = "Hola {parent}, te paso el resumen de {month}: {lessons} clases con {student}."
        let reworded = MessageTemplate.learn("Hola, aquí tienes el resumen de noviembre: 4 clases con Nora.", from: spanish, values)
        XCTAssertEqual(reworded, .init(template: "Hola {parent}, aquí tienes el resumen de {month}: {lessons} clases con {student}."))
    }

    /// The whole way round in Live: copy an edited message, and that student's next draft uses the new wording. Nobody else's does.
    @MainActor
    func testEachStudentKeepsTheirOwnWordingOnDisk() throws {
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("desk-messages-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: vault) }
        try FileManager.default.copyItem(at: DemoVault.url, to: vault)
        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        let store = Store(prefs: prefs, calendar: FakeCalendar())
        let first = Payment(month: "2026-10", initials: "AB", lessons: 3, hours: 3, amount: 90)
        let second = Payment(month: "2026-10", initials: "EM", lessons: 2, hours: 2, amount: 80)
        let general = try Data(contentsOf: vault.appendingPathComponent(VaultData.templateFile))
        let before = try XCTUnwrap(store.d.tutoringMessage(for: second, reminder: false))
        let draft = try XCTUnwrap(store.d.tutoringMessage(for: first, reminder: false))
        XCTAssertEqual(store.learnMessage(draft, payment: first, reminder: false), [])
        XCTAssertNil(store.data.tutoring.ownTemplates["tutoring/messages/AB.md"], "nothing changed, nothing to keep")
        let edited = draft.replacingOccurrences(of: "¡Gracias!", with: "¡Un abrazo! Perdona lo del martes.")
        XCTAssertEqual(store.learnMessage(edited, payment: first, reminder: false), ["Perdona lo del martes."])
        XCTAssertNil(store.banner)
        let next = try XCTUnwrap(store.d.tutoringMessage(for: Payment(month: "2026-11", initials: "AB", lessons: 1, hours: 1, amount: 25), reminder: false))
        XCTAssertTrue(next.contains("noviembre: 1 clase (1 h)") && next.hasSuffix("¡Un abrazo!"), next)
        XCTAssertEqual(store.d.tutoringMessage(for: second, reminder: false), before)
        XCTAssertEqual(try Data(contentsOf: vault.appendingPathComponent(VaultData.templateFile)), general, "the general message is only a start")
        // The reminder has a wording of its own.
        XCTAssertFalse(try XCTUnwrap(store.d.tutoringMessage(for: first, reminder: true)).contains("abrazo"))

        // Another language: that family's own, with the month in it.
        let english = "Hi Claire! Here is the summary of Emma's classes in October: 2 lessons, 80 € in total. Thank you very much, and have a lovely day!"
        _ = store.learnMessage(english, payment: second, reminder: false)
        XCTAssertEqual(store.d.tutoringMessage(for: second, reminder: false), english)
        XCTAssertTrue(FileManager.default.fileExists(atPath: vault.appendingPathComponent("tutoring/messages/EM.md").path))
    }

    /// The demo's day: 11 November. October is unpaid for one family, and November has lessons for all four.
    @MainActor
    func testThisMonthGoesOutEarlyAndWithTheOneBefore() throws {
        let store = Store()
        XCTAssertEqual(store.d.thisMonthSoFar.map(\.id), ["2026-11-AB", "2026-11-CD", "2026-11-EM", "2026-11-LR"])
        let (owed, toCome) = (store.d.owedAmount, store.d.toComeThisYear)
        let november = try XCTUnwrap(store.d.payment("2026-11-EM"))
        XCTAssertEqual(store.d.invoices(for: november, merged: false), [november])
        let both = store.d.invoices(for: november, merged: true)
        XCTAssertEqual(both.map(\.id), ["2026-10-EM", "2026-11-EM"])
        let text = try XCTUnwrap(store.d.tutoringMessage(for: november, reminder: false, merged: true))
        XCTAssertTrue(text.contains("octubre y noviembre: 12 clases (18 h)") && text.contains("540 €") && text.contains("OCTUBRE: 9 clases (13.5 h), 405 €"), text)
        // From the reminder, it is the reminder's own text.
        XCTAssertTrue(try XCTUnwrap(store.d.tutoringMessage(for: both[0], reminder: true, merged: true)).contains("recordatorio amable del pago de octubre y noviembre: 540 €"))
        _ = store.learnMessage(text.replacingOccurrences(of: "¡Gracias!", with: "¡Mil gracias!"), payment: november, reminder: false, merged: true)
        XCTAssertTrue(try XCTUnwrap(store.d.tutoringMessage(for: november, reminder: false, merged: true)).contains("¡Mil gracias!"))
        XCTAssertFalse(try XCTUnwrap(store.d.tutoringMessage(for: november, reminder: false)).contains("¡Mil gracias!"))
        XCTAssertEqual(Array(store.data.tutoring.ownTemplates.keys), ["tutoring/messages/EM-2-months.md"])

        // Mark sent: November is asked for from today, October keeps the day it was sent. The sums count it once.
        let october = both[0].sent
        store.markSent(both)
        XCTAssertNil(store.banner)
        XCTAssertEqual(store.d.payment("2026-10-EM")?.sent, october)
        XCTAssertEqual(store.d.payment("2026-11-EM")?.sent, store.d.today)
        XCTAssertEqual(store.d.thisMonthSoFar.map(\.initials), ["AB", "CD", "LR"])
        XCTAssertEqual(store.d.owedAmount, owed + 135)
        XCTAssertEqual(store.d.toComeThisYear, toCome)

        // One more lesson, already after the message: an invoice of its own, now and once the month is over.
        var data = store.data
        let row = try XCTUnwrap(data.tutoring.lessons.firstIndex { $0.month == "2026-11" && $0.initials == "EM" })
        (data.tutoring.lessons[row].lessons, data.tutoring.lessons[row].hours, data.tutoring.lessons[row].amount) = (4, 6, 180)
        for now in [store.d.now, store.d.cal.add(days: 30, to: store.d.now)] {
            let d = Derived(data: data, now: now), rest = try XCTUnwrap(d.payment("2026-11-EM-2"))
            XCTAssertEqual([Double(rest.lessons), rest.hours, rest.amount], [1, 1.5, 45])
            XCTAssertEqual((now == store.d.now ? d.thisMonthSoFar : d.monthEnd).filter { $0.initials == "EM" }, [rest])
            // Asked for together with the first, it is still one month.
            XCTAssertTrue(try XCTUnwrap(d.tutoringMessage(for: rest, reminder: false, merged: true)).contains("NOVIEMBRE: 4 clases (6 h), 180 €"))
        }
        let sent = store.d.today, first = Payment(month: "2026-11", initials: "EM", lessons: 3, hours: 4.5, amount: 135, sent: sent)
        let file = [first, Payment(month: "2026-11", initials: "EM", lessons: 1, hours: 1.5, amount: 45, sent: sent, part: 2)].reduce("") { Parse.upsertPayment($1, in: $0, store.d.cal) }
        XCTAssertEqual(Parse.payments(file, store.d.cal).map(\.id), ["2026-11-EM", "2026-11-EM-2"])
        // Paid: only that row changes.
        var paid = first
        paid.paid = sent
        XCTAssertEqual(Parse.payments(Parse.upsertPayment(paid, in: file, store.d.cal), store.d.cal).map(\.status), [.paid, .sent])
    }

    func testAMethodAndAMonthAreRecognisedInAnyCase() {
        var v = values
        v.method = "Bizum"
        // One family's way of paying never becomes part of everybody's message.
        let method = learn({ $0 += "\n\nYou can send me a bizum whenever you like." }, v)
        XCTAssertFalse(method.template.lowercased().contains("bizum"))
        let month = learn({ $0 += "\n\nNoviembre has gone well." }, v)
        XCTAssertFalse(month.template.contains("Noviembre"))
        // A month Desk has no figure for belongs to this message only.
        for word in ["Dezember", "décembre", "Diciembre"] {
            XCTAssertFalse(learn({ $0 += "\n\nSee you in \(word)." }, v).template.contains(word), word)
        }
    }
}
