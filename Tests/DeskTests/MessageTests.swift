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
        return MessageTemplate.learn(text, from: template, v ?? values, others: ["Bruno"])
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

    func testRemarksAboutOneStudentStayInThatMessage() {
        for remark in ["She did great in algebra.", "Sorry about Tuesday.", "The next class is on 12 January.", "Happy holidays!", "Say hi to Bruno.", "From January the price goes up."] {
            let learned = learn { $0 = $0.replacingOccurrences(of: "\n\nPayment", with: " \(remark)\n\nPayment") }
            XCTAssertEqual(learned.template, template, remark)
            XCTAssertEqual(learned.leftOut, [remark])
        }
        // A figure Jose corrects by hand: the sentence comes back as it was.
        let corrected = learn { $0 = $0.replacingOccurrences(of: "225 €", with: "200 €") }
        XCTAssertEqual(corrected.template, template)
        XCTAssertEqual(corrected.leftOut.count, 1)
        // Bank details typed over the method are not handed to every family.
        XCTAssertEqual(learn { $0 = $0.replacingOccurrences(of: "bank transfer", with: "bank transfer to ES00 0000") }.template, template)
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

    /// The whole way round in Live: copy an edited message, and the next student's draft uses the new wording.
    @MainActor
    func testCopyingChangesTheNextDraftsOnDisk() async throws {
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("desk-messages-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: vault) }
        try FileManager.default.copyItem(at: DemoVault.url, to: vault)
        let prefs = Preferences(defaults: nil)
        prefs.vaultPath = vault.path
        prefs.wantsLive = true
        let store = Store(prefs: prefs, calendar: FakeCalendar())
        let first = Payment(month: "2026-10", initials: "AB", lessons: 3, hours: 3, amount: 90)
        let second = Payment(month: "2026-10", initials: "EM", lessons: 2, hours: 2, amount: 80)
        let draft = try XCTUnwrap(store.d.tutoringMessage(for: first, reminder: false))
        let edited = draft.replacingOccurrences(of: "¡Gracias!", with: "¡Un abrazo! Perdona lo del martes.")
        XCTAssertEqual(store.learnMessage(edited, payment: first, reminder: false), ["Perdona lo del martes."])
        XCTAssertNil(store.banner)
        let next = try XCTUnwrap(store.d.tutoringMessage(for: second, reminder: false))
        XCTAssertTrue(next.hasSuffix("¡Un abrazo!"), next)
        XCTAssertTrue(next.contains("Claire") && next.contains("2 clases"), next)
        XCTAssertFalse(next.contains("martes"))
        let saved = try String(contentsOf: vault.appendingPathComponent(VaultData.templateFile), encoding: .utf8)
        XCTAssertTrue(saved.contains("{parent}") && saved.contains("{amount}") && saved.hasSuffix("¡Un abrazo!\n"), saved)

        // Another language: that family's own template, with the month in it, and nobody else's.
        let english = "Hi Claire! Here is the summary of Emma's classes in October: 2 lessons, 80 € in total. Thank you very much, and have a lovely day!"
        _ = store.learnMessage(english, payment: second, reminder: false)
        XCTAssertEqual(store.d.tutoringMessage(for: second, reminder: false), english)
        XCTAssertTrue(try XCTUnwrap(store.d.tutoringMessage(for: first, reminder: false)).hasPrefix("Hola Marta"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: vault.appendingPathComponent("tutoring/messages/EM.md").path))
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
