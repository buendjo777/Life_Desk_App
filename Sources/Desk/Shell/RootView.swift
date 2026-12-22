import SwiftUI

/// The window: the bar, the page under it, and what floats over them (inspector, Customise, search, Welcome).
struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var keysFocused: Bool
    /// A text field in the window has the keyboard.
    private var typing: Bool { NSApp.currentEvent?.window?.firstResponder is NSTextView }

    var body: some View {
        let t = Theme(scheme: scheme, density: store.prefs.density, palette: store.prefs.palette,
                      solid: reduceTransparency || contrast == .increased, look: .instrument)
        VStack(spacing: 0) {
            TopBar()
            if let banner = store.banner {
                BannerView(message: banner).padding(.horizontal, t.sp12).padding(.bottom, t.sp8)
            }
            TabHost()
        }
        .selectionOpen(store.inspectorOpen)
        .overlay { SidePanels() }
        .overlay {
            if store.showSearch { SearchPanel().transition(.opacity) }
        }
        .deskAnimation(store.showSearch)
        // Under the Welcome screen the desk cannot be used, so the keyboard and VoiceOver skip it too.
        .disabled(store.showWelcome)
        .accessibilityHidden(store.showWelcome)
        .overlay {
            if store.showWelcome { WelcomeView().transition(.opacity) }
        }
        .deskAnimation(store.showWelcome)
        .background { Backdrop() }
        .background {
            if !store.isSnapshot { WindowChrome(start: t.barLights, height: t.barHeight, spacing: t.lightGap - t.sp2) }
        }
        .ignoresSafeArea()
        .environment(\.theme, t)
        .platform(store)
        .preferredColorScheme(store.isSnapshot ? nil : store.prefs.appearance.scheme)
        .task {
            // Launch, then every 15 minutes: pull the vault (Live). The clock moves every minute.
            // The Classes note is read on launch and on Sync Now only.
            guard !store.isSnapshot else { return }
            store.sync()
            store.importClasses(explicit: false)
            var minutes = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(t.clockTick))
                minutes += 1
                if minutes % t.syncMinutes == 0 {
                    store.sync()
                    store.importClassesIfDue()
                } else {
                    store.tick()
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($keysFocused)
        .onAppear { keysFocused = true }
        .onChange(of: store.keysReturned) {
            // A field let go of the keyboard. Unless another one took it, the page's own keys work again.
            DispatchQueue.main.async {
                if !(NSApp.keyWindow?.firstResponder is NSTextView) { keysFocused = true }
            }
        }
        .onKeyPress(.escape) {
            if store.showSearch {
                store.query = ""
                store.showSearch = false
                return .handled
            }
            if store.showCustomise {
                store.showCustomise = false
                return .handled
            }
            guard store.inspectorOpen else { return .ignored }
            store.inspectorOpen = false
            return .handled
        }
        // These two hear a key before the text field that has the keyboard does, so they leave it what is typed.
        .onKeyPress(.space) {
            guard !typing else { return .ignored }
            store.tickSelection()
            return .handled
        }
        .onKeyPress(.return) {
            guard !typing, let item = store.selection else { return .ignored }
            store.open(item)
            return .handled
        }
    }
}

/// The inspector and Customise: they float over the page's right edge.
private struct SidePanels: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                Color.clear
                if let item = store.inspector {
                    Inspector(item: item)
                        .frame(width: t.inspectorWidth)
                        .transition(growing(in: proxy.frame(in: .global)))
                }
                if store.showCustomise {
                    CustomiseView().transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .padding(.top, t.barHeight)
        .padding([.trailing, .bottom], t.sp12)
        .animation(reduceMotion ? nil : .spring(response: t.growResponse, dampingFraction: t.growDamping), value: store.inspector)
        .deskAnimation(store.showCustomise)
    }

    /// The inspector grows out of the row that was clicked; opened from the keyboard, it slides in from the side.
    private func growing(in frame: CGRect) -> AnyTransition {
        guard store.motion, !reduceMotion else { return .opacity }
        guard let click = store.openedFrom, let height = NSApp.keyWindow?.contentView?.bounds.height, frame.width > 0, frame.height > 0 else {
            return .move(edge: .trailing).combined(with: .opacity)
        }
        let anchor = UnitPoint(x: (click.x - frame.minX) / frame.width, y: (height - click.y - frame.minY) / frame.height)
        return .scale(scale: t.growFrom, anchor: anchor).combined(with: .opacity)
    }
}

