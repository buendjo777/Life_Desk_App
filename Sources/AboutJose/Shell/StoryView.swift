import SwiftUI
import DeskKit

/// The window: the backdrop, the scenes one under another, the chapter rail on the left and the look controls on the right.
struct StoryView: View {
    @Environment(Reader.self) private var reader
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var keysFocused: Bool
    /// The launch sequence's dark cover, there from the first frame. It goes when the word leaves: from then on the page inside does the fading.
    @State private var introDark = true
    @State private var trail = PointerTrail()

    var body: some View {
        let t = Theme(scheme: scheme, palette: reader.palette, solid: reduceTransparency || contrast == .increased)
        ZStack {
            Stage(size: t.stageSize) {
            ZStack {
                if reader.isSnapshot {
                    // Scroll views cannot be drawn offscreen: a snapshot is the one scene.
                    ChapterScene(chapter: reader.chapter)
                } else {
                    Pager()
                }
                ChapterRail()
                    .padding(.leading, t.storyInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                if !reader.isLast && !reader.deskOpen {
                    ScrollHint()
                        .padding(.bottom, t.sp16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                DeskInside(grown: reader.deskOpen ? 1 : 0)
                    .animation(still ? nil : .spring(response: t.insideSpring, dampingFraction: t.liftDamping), value: reader.deskOpen)
                LookControls()
                    .padding(.top, t.sp16)
                    .padding(.trailing, t.storyInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                if reader.askOpen, let asking = reader.asking {
                    AskPanel(asking: asking).transition(.opacity)
                }
            }
            .animation(still ? nil : .easeOut(duration: t.entrance), value: reader.askOpen)
            }
            if !still { MouseTrail(trail: trail) }
            if reader.intro && !still {
                ZStack {
                    if introDark { IntroScene.night }
                    IntroScene(intro: reader.story.intro, picture: reader.story.thesis.transform.images.first,
                               title: { firstWord(of: reader.story.name, in: reader.title, t.hero) }, reveal: revealAfterIntro, done: endIntro)
                }
                .transition(.opacity)
                .task {
                    // Whatever happens inside it, the story comes back.
                    try? await Task.sleep(for: .seconds(9))
                    endIntro()
                }
            }
        }
        .background { StoryBackdrop() }
        .background(t.canvas)
        .ignoresSafeArea()
        .environment(\.theme, t)
        .environment(\.motionOn, !reader.isSnapshot)
        .environment(\.offscreen, reader.isSnapshot)
        .environment(\.liquidGlass, true)
        .preferredColorScheme(reader.isSnapshot ? nil : reader.appearance.scheme)
        .focusable()
        .focusEffectDisabled()
        .focused($keysFocused)
        .onAppear {
            keysFocused = true
            if still { reader.intro = false }
            if !reader.intro { reader.started = true }
        }
        // Read in the window's space: the trail turns it into its own, so the ribbon starts at the arrow's tip whatever sits above it.
        .onContinuousHover(coordinateSpace: .global) { phase in
            if !still, case .active(let point) = phase { trail.move(to: point) }
        }
        .onKeyPress(keys: [.downArrow, .pageDown, .space]) { _ in turn(1) }
        .onKeyPress(keys: [.upArrow, .pageUp]) { _ in turn(-1) }
        // Sideways: the next chapter, or the next project while the ICAI carousel is on screen.
        .onKeyPress(keys: [.rightArrow]) { _ in side(1) }
        .onKeyPress(keys: [.leftArrow]) { _ in side(-1) }
        .onKeyPress(.return) {
            guard !reader.askOpen else { return .ignored }
            switch reader.chapter {
            case .icai: reader.projectOpen.toggle()
            case .desk: if reader.deskOpen { reader.deskOpen = false } else { reader.openDesk() }
            default: return .ignored
            }
            return .handled
        }
        .onKeyPress(.escape) {
            if reader.askOpen {
                reader.askOpen = false
                return .handled
            }
            guard reader.projectOpen || reader.deskOpen else { return .ignored }
            reader.projectOpen = false
            reader.deskOpen = false
            return .handled
        }
        // The keys go back to the story when the panel closes.
        .onChange(of: reader.askOpen) { _, open in if !open { keysFocused = true } }
        .animation(reduceMotion ? nil : .easeInOut(duration: t.pageTurn), value: reader.chapter)
    }

    /// Nothing moves: a snapshot, or Reduce Motion.
    private var still: Bool { reduceMotion || reader.isSnapshot }

    /// The word is leaving: the Opening plays its entrance under it.
    private func revealAfterIntro() {
        introDark = false
        reader.started = true
    }

    private func endIntro() {
        guard reader.intro else { return }
        reader.started = true
        withAnimation(.easeOut(duration: 0.25)) { reader.intro = false }
        keysFocused = true
    }

    /// The part of a line's frame its first word takes.
    private func firstWord(of line: String, in frame: CGRect, _ style: TextStyle) -> CGRect {
        let font = NSFont.systemFont(ofSize: style.size, weight: .semibold)
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font, .kern: style.tracking]).width }
        let word = line.split(separator: " ").first.map(String.init) ?? line
        return CGRect(x: frame.minX, y: frame.minY, width: frame.width * width(word) / max(width(line), 1), height: frame.height)
    }

    private func side(_ by: Int) -> KeyPress.Result {
        guard !reader.askOpen else { return .ignored }
        guard reader.chapter == .icai else { return turn(by) }
        if !reader.projectOpen { reader.turnProject(by) }
        return .handled
    }

    /// The next chapter or, inside Desk, the next of its tabs.
    private func turn(_ by: Int) -> KeyPress.Result {
        // While a question is being typed, space and the arrows belong to the text.
        guard !reader.askOpen else { return .ignored }
        if reader.deskOpen { reader.turnScreen(by) } else { reader.step(by) }
        return .handled
    }
}

/// The scenes stacked in one scroll view that settles on a whole scene, so scroll, keys and the rail all move the same thing.
private struct Pager: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @State private var resting: Task<Void, Never>?

