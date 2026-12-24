import EventKit
import SwiftUI

/// The window: the bar, the page under it, and what floats over them (details, Customise, search, Welcome).
struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var keysFocused: Bool
    /// A text field in the window has the keyboard.
    /// Not under a locked screen, in the Dock, on another Space or behind other windows.
    private var inView: Bool { NSApp.occlusionState.contains(.visible) }
    private var typing: Bool { NSApp.currentEvent?.window?.firstResponder is NSTextView }

    var body: some View {
        let t = Theme(scheme: scheme, density: store.prefs.density, palette: store.prefs.palette,
                      solid: reduceTransparency || contrast == .increased, look: store.prefs.look)
        VStack(spacing: 0) {
            TopBar()
            if let banner = store.banner {
                BannerView(message: banner).padding(.horizontal, t.sp12).padding(.bottom, t.sp8)
            }
            TabHost()
        }
        .selectionOpen(store.inspectorOpen)
        .environment(\.openRow, store.openRow)
        // Under the pop-up the page is out of reach, for the keyboard and VoiceOver too.
        .disabled(store.guide != nil)
        .accessibilityHidden(store.guide != nil)
        .overlay {
            if let page = store.guide { QuantGuide(page: page).transition(.opacity) }
        }
        .deskAnimation(store.guide != nil)
        .environment(\.openURL, OpenURLAction { url in
            store.follow(url)
            return .handled
        })
        .overlay {
            if store.showSearch { SearchPanel().transition(.opacity) }
        }
        .deskAnimation(store.showSearch)
        // Under the cockpit and the Welcome screen the desk cannot be used, so the keyboard and VoiceOver skip it too.
        // Said once for both: a second "not hidden" around the first would bring the page back.
        .disabled(store.showCockpit || store.showWelcome)
        .accessibilityHidden(store.showCockpit || store.showWelcome)
        .overlay {
            if store.showCockpit, !store.showWelcome { Cockpit().transition(.opacity) }
        }
        .deskAnimation(store.showCockpit)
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
            // The first sync is under way (`DeskApp`), the next ones come every 15 minutes (Live). The clock moves every minute.
            // The Classes note is read on launch and on Sync Now only.
            guard !store.isSnapshot else { return }
            store.importClasses(explicit: false)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(t.clockTick))
                store.keepUp(syncAfter: t.syncMinutes, visible: inView)
            }
        }
        // Back in view, from under other windows or after the Mac slept: what he looks at is up to date.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in store.keepUp(syncAfter: 5, visible: inView) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeOcclusionStateNotification)) { _ in
            store.keepUp(syncAfter: inView ? 5 : t.syncMinutes, visible: inView)
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in store.sendBeforeSleep() }
        // iCloud changes the calendar in bursts: once it is still, it is read again.
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).debounce(for: 2, scheduler: DispatchQueue.main)) { _ in
            store.refreshCalendar()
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
            if store.guide != nil {
                store.guide = nil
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
        // Under the cockpit and the pop-up the chosen row is out of sight, so they leave it alone.
        .onKeyPress(.space) {
            guard !typing, !store.showCockpit, store.guide == nil else { return .ignored }
            store.tickSelection()
            return .handled
        }
        .onKeyPress(.return) {
            guard !typing, !store.showCockpit, store.guide == nil, let item = store.selection else { return .ignored }
            store.open(item)
            return .handled
        }
    }
}