/// The page's columns in a window of a given size: the gauge in the middle with an equal side on each hand,
/// and under them the main column with the rail below the right side. A narrow page has two columns instead of three.
struct PageGrid: Equatable {
    let content: CGFloat
    let gauge: CGFloat
    let wide: Bool
    /// The left of the gauge, and the rail (which is also the right of the gauge on a wide page).
    let left: CGFloat
    let rail: CGFloat

    init(_ window: CGSize, _ t: Theme) {
        content = min(t.pageMax, max(0, window.width - 2 * t.margin))
        gauge = min(t.gaugeMax, max(t.gaugeMin, ((window.height + t.barHeight) * t.gaugeShare).rounded()))
        wide = window.width >= t.narrowPage
        let side = (content - gauge - 2 * t.gutter) / 2
        left = max(0, wide ? side : content - gauge - t.gutter)
        rail = max(0, wide ? side : ((content - t.gutter) * 0.42).rounded())
    }
}

/// The page: the title and the gauge with a list on each hand, then the tab's other sections. It scrolls as one.
struct TabHost: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    private static let top = "top"

    var body: some View {
        GeometryReader { window in
            let grid = PageGrid(window.size, t)
            ScrollViewReader { scroll in
                Scroller {
                    page(grid)
                        .frame(width: grid.content, alignment: .leading)
                        .padding(.top, t.sp20)
                        .padding(.bottom, t.margin)
                        .frame(maxWidth: .infinity)
                        .id(Self.top)
                }
                // The page goes under the bar with a soft edge.
                .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: t.sp12); Color.black } }
                .onChange(of: store.tab) { scroll.scrollTo(Self.top, anchor: .top) }
            }
        }
    }

    private func sections(_ slot: DeskSection.Slot) -> [DeskSection] {
        TabLayout.arranged(store.tab, slot, prefs: store.prefs.layouts[store.tab.rawValue]).filter { store.d.shows($0.id) }
    }

    private func page(_ grid: PageGrid) -> some View {
        let empty = store.d.emptyState(for: store.tab)
        let reading = empty == nil && !sections(.gauge).isEmpty ? store.d.reading(for: store.tab, day: store.selectedDay) : nil
        let side = empty == nil ? sections(.side) : [], rail = empty == nil ? sections(.rail) : []
        // Without a third column, what stood on the right of the gauge leads the rail.
        let right = grid.wide ? rail : side + rail
        return VStack(alignment: .leading, spacing: t.sectionGap) {
            HStack(alignment: .top, spacing: t.gutter) {
                VStack(alignment: .leading, spacing: t.sp20) {
                    TabHeader()
                    if empty == nil { column(sections(.lead), spacing: 0) }
                }
                .frame(width: reading == nil ? nil : grid.left, alignment: .topLeading)
                .frame(maxWidth: reading == nil ? .infinity : nil, alignment: .topLeading)
                if let reading { GaugeView(reading: reading, size: grid.gauge) }
                if grid.wide, !side.isEmpty { column(side, spacing: t.sectionGap).frame(width: grid.rail) }
            }
            if let empty {
                EmptyState(line: empty.line, hint: empty.hint)
            } else {
                HStack(alignment: .top, spacing: t.gutter) {
                    SectionFlow(sections: sections(.main))
                    if !right.isEmpty { column(right, spacing: t.sectionGap).frame(width: grid.rail) }
                }
            }
        }
    }

    private func column(_ sections: [DeskSection], spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) { ForEach(sections) { $0.view } }
    }
}

/// The greeting on Today, the tab's name elsewhere, and a sentence that sums the tab up.
struct TabHeader: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp12) {
            Text(verbatim: store.tab == .today ? store.d.greeting : store.tab.title).style(\.display, \.ink)
                .fixedSize(horizontal: false, vertical: true)
            PhraseText(phrases: store.d.summary(for: store.tab).map { .init(text: $0.text.replacingOccurrences(of: " €", with: "\u{A0}€"), strong: $0.strong) })
                .lineSpacing(t.sp4)
                .frame(maxWidth: t.summaryWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
