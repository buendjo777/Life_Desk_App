import SwiftUI

/// The tabs, as words across the top of the window: always in view, and the page keeps the full width.
/// (The sidebar they replace gave this file its name.)
struct TabBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        let tabs = store.visibleTabs
        // In a narrow window the last tabs go into a menu, as few as it takes.
        ViewThatFits(in: .horizontal) {
            TabRow(tabs: tabs, more: [])
            TabRow(tabs: tabs.dropLast(2), more: tabs.suffix(2))
            TabRow(tabs: tabs.dropLast(4), more: tabs.suffix(4))
            TabRow(tabs: tabs.dropLast(6), more: tabs.suffix(6))
        }
    }
}

private struct TabRow: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.isEnabled) private var isEnabled
    @Namespace private var plate
    let tabs: [Tab]
    let more: [Tab]

    var body: some View {
        HStack(spacing: t.barGroupGap) {
            // A group whose tabs are all switched off disappears with them.
            ForEach(TabGroup.allCases.filter { group in group.tabs.contains(where: tabs.contains) }) { group in
                HStack(spacing: 0) {
                    ForEach(group.tabs.filter(tabs.contains)) { tab in
                        TabWord(tab: tab, plate: plate)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(group.rawValue)
            }
            if !more.isEmpty { rest }
        }
        .fixedSize()
        .deskAnimation(store.tab)
    }

    /// The tabs without a place of their own. The one on screen gives the menu its name.
    @ViewBuilder private var rest: some View {
        let chosen = more.first { $0 == store.tab }
        let face = HStack(spacing: t.sp4) {
            Text(verbatim: chosen.map(store.prefs.title) ?? "More").style(\.nav, chosen == nil ? \.inkMuted : \.ink)
            Image(systemName: "chevron.down").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.inkMuted)
        }
        .padding(.horizontal, t.sp8)
        .frame(height: t.badge)
        .background { if chosen != nil { RoundedRectangle(cornerRadius: t.radiusNav).fill(t.raised) } }
        .contentShape(Rectangle())
        if store.isSnapshot {
            face.opacity(isEnabled ? 1 : t.pastOpacity)
        } else {
            Menu { ForEach(more) { tab in Button(store.prefs.title(tab)) { store.show(tab) } } } label: { face }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("More tabs")
        }
    }
}

private struct TabWord: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var hovering = false
    let tab: Tab
    let plate: Namespace.ID

    var body: some View {
        let selected = store.tab == tab
        Button {
            store.show(tab)
        } label: {
            Text(verbatim: store.prefs.title(tab))
                .style(\.nav, selected || hovering ? \.ink : \.inkMuted)
                .lineLimit(1)
                .padding(.horizontal, t.sp8 + t.hairline)
                .frame(height: t.badge)
                .background {
                    // One plate for all of them: it slides to the tab that was picked.
                    if selected { RoundedRectangle(cornerRadius: t.radiusNav).fill(t.raised).matchedGeometryEffect(id: "plate", in: plate) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Text(verbatim: tab.shortcut.map { "\(tab.blurb) (⌘\($0))" } ?? tab.blurb))
        .accessibilityLabel(Text(verbatim: store.prefs.title(tab)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