/// What floats over the page: the details beside the row they belong to, and Customise on the right edge.
private struct Floating: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the open row is; `nil` when it is not on the page.
    let row: CGRect?
    let page: CGSize

    var body: some View {
        ZStack(alignment: .topTrailing) {
            BesideRow(row: row, width: t.inspectorWidth, gap: t.sp20, margin: t.sp12) {
                if let item = store.inspector { Inspector(item: item).transition(growing) }
            }
            if store.showCustomise {
                CustomiseView().padding([.trailing, .bottom], t.sp12).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        // Without details the layout above is empty and would leave the stack as wide as Customise.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .animation(reduceMotion ? nil : .spring(response: t.growResponse, dampingFraction: t.growDamping), value: store.inspector)
        .deskAnimation(store.showCustomise)
    }

    /// The details grow out of their row; without one on the page they slide in from the side.
    private var growing: AnyTransition {
        guard store.motion, !reduceMotion else { return .opacity }
        guard let row else { return .move(edge: .trailing).combined(with: .opacity) }
        let side = DetailsPlace(row: row, page: page, width: t.inspectorWidth, wanted: page.height, gap: t.sp20, margin: t.sp12).side
        let along = page.height > 0 ? min(1, max(0, row.midY / page.height)) : 0
        let anchor: UnitPoint = switch side {
        case .right: .init(x: 0, y: along)
        case .left: .init(x: 1, y: along)
        case .over: .bottomTrailing
        case .under, .corner: .topTrailing
        }
        return .scale(scale: t.growFrom, anchor: anchor).combined(with: .opacity)
    }
}

/// Where the details of the open row stand: beside the row where there is room, else under or over it, and never on it.
/// They are as tall as they need to be, up to the room there is.
struct DetailsPlace: Equatable {
    enum Side { case right, left, under, over, corner }
    let side: Side
    let origin: CGPoint
    let height: CGFloat

    init(row: CGRect?, page: CGSize, width: CGFloat, wanted: CGFloat, gap: CGFloat, margin: CGFloat) {
        let end = page.width - margin, bottom = max(0, page.height - margin)
        guard let row else {
            (side, origin, height) = (.corner, CGPoint(x: end - width, y: 0), min(wanted, bottom))
            return
        }
        let under = bottom - row.maxY - gap / 2, over = row.minY - gap / 2
        let tall: CGFloat, x: CGFloat, y: CGFloat
        if row.maxX + gap + width <= end {
            (side, tall, x, y) = (.right, min(wanted, bottom), row.maxX + gap, row.minY)
        } else if row.minX - gap - width >= margin {
            (side, tall, x, y) = (.left, min(wanted, bottom), row.minX - gap - width, row.minY)
        } else if under >= min(wanted, over) {
            (side, tall, x, y) = (.under, min(wanted, under, bottom), min(row.maxX, end) - width, row.maxY + gap / 2)
        } else {
            tall = min(wanted, over, bottom)
            (side, x, y) = (.over, min(row.maxX, end) - width, row.minY - gap / 2 - tall)
        }
        height = tall
        // The row may be partly, or wholly, scrolled away.
        origin = CGPoint(x: max(margin, x), y: max(0, min(y, bottom - tall)))
    }
}

/// Puts its views where `DetailsPlace` says, over the page they are in.
private struct BesideRow: Layout {
    let row: CGRect?
    let width: CGFloat
    let gap: CGFloat
    let margin: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            let wanted = view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            let place = DetailsPlace(row: row, page: bounds.size, width: width, wanted: wanted, gap: gap, margin: margin)
            view.place(at: CGPoint(x: bounds.minX + place.origin.x, y: bounds.minY + place.origin.y), proposal: ProposedViewSize(width: width, height: place.height))
        }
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

    /// `large`: the year's dial, which has 365 days to show.
    init(_ window: CGSize, _ t: Theme, large: Bool = false) {
        content = min(t.pageMax, max(0, window.width - 2 * t.margin))
        let usual = min(t.gaugeMax, max(t.gaugeMin, ((window.height + t.barHeight) * t.gaugeShare).rounded()))
        gauge = large ? min(content * 0.4, usual * t.yearDial).rounded() : usual
        wide = window.width >= t.narrowPage
        let side = (content - gauge - 2 * t.gutter) / 2
        left = max(0, wide ? side : content - gauge - t.gutter)
        rail = max(0, wide ? side : ((content - t.gutter) * 0.42).rounded())
    }
}

