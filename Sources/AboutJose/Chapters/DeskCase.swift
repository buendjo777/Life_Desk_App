import SwiftUI
import DeskKit

/// 04: Desk as a case study: what it is, a demo of it that plays by itself, and how the pieces fit.
struct DeskChapter: View {
    @Environment(\.theme) private var t
    let desk: Story.DeskCase

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp16) {
            ChapterHeader(headline: desk.headline).reveal(0)
            HStack(alignment: .top, spacing: t.sp24) {
                VStack(alignment: .leading, spacing: t.sp16) {
                    Text(verbatim: desk.summary).style(\.body, \.ink).lineSpacing(t.sp4).fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: t.sp24) {
                        ForEach(desk.figures, id: \.self) { figure in
                            Figure(figure.value, unit: figure.spacedUnit, caption: figure.caption, captionStyle: \.note)
                        }
                    }
                    .foregroundStyle(t.ink)
                    Spacer(minLength: 0)
                    Text(verbatim: desk.platformNote).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
                    if let url = Web.url(desk.repoUrl) {
                        Button(desk.repoLabel) { Web.open(url) }.buttonStyle(.deskSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .reveal(1)
                DeskStage(desk: desk).reveal(2)
            }
            .fixedSize(horizontal: false, vertical: true)
            HowItWorks(desk: desk).reveal(3)
        }
    }
}
