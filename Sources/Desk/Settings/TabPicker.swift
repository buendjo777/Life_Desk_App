import SwiftUI
import DeskKit

/// The optional tabs in two columns, each with a tick to switch it on or off (Welcome and Customise → Tabs).
/// `detailed` adds each tab's one-line purpose.
struct TabPicker: View {
    @Environment(\.theme) private var t
    var detailed = false
    let isOn: (Tab) -> Bool
    let toggle: (Tab) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: t.sp24, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 0) {
            ForEach(Tab.optional) { tab in
                TabChoice(tab: tab, detailed: detailed, on: isOn(tab)) { toggle(tab) }
            }
        }
    }
}

private struct TabChoice: View {
    @Environment(\.theme) private var t
    @State private var hovering = false
    let tab: Tab
    let detailed: Bool
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: t.sp10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: tab.title).style(\.rowTitle, on ? \.ink : \.inkMuted).lineLimit(1)
                    if detailed { Text(verbatim: tab.blurb).style(\.small, \.inkMuted).lineLimit(1).minimumScaleFactor(t.tightScale) }
                }
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: t.symbol, weight: .medium))
                    .foregroundStyle(on ? t.ink : t.inkMuted)
            }
            .padding(.vertical, detailed ? t.sp8 : 0)
            .frame(maxWidth: .infinity, minHeight: t.navRow, alignment: .leading)
            .background { RowPlate(hovering: hovering) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(Text(verbatim: "\(tab.title): \(tab.blurb)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
