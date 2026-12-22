import SwiftUI

/// The tabs, as words across the top of the window: always in view, and the page keeps the full width.
/// (The sidebar they replace gave this file its name.)
struct TabBar: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Namespace private var plate

    var body: some View {
        HStack(spacing: t.barGroupGap) {
            // A group whose tabs are all switched off disappears with them.
            ForEach(TabGroup.allCases.filter { group in group.tabs.contains { store.visibleTabs.contains($0) } }) { group in
                HStack(spacing: 0) {
                    ForEach(group.tabs.filter { store.visibleTabs.contains($0) }) { tab in
                        TabWord(tab: tab, plate: plate)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(group.rawValue)
            }
        }
        .fixedSize()
        .deskAnimation(store.tab)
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
            Text(verbatim: tab.title)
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
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
