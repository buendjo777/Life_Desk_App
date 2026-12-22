import SwiftUI

/// Over the search results: the answer to a question about his data.
struct AnswerView: View {
    @Environment(\.theme) private var t
    let answer: Ask.Answer
    /// How the question was read, when the language model put it in other words.
    var readAs: String?

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp12) {
            HStack(alignment: .firstTextBaseline, spacing: t.sp10) {
                FigureText(parts: answer.value, style: \.bigFigure, unit: \.figureUnit, scale: 0.8).foregroundStyle(t.ink)
                Text(verbatim: answer.title).style(\.rowTitle, \.ink).lineLimit(2)
                Spacer(minLength: 0)
                Text(verbatim: answer.period).style(\.small, \.inkMuted).lineLimit(1)
            }
            if let note = answer.note { Text(verbatim: note).style(\.small, \.inkMuted) }
            if !answer.rows.isEmpty {
                VStack(spacing: t.sp6) {
                    ForEach(Array(answer.rows.enumerated()), id: \.offset) { _, row in
                        HStack {
                            Text(verbatim: row.title).style(\.small, \.ink).lineLimit(1)
                            Spacer(minLength: t.sp12)
                            Text(verbatim: row.value).style(\.smallStrong, \.ink)
                        }
                    }
                }
            }
            if let readAs { Text(verbatim: "Read as: \(readAs)").style(\.small, \.inkMuted) }
        }
        .padding(.bottom, t.sp12)
        .block()
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
