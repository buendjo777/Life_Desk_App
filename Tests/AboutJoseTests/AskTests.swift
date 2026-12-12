import XCTest
@testable import AboutJose

/// "Ask the story": what reaches the screen and the vault, whatever the AI proposes. The AI itself is not called here.
@MainActor
final class AskTests: XCTestCase {
    private let facts = [Fact(chapter: .opening, text: "German: C1"), Fact(chapter: .icai, text: "Tools: MATLAB.")]
    private var temporary: URL!

    override func setUpWithError() throws {
        temporary = FileManager.default.temporaryDirectory.appendingPathComponent("ask-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: temporary)
    }

    func testTheFactsFitTheModel() throws {
        let facts = try Resources.loadStory().get().facts
        XCTAssertGreaterThan(facts.count, 25)
        XCTAssertEqual(Set(facts.map(\.label)).count, facts.count, "the AI tells the lines apart by their first words")
        for word in ["German: C1", "ECG", "deadbeat", "IB students", "Internship"] {
            XCTAssertTrue(facts.contains { $0.text.contains(word) }, word)
        }
        XCTAssertLessThan(facts.map(\.text.count).reduce(0, +), 7_000, "the AI reads them all at once")
    }

    func testOnlyTheStoryAndTheVisitorsWordsGetThrough() async {
        let facts = ["German: C1", "Tools: MATLAB.", "French: B2", "Four years as a tutor", "Cleaning real signals, with filters.", "Internship, from December 2026"]
            .map { Fact(chapter: .opening, text: $0) }
        /// What the AI lists, what it picks when asked, and what is left. ">" is found, "~" is close, "-" is missing.
        func check(_ question: String, _ needs: [String], picks: [String: Int] = [:], _ expected: [String], line: UInt = #line) async {
            var asked: [String] = []
            var steps: [Int] = []
            let answer = await Answer(needs: needs, question: question, facts: facts, name: "José Alberto",
                                      pick: { asked.append($0); return picks[$0].map { facts[$0] } }, progress: { steps.append($0.checks.count) })
            XCTAssertEqual(steps, Array(1...answer.checks.count), "each check is shown as soon as it is ready", line: line)
            XCTAssertEqual(answer.checks.map { "\($0.need) \($0.isClose ? "~" : ">") \($0.fact?.text ?? "-")" }, expected, line: line)
            XCTAssertTrue(Set(picks.keys).isSubset(of: asked), "the AI was not asked", line: line)
        }
        // Names are looked up, one by one, without the AI.
        await check("You speak French and know PLC.", ["speak  French", "PLC"], ["speak French > French: B2", "PLC > -"])
        await check("Does José speak Chinese?", ["José speak Chinese", "Chinese"], ["José speak Chinese > -"])
        await check("We use MATLAB and Python.", ["MATLAB and Python"], ["MATLAB > Tools: MATLAB.", "Python > -"])
        await check("We use Python or MATLAB.", ["Python or MATLAB"], ["Python or MATLAB > Tools: MATLAB."])
        // Close: the level, the number or the month is not the one in the story, or the words are not.
        await check("You have German B2, 5 years of teaching, and start in January 2027", ["German B2", "5 years of teaching", "start in January 2027"],
                    picks: ["5 years of teaching": 3, "start in January 2027": 5],
                    ["German B2 ~ German: C1", "5 years of teaching ~ Four years as a tutor", "start in January 2027 ~ Internship, from December 2026"])
        await check("4 years of industry experience", ["4 years of industry experience"], picks: ["4 years of industry experience": 3], ["4 years of industry experience ~ Four years as a tutor"])
        await check("four years of teaching, from December 2026", ["four years of teaching", "from December 2026"], picks: ["four years of teaching": 3],
                    ["four years of teaching > Four years as a tutor", "from December 2026 > Internship, from December 2026"])
        // In German every noun has a capital, so only words all in capitals are names.
        await check("Wir suchen einen Ingenieur mit Erfahrung in Signalverarbeitung, SPS und guten Deutschkenntnissen.", ["Signalverarbeitung", "SPS", "Deutschkenntnissen"],
                    picks: ["Signalverarbeitung": 4, "Deutschkenntnissen": 0],
                    ["Signalverarbeitung ~ Cleaning real signals, with filters.", "SPS > -", "Deutschkenntnissen ~ German: C1"])
        // Never asked for, asked twice, in the story without the AI's help, or empty.
        await check("Some real signals, please, and a licence", ["ten years at a bank", "real signals", "Signals", "a licence", "a licence", ""],
                    ["real signals > Cleaning real signals, with filters.", "a licence > -"])
    }

    func testNotesAreKeptOnlyInAVaultAndNothingInThemIsLive() throws {
        XCTAssertNil(Notebook(vault: temporary))
        try FileManager.default.createDirectory(at: temporary.appendingPathComponent("Career"), withIntermediateDirectories: true)
        let notebook = try XCTUnwrap(Notebook(vault: temporary))
        let question = "German? ```js\n![x](http://example.com/x.png)"
        let answer = Answer(checks: [.init(need: "German", fact: facts[0]), .init(need: "`code` here", fact: nil)])
        let note = try notebook.save(answer, question: question, at: Date(timeIntervalSince1970: 1_797_000_000))
        try notebook.save(answer, question: "Second German question", at: Date(timeIntervalSince1970: 1_797_000_060))
        let text = try String(contentsOf: note, encoding: .utf8)
        XCTAssertEqual(note.deletingLastPathComponent().path, temporary.appendingPathComponent("Career/Portfolio feedback").path)
        XCTAssertTrue(text.contains("````text\n\(question)\n````"))
        XCTAssertTrue(text.contains("- Found: `German`: German: C1"))
        XCTAssertTrue(text.contains("Second German question"))
        XCTAssertEqual(text.components(separatedBy: "# Portfolio feedback").count, 2, "one title a day")
    }

    func testAskingAnswersSavesAndFails() async throws {
        try FileManager.default.createDirectory(at: temporary.appendingPathComponent("Career"), withIntermediateDirectories: true)
        let answer = Answer(checks: [.init(need: "German", fact: facts[0])])
        let asking = Asking(notebook: Notebook(vault: temporary)) { _, _ in answer }
        asking.text = "  \n"
        XCTAssertFalse(asking.canSend)
        asking.text = "German?"
        await asking.send()
        XCTAssertEqual(asking.phase, .done)
        XCTAssertEqual(asking.answer, answer)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: temporary.appendingPathComponent("Career/Portfolio feedback").path).count, 1)
        let broken = Asking(text: "German?") { _, _ in throw CancellationError() }
        await broken.send()
        XCTAssertEqual(broken.phase, .failed)
        XCTAssertTrue(broken.canSend)
        // Tests and snapshots never get the real AI or the real vault.
        XCTAssertNil(Reader(story: try Resources.loadStory().get()).asking)
    }
}