    private static let space = "pager"

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Chapter.allCases) { chapter in
                        ChapterScene(chapter: chapter)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .id(chapter)
                    }
                }
                .scrollTargetLayout()
                .background(GeometryReader { content in
                    let offset = -content.frame(in: .named(Self.space)).minY
                    Color.clear.onChange(of: offset) { _, offset in rest(at: offset, page: proxy.size.height) }
                })
            }
            .coordinateSpace(name: Self.space)
            .scrollTargetBehavior(.paging)
            .scrollDisabled(reader.deskOpen)
            // Chapter to scroll: the keys, the rail and the menu set the chapter, and the scroll view follows.
            .scrollPosition(id: Binding(get: { Optional(reader.chapter) }, set: { if let chapter = $0 { reader.chapter = chapter } }))
        }
    }

    /// Scroll to chapter: once the scroll view has come to rest on a scene, that scene is the chapter.
    /// A scroll still on its way (an animated jump passes over the scenes between) is not at rest.
    private func rest(at offset: CGFloat, page: CGFloat) {
        resting?.cancel()
        guard page > 0 else { return }
        let index = (offset / page).rounded()
        guard abs(offset - index * page) < t.hairline, let chapter = Chapter(rawValue: Int(index)), chapter != reader.chapter else { return }
        resting = Task {
            try? await Task.sleep(for: .seconds(t.pageRest))
            guard !Task.isCancelled else { return }
            reader.chapter = chapter
        }
    }
}

/// One full-height scene: its content, centred in the room the rail and the controls leave.
struct ChapterScene: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    let chapter: Chapter

    var body: some View {
        Group {
            switch chapter {
            case .opening: OpeningChapter(story: reader.story)
            case .thesis: ThesisChapter(thesis: reader.story.thesis)
            case .icai: IcaiChapter(icai: reader.story.icai)
            case .desk: DeskChapter(desk: reader.story.desk)
            case .tutoring: TutoringChapter(tutoring: reader.story.tutoring)
            case .next: NextChapter(story: reader.story)
            }
        }
        .frame(maxWidth: t.storyWidth, alignment: .leading)
        .padding(.leading, t.storyInset + t.storyRail + t.sp32)
        .padding(.trailing, t.sp32)
        .padding(.top, t.sceneTop)
        .padding(.bottom, t.sceneBottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.sceneActive, reader.isSnapshot || (reader.started && reader.chapter == chapter))
    }
}

/// The backdrop: the tide is how far the reader is through the story.
private struct StoryBackdrop: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        let tide = t.tideStart + (1 - t.tideStart) * reader.progress
        let moves = !reader.isSnapshot && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
        let paused = activeState == .inactive
        Group {
            if moves, #available(macOS 15, *) {
                // In the background it stands still, but stays the same picture.
                MeshBackdrop(tide: tide, paused: paused)
            } else {
                BackdropField(tide: tide, speed: t.drift, moving: moves)
            }
        }
            .animation(reader.isSnapshot || reduceMotion ? nil : .easeInOut(duration: t.tideSettle), value: tide)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The chapters, on the left: where the reader is, and a click away from any other.