/// Where the parts of a page stand: the lead, the gauge, what is right of it, the main column and the rail, in this order.
/// One layout for every page, so that the gauge stays one view and its needle swings from tab to tab.
struct PageFlow: Layout {
    let grid: PageGrid
    let gutter: CGFloat
    let gap: CGFloat
    /// Which of the parts have something in them.
    let gauge: Bool
    let side: Bool
    let rail: Bool
    /// The lead is longer than the gauge. On a wide page the main column then comes right under it and the right side runs down
    /// on its own; on a narrow one the space under the gauge is for what is right of it on a wide one.
    let long: Bool

    private func frames(_ subviews: Subviews) -> [CGRect] {
        func place(_ index: Int, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) -> CGRect {
            guard subviews.indices.contains(index), width > 0 else { return CGRect(x: x, y: y, width: 0, height: 0) }
            return CGRect(x: x, y: y, width: width, height: subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
        }
        /// Where the next part starts: a gap below what is there, or right here when nothing is.
        func below(_ frames: CGRect...) -> CGFloat { frames.filter { $0.height > 0 }.map(\.maxY).max().map { $0 + gap } ?? 0 }
        let right = grid.content - grid.rail, beside = right - gutter
        let hasRight = grid.wide && (side || long && rail)
        let lead = place(0, 0, 0, gauge ? grid.left : hasRight ? beside : grid.content)
        let dial = place(1, grid.left + gutter, 0, gauge ? grid.gauge : 0)
        let under = long && !grid.wide
        let next = place(2, under ? grid.left + gutter : right, under ? below(dial) : 0, !side ? 0 : under ? grid.gauge : grid.rail)
        let main: CGRect, last: CGRect
        if long, grid.wide {
            main = place(3, 0, below(lead, dial), hasRight ? beside : grid.content)
            last = place(4, right, below(next), rail ? grid.rail : 0)
        } else {
            main = place(3, 0, below(lead, dial, next), rail ? beside : grid.content)
            last = place(4, right, main.minY, rail ? grid.rail : 0)
        }
        return [lead, dial, next, main, last]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: grid.content, height: frames(subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(width: frame.width, height: nil))
        }
    }
}

