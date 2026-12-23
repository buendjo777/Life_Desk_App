import SwiftUI

/// ⌘D: the window as an instrument panel. Three dials, the middle one larger, and today's three under them. Esc leaves.
/// The name under a dial changes what it shows.
struct Cockpit: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { window in
            let width = window.size.width - 2 * t.margin, height = window.size.height - t.barHeight - t.margin
            // The room for the name under a dial.
            let largest = min(width * 0.38, height * 0.6), name = t.sp12 + t.sp20
            VStack(spacing: t.sectionGap) {
                // The dials take what today's three leave, so that its buttons are always in the window.
                GeometryReader { room in
                    // The words on a dial need the smallest gauge of a tab.
                    let big = min(largest, room.size.height - name), small = min(big, max(big * 0.74, t.gaugeMin))
                    HStack(alignment: .bottom, spacing: t.gutter) {
                        dial(0, small).frame(maxWidth: .infinity)
                        dial(1, big)
                        dial(2, small).frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: largest + name)
                TodaysThree().frame(maxWidth: t.pageMax * 0.8).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            }
            .frame(width: width)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, t.barHeight)
            .padding(.bottom, t.sp20)
        }
        .background { Backdrop() }
        .overlay(alignment: .topTrailing) {
            IconButton(symbol: "xmark", label: "Leave the cockpit") { store.showCockpit = false }.padding(t.sp12)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onExitCommand { store.showCockpit = false }
        .onKeyPress(.escape) {
            store.showCockpit = false
            return .handled
        }
        .onAppear { focused = true }
        .onDisappear { store.returnKeys() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Cockpit")
    }

    private func dial(_ index: Int, _ size: CGFloat) -> some View {
        let tab = store.dials[index]
        return VStack(spacing: t.sp12) {
            if tab == .year {
                YearDial(size: size)
            } else if let reading = store.d.reading(for: tab, day: nil) {
                GaugeView(reading: reading, size: size, wakes: true)
            } else {
                Circle().fill(LinearGradient(colors: t.dial, startPoint: .top, endPoint: .bottom)).frame(width: size, height: size)
                    .overlay { Text(verbatim: "Nothing to show").style(\.small, \.inkMuted) }
            }
            DialMenu(tab: tab) { store.setDial(index, $0) }
        }
    }
}

/// The name of a dial, which opens the list of all dials.
struct DialMenu: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let tab: Tab
    let pick: (Tab) -> Void

    var body: some View {
        let gauges = TabLayout.gauges(store.d)
        let face = HStack(spacing: t.sp4) {
            Text(verbatim: gauges.first { $0.tab == tab }.map { $0.title } ?? tab.title).style(\.smallStrong, \.ink)
            Image(systemName: "chevron.down").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.inkMuted)
        }
        .contentShape(Rectangle())
        if store.isSnapshot {
            face
        } else {
            Menu {
                ForEach(gauges, id: \.tab) { gauge in Button("\(gauge.tab.title): \(gauge.title)") { pick(gauge.tab) } }
            } label: { face }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Change this dial")
        }
    }
}
