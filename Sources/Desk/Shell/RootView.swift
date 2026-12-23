import SwiftUI

/// The three-part layout: floating sidebar, content column, right rail or inspector.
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
                      solid: reduceTransparency || contrast == .increased)
        // The content keeps clear of the sidebar's resting width; a slim sidebar opens over it without moving it.
        ZStack(alignment: .topLeading) {
            TabHost()
                .padding(.leading, (store.prefs.slimSidebar ? t.sidebarSlim : t.sidebarWidth) + t.sidebarInset + t.columnGap)
                .padding(.trailing, t.columnGap)
                .padding(.top, t.columnGap)
            Sidebar().padding(t.sidebarInset)
            if store.showCustomise {
                CustomiseView()
                    .padding(t.sidebarInset)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .deskAnimation(store.showCustomise)
        // Under the Welcome screen the desk cannot be used, so the keyboard and VoiceOver skip it too.
        .disabled(store.showWelcome)
        .accessibilityHidden(store.showWelcome)
        .overlay {
            if store.showWelcome { WelcomeView().transition(.opacity) }
        }
        .deskAnimation(store.showWelcome)
        .background { Backdrop() }
        .background(t.canvas)
        .background {
            if !store.isSnapshot {
                WindowChrome(
                    origin: CGPoint(x: t.sidebarInset + t.sidebarPadding, y: t.sidebarInset + t.sp16 + t.sp2),
                    spacing: t.lightGap - t.sp2
                )
            }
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

/// The top bar, then the selected tab's main column and rail, with the inspector sliding over the rail.
struct TabHost: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let prefs = store.prefs.layouts[store.tab.rawValue]
        let main = TabLayout.arranged(store.tab, .main, prefs: prefs).filter { store.d.shows($0.id) }
        let rail = TabLayout.arranged(store.tab, .rail, prefs: prefs).filter { store.d.shows($0.id) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: t.columnGap) {
                SearchBar()
                RailTop()
            }
            .zIndex(1)
            .overlay(alignment: .topLeading) {
                if !store.query.isEmpty {
                    SearchResults()
                        .padding(.trailing, t.railWidth + t.columnGap)
                        .offset(y: t.searchHeight + t.sp8)
                }
            }
            if let banner = store.banner {
                BannerView(message: banner).padding(.top, t.sp12)
            }
            HStack(alignment: .top, spacing: t.columnGap) {
                Scroller {
                    VStack(alignment: .leading, spacing: t.sp20 + t.sp2) {
                        TabHeader().entrance(0)
                        if let empty = store.d.emptyState(for: store.tab) {
                            EmptyState(line: empty.line, hint: empty.hint)
                        } else {
                            SectionFlow(sections: main)
                        }
                    }
                    .padding(.top, t.sp8)
                    .padding(.bottom, t.columnGap)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // A new identity per tab: the sections make their entrance again.
                    .id(store.tab)
                }
                if !rail.isEmpty {
                    Scroller {
                        VStack(alignment: .leading, spacing: t.sp12 + t.sp2) {
                            ForEach(Array(rail.enumerated()), id: \.element.id) { index, section in
                                section.view.entrance(index + 2)
                            }
                        }
                        .id(store.tab)
                        .padding(.bottom, t.columnGap)
                    }
                    .frame(width: t.railWidth)
                }
            }
            .padding(.top, t.sp20 + t.sp2)
            .overlay {
                GeometryReader { proxy in
                    if let item = store.inspector {
                        Inspector(item: item)
                            .frame(width: t.railWidth)
                            .padding(.top, t.sp20 + t.sp2)
                            .padding(.bottom, t.columnGap)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .transition(growing(in: proxy.frame(in: .global)))
                    }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: t.growResponse, dampingFraction: t.growDamping), value: store.inspector)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

/// The greeting on Today; the tab title and a summary sentence elsewhere.
struct TabHeader: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: t.sp8) {
            if store.tab == .today {
                Text(verbatim: store.d.greeting).style(\.display, \.ink)
            } else {
                Text(verbatim: store.tab.title).style(\.title, \.ink)
            }
            PhraseText(phrases: store.d.summary(for: store.tab))
                .lineSpacing(t.sp4)
                .frame(maxWidth: t.summaryWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if store.tab == .today, let tide = store.d.dayTideText {
                // The tide in words: the same number the glow behind the window is drawn from.
                HStack(spacing: t.sp10) {
                    ProgressBar(value: store.d.dayTide, accent: .focus).frame(width: t.railWidth / 2)
                    Text(verbatim: tide).style(\.small, \.inkMuted)
                }
                .padding(.top, t.sp4)
            }
        }
    }
}