/// The page: the title and the gauge with a list on each hand, then the tab's other sections. It scrolls as one.
struct TabHost: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let top = "top"

    var body: some View {
        GeometryReader { window in
            let grid = PageGrid(window.size, t, large: store.prefs.gauge(on: store.tab) == .year)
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
                // It opens at the foot of the page, where nothing of it would be in sight.
                .onChange(of: store.quantFolds[FinishedExam.fold]) { _, isOpen in
                    guard isOpen == true else { return }
                    DispatchQueue.main.async { withAnimation(store.motion && !reduceMotion ? .default : nil) { scroll.scrollTo(FinishedExam.fold, anchor: .top) } }
                }
                .onChange(of: store.tab) {
                    scroll.scrollTo(Self.top, anchor: .top)
                    // The new page is laid out after this jump, and could still open at its end. So once more when it stands.
                    DispatchQueue.main.async { scroll.scrollTo(Self.top, anchor: .top) }
                }
            }
        }
        .overlayPreferenceValue(OpenRowFrame.self) { rows in
            GeometryReader { page in Floating(row: rows.first.map { page[$0] }, page: page.size) }
        }
    }

    private func page(_ grid: PageGrid) -> some View {
        let empty = store.d.emptyState(for: store.tab)
        let all = empty == nil ? TabLayout.shown(store.tab, prefs: store.prefs.layouts[store.tab.rawValue], store.d) : []
        let under = all.filter { TabLayout.isUnder($0, on: store.tab, store.d) }
        func sections(_ slots: DeskSection.Slot...) -> [DeskSection] {
            slots.flatMap { slot in all.filter { $0.slot == slot && !TabLayout.isUnder($0, on: store.tab, store.d) } }
        }
        let gauge = store.prefs.gauge(on: store.tab), showsGauge = !sections(.gauge).isEmpty
        let reading = showsGauge ? store.d.reading(for: gauge, day: store.selectedDay) : nil
        let dial = reading != nil || showsGauge && gauge == .year
        let lead = sections(.lead), long = lead.contains(where: \.isLong)
        // Without a third column, what stood on the right of the gauge leads the rail, unless there is room under the gauge.
        let hasSide = grid.wide || long && dial
        let side = hasSide ? sections(.side) : [], rail = hasSide ? sections(.rail) : sections(.side, .rail)
        return VStack(alignment: .leading, spacing: t.sectionGap) {
            PageFlow(grid: grid, gutter: t.gutter, gap: t.sectionGap, gauge: dial, side: !side.isEmpty, rail: !rail.isEmpty, long: long) {
                VStack(alignment: .leading, spacing: t.sp20) {
                    TabHeader()
                    column(lead, spacing: t.isInstrument ? 0 : t.rowGap)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                ZStack { if let reading { GaugeView(reading: reading, size: grid.gauge) } else if dial { YearDial(size: grid.gauge) } }
                ZStack(alignment: .topLeading) { column(side, spacing: t.sectionGap) }
                ZStack(alignment: .topLeading) {
                    if let empty {
                        EmptyState(line: empty.line, hint: empty.hint)
                    } else if store.tab.isOwn, sections(.lead, .side, .main, .rail).isEmpty {
                        HStack(spacing: t.sp16) {
                            Text(verbatim: "This tab is yours. Any block of any tab can stand here.").style(\.body, \.inkMuted)
                            AddBlock(tab: store.tab)
                        }
                    } else {
                        SectionFlow(sections: sections(.main))
                    }
                }
                ZStack(alignment: .topLeading) { column(rail, spacing: t.sectionGap) }
            }
            if !under.isEmpty {
                if store.d.examLeads { second(under, grid) } else { SectionFlow(sections: under) }
            }
        }
    }

    /// The quant plan under an exam: its week first, then the rest in the page's two columns.
    private func second(_ blocks: [DeskSection], _ grid: PageGrid) -> some View {
        func sections(_ slots: DeskSection.Slot...) -> [DeskSection] { slots.flatMap { slot in blocks.filter { $0.slot == slot } } }
        let rail = sections(.side, .rail)
        return VStack(alignment: .leading, spacing: t.sp20) {
            VStack(alignment: .leading, spacing: t.sp8) {
                Text(verbatim: "Quant").style(\.brand, \.ink)
                PhraseText(phrases: store.d.quantSummary(alone: true))
            }
            HStack(alignment: .top, spacing: t.gutter) {
                SectionFlow(sections: sections(.lead, .main))
                if !rail.isEmpty { column(rail, spacing: t.sectionGap).frame(width: grid.rail) }
            }
        }
        .padding(.top, t.sp12)
    }

    private func column(_ sections: [DeskSection], spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                // Readouts stand close together; a block made for another place keeps its distance from them.
                let apart = index > 0 && (section.isMoved || sections[index - 1].isMoved)
                section.view.fixedSize(horizontal: false, vertical: true).padding(.top, apart ? t.sectionGap - spacing : 0)
            }
        }
    }
}

/// The greeting on Today, the tab's name elsewhere, and a sentence that sums the tab up.
struct TabHeader: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp12) {
            Text(verbatim: store.tab == .today ? store.d.greeting : store.prefs.title(store.tab)).style(\.display, \.ink)
                .fixedSize(horizontal: false, vertical: true)
            PhraseText(phrases: store.d.summary(for: store.tab).map { .init(text: $0.text.replacingOccurrences(of: " €", with: "\u{A0}€"), strong: $0.strong) })
                .lineSpacing(t.sp4)
                .frame(maxWidth: t.summaryWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
