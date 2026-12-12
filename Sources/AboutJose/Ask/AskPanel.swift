import SwiftUI
import DeskKit

/// What the visitor typed, and how far the answer is.
@MainActor
@Observable
final class Asking {
    enum Phase {
        case idle, reading, done, failed
    }

    /// Answers a question, and hands over the answer so far each time it grows.
    typealias Advise = (String, @escaping @MainActor (Answer) -> Void) async throws -> Answer

    var text = ""
    private(set) var phase: Phase
    private(set) var answer: Answer?
    @ObservationIgnored let notebook: Notebook?
    @ObservationIgnored private let advise: Advise

    init(text: String = "", answer: Answer? = nil, notebook: Notebook? = nil, advise: @escaping Advise) {
        self.text = text
        self.answer = answer
        phase = answer == nil ? .idle : .done
        self.notebook = notebook
        self.advise = advise
    }

    var canSend: Bool { phase != .reading && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func send() async {
        guard canSend else { return }
        let question = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Advisor.limit))
        answer = nil
        phase = .reading
        do {
            let whole = try await advise(question) { self.answer = $0 }
            answer = whole
            phase = .done
            // A note that cannot be written never spoils the answer on screen.
            _ = try? notebook?.save(whole, question: question)
        } catch {
            phase = .failed
        }
    }
}

extension Theme {
    var askWidth: CGFloat { 780 }
    var askInput: CGFloat { 124 }
    var askAnswer: CGFloat { 330 }
}

/// "Ask the story": a job ad or a question goes in; the lines of the story that answer it come out, and what is missing.
struct AskPanel: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @FocusState private var typing: Bool
    @Bindable var asking: Asking

    var body: some View {
        let words = reader.story.ask
        ZStack {
            t.canvas.opacity(0.72)
                .contentShape(Rectangle())
                .onTapGesture { reader.askOpen = false }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: t.sp16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: t.sp4) {
                        Text(verbatim: words.title).style(\.title, \.ink)
                        Text(verbatim: words.note).style(\.small, \.inkMuted)
                        // Said before anything is typed, and only where it is true.
                        if asking.notebook != nil { Text(verbatim: words.saved).style(\.small, \.inkMuted) }
                    }
                    Spacer(minLength: t.sp16)
                    IconButton(symbol: "xmark", label: words.close) { reader.askOpen = false }
                }
                input(words)
                HStack(spacing: t.sp12) {
                    Button(asking.phase == .reading ? words.reading : words.send) { Task { await asking.send() } }
                        .buttonStyle(.deskPrimary)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!asking.canSend)
                    if asking.text.count > Advisor.limit { Text(verbatim: words.long).style(\.small, \.inkMuted) }
                }
                if let answer = asking.answer, !answer.checks.isEmpty {
                    result(answer, words)
                } else if asking.phase == .done {
                    Text(verbatim: words.nothing).style(\.body, \.ink)
                }
                if asking.phase == .failed { Text(verbatim: words.failed).style(\.body, \.ink) }
            }
            .padding(t.sp24)
            .frame(width: t.askWidth)
            .glass(radius: t.radiusPanel, fill: t.raised, lifts: false, liquid: false)
            // Solid behind the glass: the page must not show through the answer.
            .background(t.canvas, in: RoundedRectangle(cornerRadius: t.radiusPanel))
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onExitCommand { reader.askOpen = false }
        .onAppear { typing = true }
    }

    private func input(_ words: Story.Ask) -> some View {
        ZStack(alignment: .topLeading) {
            if asking.text.isEmpty {
                Text(verbatim: words.prompt).style(\.body, \.inkMuted).padding(.leading, t.sp4).allowsHitTesting(false).accessibilityHidden(true)
            }
            if reader.isSnapshot {
                // A text editor cannot be drawn offscreen.
                Text(verbatim: asking.text).style(\.body, \.ink).padding(.leading, t.sp4)
            } else {
                TextEditor(text: $asking.text)
                    .font(.system(size: t.body.size))
                    .foregroundStyle(t.ink)
                    .scrollContentBackground(.hidden)
                    .focused($typing)
                    .accessibilityLabel(Text(verbatim: words.prompt))
            }
        }
        .padding(t.sp12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: t.askInput, alignment: .topLeading)
        .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusRow))
        .overlay(RoundedRectangle(cornerRadius: t.radiusRow).strokeBorder(typing ? t.focus : t.line, lineWidth: t.hairline))
    }

    private func result(_ answer: Answer, _ words: Story.Ask) -> some View {
        let rows = VStack(alignment: .leading, spacing: t.sp12) {
            ForEach(Array(answer.checks.enumerated()), id: \.offset) { _, check in row(check, words) }
        }
        return VStack(alignment: .leading, spacing: t.sp12) {
            Text(verbatim: "\(answer.found) \(words.found) · \(answer.close) \(words.near) · \(answer.missing) \(words.absent)").style(\.cardTitle, \.focus)
            if reader.isSnapshot {
                rows
            } else {
                ScrollView { rows.frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(maxHeight: t.askAnswer)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What they asked for, then José's own line, which opens its chapter.
    private func row(_ check: Answer.Check, _ words: Story.Ask) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: t.sp10) {
            Image(systemName: check.fact == nil ? "minus.circle" : check.isClose ? "circle.lefthalf.filled" : "checkmark.circle.fill")
                .foregroundStyle(check.fact == nil ? t.inkMuted : t.focus)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: t.sp4) {
                Text(verbatim: check.need).style(\.bodyStrong, \.ink)
                if check.isClose { Text(verbatim: words.closest).style(\.small, \.ink) }
                if let fact = check.fact {
                    Button {
                        reader.askOpen = false
                        reader.chapter = fact.chapter
                    } label: {
                        Text(verbatim: "\(fact.text) · \(reader.story.rail(fact.chapter))").style(\.small, \.inkMuted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(verbatim: words.missing).style(\.small, \.inkMuted)
                }
            }
        }
    }
}
