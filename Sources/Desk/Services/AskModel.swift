import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's language model on this Mac (macOS 26): offline, free, and nothing leaves the Mac. It only puts a free question into words the rules know.
/// It is given the question alone, never his data, and what it writes is read by `Ask` like anything typed.
enum AskModel {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    private static let rules = """
        You rewrite a question about a person's own records as one short line of English keywords. Never answer the question.
        First word: spent, received, earned, taught, trained, slept, balance, owed or deadlines. Then, only if the question names them: a kind of spending or a sport, and a time.
        "Did I burn a lot on dinners out in October?" -> spent restaurants october
        "How far behind are parents with my invoices?" -> owed
        Write the line and nothing else.
        """

    #if canImport(FoundationModels)
    /// A session with the rules already read; `Any` because older systems do not know the type.
    @MainActor private static var ready: Any?
    #endif

    /// Loads the model while the question is still being typed: the first one takes about eight seconds, later ones three.
    @MainActor static func warm() {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *), ready == nil, SystemLanguageModel.default.isAvailable else { return }
        let session = LanguageModelSession(instructions: rules)
        session.prewarm()
        ready = session
        #endif
    }

    @MainActor static func reword(_ question: String) async -> String? {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *), SystemLanguageModel.default.isAvailable else { return nil }
        // Each question starts afresh: what was asked before must not colour it.
        let session = ready as? LanguageModelSession ?? LanguageModelSession(instructions: rules)
        ready = nil
        let answer = try? await session.respond(to: String(question.prefix(200)), options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 20))
        return answer?.content.split(whereSeparator: \.isNewline).first.map(String.init)
        #else
        return nil
        #endif
    }
}