private struct ChapterRail: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @Environment(\.liquidActive) private var liquidActive
    @Namespace private var drops
    @State private var hovered: Chapter?

    var body: some View {
        // With Liquid Glass, the current chapter is one drop that slides and stretches to the next.
        LiquidContainer(spacing: t.sp4) {
        VStack(alignment: .leading, spacing: t.sp4) {
            ForEach(Chapter.allCases) { chapter in
                let current = chapter == reader.chapter
                Button {
                    reader.chapter = chapter
                } label: {
                    HStack(spacing: t.sp10) {
                        Text(verbatim: chapter.number).style(\.micro, current ? \.focus : \.inkMuted)
                        Text(verbatim: reader.story.rail(chapter)).style(\.nav, current ? \.ink : \.inkMuted)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, t.sp10)
                    .frame(height: t.navRow)
                    .background(current && !liquidActive ? t.selection : hovered == chapter && !current ? t.raised : .clear,
                                in: RoundedRectangle(cornerRadius: t.radiusNav))
                    .modifier(RailDrop(current: current && liquidActive, tint: t.focus.opacity(0.22), namespace: drops))
                    .contentShape(RoundedRectangle(cornerRadius: t.radiusNav))
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? chapter : hovered == chapter ? nil : hovered }
                .accessibilityAddTraits(current ? .isSelected : [])
            }
            ProgressBar(value: reader.progress, accent: .focus)
                .padding(.horizontal, t.sp10)
                .padding(.top, t.sp8)
        }
        }
        .padding(t.sp10)
        .frame(width: t.storyRail)
        .glass(radius: t.radiusPanel, lifts: false, liquid: false)
        .deskAnimation(hovered)
    }
}

/// Top right: "Ask the story", the three colourways, and light or dark.
private struct LookControls: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t
    @Environment(\.liquidActive) private var liquidActive
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // With Liquid Glass, each control is a drop, and neighbours merge.
        LiquidContainer(spacing: t.sp8) {
        HStack(spacing: t.sp8) {
            if reader.asking != nil {
                Button(reader.story.ask.button) { reader.askOpen = true }
                    .buttonStyle(.deskSecondary)
                    .padding(.trailing, t.sp8)
            }
            ForEach(Palette.allCases) { palette in
                let look = Theme(scheme: scheme, palette: palette)
                let current = palette == reader.palette
                Button {
                    reader.palette = palette
                } label: {
                    Circle().fill(look.deep)
                        .overlay(Circle().fill(look.focus).frame(width: t.swatchCore, height: t.swatchCore))
                        .overlay(Circle().strokeBorder(current ? t.ink : t.line, lineWidth: current ? t.stroke : t.hairline))
                        .frame(width: t.swatch, height: t.swatch)
                        .padding(liquidActive ? t.sp4 : 0)
                        .liquid(in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(palette.title)
                .accessibilityLabel(Text(verbatim: "Colours: \(palette.title)"))
                .accessibilityAddTraits(current ? .isSelected : [])
            }
            IconButton(symbol: scheme == .dark ? "sun.max" : "moon", label: scheme == .dark ? "Switch to light" : "Switch to dark") {
                reader.appearance = scheme == .dark ? .light : .dark
            }
            .padding(.leading, t.sp4)
        }
        }
        .deskAnimation(reader.palette)
    }
}

/// Bottom centre, on every scene but the last.
private struct ScrollHint: View {
    @Environment(Reader.self) private var reader
    @Environment(\.theme) private var t

    var body: some View {
        Text(verbatim: reader.story.hint).style(\.small, \.inkMuted)
            .accessibilityHidden(true)
    }
}

/// The current chapter's drop of Liquid Glass, shared by every row so it moves between them.
private struct RailDrop: ViewModifier {
    let current: Bool
    let tint: Color
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if current {
            content.liquid(in: RoundedRectangle(cornerRadius: Theme().radiusNav), tint: tint, id: "chapter", namespace: namespace)
        } else {
            content
        }
    }
}

/// Lays the story out at no less than `size` and scales it down, whole and evenly, to fit a smaller window.
struct Stage<Content: View>: View {
    let size: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { room in
            let scale = min(1, room.size.width / size.width, room.size.height / size.height)
            content
                .frame(width: room.size.width / scale, height: room.size.height / scale)
                .scaleEffect(scale)
                .frame(width: room.size.width, height: room.size.height)
        }
    }
}
