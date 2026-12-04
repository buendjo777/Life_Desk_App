import SwiftUI
import DeskKit

/// 03: Desk as a case study: what it does, its screens, and how the pieces fit.
struct DeskChapter: View {
    @Environment(\.theme) private var t
    @Environment(\.colorScheme) private var scheme
    @State private var screen: String?
    let desk: Story.DeskCase

    var body: some View {
        let shown = screen ?? desk.screens.first?.file ?? ""
        VStack(alignment: .leading, spacing: t.sp16) {
            ChapterHeader(chapter: .desk, headline: desk.headline).reveal(0)
            HStack(alignment: .top, spacing: t.sp24) {
                VStack(alignment: .leading, spacing: t.sp16) {
                    Text(verbatim: desk.summary).style(\.body, \.ink).lineSpacing(t.sp4).fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: t.sp24) {
                        ForEach(desk.figures, id: \.self) { figure in
                            Figure(figure.value, unit: figure.spacedUnit, caption: figure.caption)
                        }
                    }
                    .foregroundStyle(t.ink)
                    Spacer(minLength: 0)
                    Text(verbatim: desk.platformNote).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
                    if let url = Web.url(desk.repoUrl) {
                        Button(desk.repoLabel) { Web.open(url) }.buttonStyle(.deskPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .reveal(1)
                VStack(alignment: .leading, spacing: t.sp8) {
                    HStack(spacing: t.sp12) {
                        CountedTabs(items: desk.screens.map { .init(id: $0.file, title: $0.label) },
                                    selection: Binding(get: { shown }, set: { screen = $0 }))
                        Spacer(minLength: 0)
                    }
                    DeskScreen(url: Resources.screen(shown, dark: scheme == .dark), other: Resources.screen(shown, dark: scheme != .dark))
                        .frame(width: t.screenHeight * t.screenAspect, height: t.screenHeight)
                    Text(verbatim: "\(desk.screensNote) \(desk.lensNote)").style(\.caption, \.inkMuted)
                }
                .reveal(2)
            }
            .fixedSize(horizontal: false, vertical: true)
            architecture.reveal(3)
        }
    }

    private var architecture: some View {
        VStack(alignment: .leading, spacing: t.sp10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: desk.architectureTitle).style(\.label, \.focus)
                Spacer()
                Text(verbatim: desk.architectureNote).style(\.small, \.inkMuted)
            }
            HStack(spacing: t.sp8) {
                ForEach(Array(desk.architecture.enumerated()), id: \.offset) { index, box in
                    if index > 0 {
                        Image(systemName: "arrow.right").font(.system(size: t.symbol, weight: .bold)).foregroundStyle(t.inkMuted)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: t.sp4) {
                        Text(verbatim: box.title).style(\.bodyStrong, \.ink)
                        Text(verbatim: box.detail).style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(t.sp12)
                    .frame(maxWidth: .infinity, minHeight: t.sp32 + t.sp32, maxHeight: .infinity, alignment: .topLeading)
                    .glass(radius: t.radiusRow, fill: t.raised, liquid: false)
                    .accessibilityElement(children: .combine)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(t.sp16)
        .glass(lifts: false, liquid: false)
    }
}

/// One Desk snapshot in a glass frame. The pictures come from `design/screenshots/`, drawn from the demo vault.
private struct DeskScreen: View {
    @Environment(\.theme) private var t
    let url: URL
    /// The same screen in the other appearance, shown through a lens under the pointer.
    let other: URL
    @State private var lens: CGPoint?

    var body: some View {
        Group {
            if let image = ImageCache.shared.image(url) {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .overlay {
                        if let lens, let image = ImageCache.shared.image(other) {
                            Image(nsImage: image).resizable().interpolation(.high)
                                .mask { Circle().frame(width: t.lens, height: t.lens).position(lens) }
                                .overlay { Circle().strokeBorder(t.glassEdge, lineWidth: t.hairline).frame(width: t.lens, height: t.lens).position(lens) }
                        }
                    }
                    .onContinuousHover(coordinateSpace: .local) { phase in
                        switch phase {
                        case .active(let point): lens = point
                        case .ended: lens = nil
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: t.radiusNav))
                    .accessibilityLabel(Text(verbatim: "A screenshot of Desk"))
            } else {
                EmptyState(line: "This screenshot is missing.", hint: url.lastPathComponent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(t.sp4)
        .glass(radius: t.radiusRow, lifts: false, liquid: false)
        .id(url)
        .transition(.opacity)
        .deskAnimation(url)
    }
}
