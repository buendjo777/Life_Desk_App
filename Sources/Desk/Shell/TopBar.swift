import SwiftUI

/// The search field across the top, with scope chips and ⌘F.
struct SearchBar: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var store = store
        HStack(spacing: t.sp10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: t.symbol, weight: .semibold))
                .foregroundStyle(t.ink)
                .frame(width: t.badge, height: t.badge)
                .background(t.tint(.neutral), in: Circle())
                .accessibilityHidden(true)
            field
            // In a narrow window the scopes fold into a menu, so the field keeps its room.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: t.sp10) {
                    Text(verbatim: "In:").style(\.small, \.inkMuted)
                    ForEach(Derived.SearchScope.allCases) { scope in
                        scopeChip(scope)
                    }
                }
                .fixedSize()
                scopeMenu
            }
            .layoutPriority(1)
            Text(verbatim: "⌘F")
                .style(\.small, \.inkMuted)
                .padding(.horizontal, t.sp6)
                .padding(.vertical, t.sp2)
                .overlay(RoundedRectangle(cornerRadius: t.radiusSmall).strokeBorder(t.line, lineWidth: t.hairline))
                .padding(.trailing, t.sp4)
        }
        .padding(.leading, t.sp6)
        .padding(.trailing, t.sp8)
        .frame(height: t.searchHeight)
        .background(t.raised, in: Capsule())
        .overlay(Capsule().strokeBorder(t.line, lineWidth: t.hairline))
        .onChange(of: store.searchFocus) { focused = true }
        .onChange(of: focused) { if !focused { store.returnKeys() } }
    }

    @ViewBuilder private var field: some View {
        @Bindable var store = store
        let placeholder = "Search tasks, emails, projects, people…"
        if store.isSnapshot {
            Text(verbatim: placeholder).style(\.body, \.inkMuted).lineLimit(1)
            Spacer(minLength: 0)
        } else {
            TextField(placeholder, text: $store.query)
                .textFieldStyle(.plain)
                .font(t.body.font)
                .foregroundStyle(t.ink)
                .focused($focused)
                .frame(minWidth: t.searchField)
                .onSubmit {
                    // Return opens the first result.
                    guard let first = store.hits.first else { return }
                    store.go(to: first)
                    focused = false
                }
                .onExitCommand {
                    store.query = ""
                    focused = false
                }
                .accessibilityLabel("Search")
        }
    }

    private var scopeMenu: some View {
        @Bindable var store = store
        return Picker("Search in", selection: $store.searchScope) {
            ForEach(Derived.SearchScope.allCases) { Text(verbatim: $0.rawValue).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
    }

    private func scopeChip(_ scope: Derived.SearchScope) -> some View {
        let active = store.searchScope == scope
        return Button {
            store.searchScope = scope
        } label: {
            Text(verbatim: scope.rawValue)
                .style(\.chip, active ? \.onPrimary : \.ink)
                .padding(.horizontal, t.sp10)
                .padding(.vertical, t.sp4 + t.hairline)
                .background(active ? t.primary : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(active ? .clear : t.line, style: StrokeStyle(lineWidth: t.hairline, dash: [t.sp4 - t.hairline, t.sp2])))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Search in \(scope.rawValue)"))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Search results, shown under the search field while there is a query.
struct SearchResults: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let hits = store.hits
        VStack(alignment: .leading, spacing: t.sp6) {
            if hits.isEmpty {
                Text(verbatim: "Nothing matches “\(store.query)”.").style(\.body, \.inkMuted).padding(t.sp8)
            }
            ForEach(hits.prefix(t.listRows + t.listRows)) { hit in
                Button {
                    store.go(to: hit)
                } label: {
                    HStack(spacing: t.sp10) {
                        VStack(alignment: .leading, spacing: t.sp2) {
                            Text(verbatim: hit.title).style(\.rowTitle, \.ink).lineLimit(1)
                            if !hit.subtitle.isEmpty { Text(verbatim: hit.subtitle).style(\.small, \.inkMuted).lineLimit(1) }
                        }
                        Spacer()
                        Chip(text: hit.kind)
                    }
                    .padding(.horizontal, t.sp12)
                    .padding(.vertical, t.sp8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(t.sp8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedPanel(shadow: true)
    }
}

/// The run-status chip: a colour and always a word.
struct StatusChip: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let status = store.d.runStatus
        HStack(spacing: t.sp8) {
            Circle().fill(t.fill(status.level.accent)).frame(width: t.sp8, height: t.sp8)
            Text(verbatim: "\(status.level.word) · \(status.lastRunText.map { "last run \($0)" } ?? "no run yet")")
                .style(\.smallStrong, \.ink)
                .lineLimit(1)
                .minimumScaleFactor(t.tightScale)
        }
        .padding(.horizontal, t.sp12 + t.hairline)
        .frame(height: t.statusChip)
        .raisedPanel(radius: t.statusChip / 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "Run status \(status.level.word)"))
    }
}

extension Derived.RunLevel {
    var accent: Accent {
        switch self {
        case .green: .good
        case .amber: .caution
        case .red: .alert
        }
    }
}

/// The status chip and the round buttons: sync, Run now, settings.
struct RailTop: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var synced = false

    var body: some View {
        HStack(spacing: t.sp8) {
            StatusChip()
            Spacer(minLength: 0)
            IconButton(symbol: "arrow.triangle.2.circlepath", label: "Sync now",
                       progress: store.syncing ? .busy : synced ? .done : .idle) { store.syncNow() }
            runNow
            IconButton(symbol: "slider.horizontal.3", label: "Customise") { store.showCustomise.toggle() }
        }
        .frame(width: t.railWidth, height: t.searchHeight)
        .task(id: store.syncing) {
            // Finished without a problem: a tick for a moment. A failure shows the banner instead.
            guard !store.syncing, store.syncedByHand, store.banner == nil else { return }
            synced = true
            try? await Task.sleep(for: .seconds(t.doneStays))
            synced = false
        }
    }
}

extension RailTop {
    /// Opens the morning run's page, where it can be started. Without a link it is grey and says what is missing.
    private var runNow: some View {
        let page = Links.web(store.data.settings.links.runNow)
        return IconButton(symbol: "play.fill", label: page == nil ? "Run now needs a link: “run_now” in desk/settings.json" : "Open the morning run to start it") { Links.open(page) }
            .disabled(page == nil)
            .opacity(page == nil ? t.pastOpacity : 1)
    }
}

/// A banner for sync or write failures: never a silently stale view.
struct BannerView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let message: String

    var body: some View {
        HStack(spacing: t.sp10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: t.symbol))
            Text(verbatim: message).style(\.smallStrong).lineLimit(2)
            Spacer()
            if store.bannerKind != .edit { Button("Retry") { store.syncNow() }.buttonStyle(.deskSecondary) }
            Button("Dismiss") { store.banner = nil }.buttonStyle(.deskSecondary)
        }
        .foregroundStyle(t.panelText)
        .padding(.horizontal, t.sp16)
        .padding(.vertical, t.sp10)
        .background(t.alertFill, in: RoundedRectangle(cornerRadius: t.radiusRow))
        .environment(\.theme, Theme(scheme: .dark, density: t.density))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "Problem: \(message)"))
    }
}
