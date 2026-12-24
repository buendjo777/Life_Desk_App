import SwiftUI
import DeskKit

/// Customise: a drawer on the right edge of the window, so every change shows on the tab behind it at once.
/// Look (style, appearance, colours, density, motion), the tabs, the blocks of the tab on screen, and all of it saved under a name.
/// Saved as app preferences, never in the vault.
struct CustomiseView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @Environment(\.openSettings) private var openSettings
    @State private var setupName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: "Customise").style(\.brand, \.ink)
                Spacer()
                IconButton(symbol: "xmark", label: "Close Customise") { store.showCustomise = false }
            }
            .padding(.bottom, t.sp12)
            Scroller {
                VStack(alignment: .leading, spacing: t.sp24) {
                    look
                    tabs
                    sections
                    setups
                }
                .padding(.bottom, t.sp32)
            }
            // The list fades out at its foot, so that it is seen to go on.
            .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: t.sp32) } }
            HStack(spacing: t.sp8) {
                Button("Reset layout") { store.prefs.resetLayout() }.buttonStyle(.deskSecondary)
                Spacer()
                Button("Vault and sync…") { openSettings() }.buttonStyle(.deskSecondary)
            }
            .padding(.top, t.sp12)
        }
        .padding(t.sp20)
        .frame(width: t.customiseWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .raisedPanel(radius: t.radiusCard, shadow: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Customise")
    }

    // MARK: Look

    private var look: some View {
        @Bindable var prefs = store.prefs
        return VStack(alignment: .leading, spacing: t.sp12) {
            heading("Look")
            field("Style") {
                CountedTabs(items: Look.allCases.map { .init(id: $0, title: $0 == .instrument ? "Instrument" : "Glass") }, selection: $prefs.look)
            }
            field("Appearance") {
                CountedTabs(items: Appearance.allCases.map { .init(id: $0, title: $0.title) }, selection: $prefs.appearance)
            }
            field("Colours") {
                VStack(spacing: t.sp6) {
                    ForEach(Palette.allCases) { palette in
                        PaletteRow(palette: palette, chosen: prefs.palette == palette) { prefs.palette = palette }
                    }
                }
            }
            field("Density") {
                CountedTabs(items: Density.allCases.map { .init(id: $0, title: $0.title) }, selection: $prefs.density)
            }
            switchRow("Motion", "The needle's swing and the light on the gauge.", $prefs.motion)
        }
    }

    // MARK: Tabs

    private var tabs: some View {
        VStack(alignment: .leading, spacing: t.sp12) {
            heading("Tabs")
            TabPicker(isOn: { store.prefs.shows($0) }) { tab in store.setTab(tab, shown: !store.prefs.shows(tab)) }
            ForEach(Tab.own.filter { store.prefs.shows($0) }) { tab in ownTab(tab) }
            if store.prefs.ownTabs.count < Tab.own.count { Button("New tab of my own") { store.addOwnTab() }.buttonStyle(.deskSecondary) }
        }
    }

    /// A tab he made: its name, to type over, and a cross.
    private func ownTab(_ tab: Tab) -> some View {
        HStack(spacing: t.sp10) {
            if store.isSnapshot {
                Text(verbatim: store.prefs.title(tab)).style(\.rowTitle, \.ink)
            } else {
                TextField("Name", text: Binding { store.prefs.ownTabs[tab.rawValue] ?? "" } set: { store.prefs.ownTabs[tab.rawValue] = String($0.prefix(18)) })
                    .textFieldStyle(.plain).font(t.rowTitle.font).foregroundStyle(t.ink)
                    .accessibilityLabel("Name of my tab")
            }
            Spacer(minLength: 0)
            mover("xmark", "Delete \(store.prefs.title(tab))", enabled: true) { store.removeOwnTab(tab) }
        }
        .padding(.horizontal, t.sp10)
        .frame(height: t.navRow)
        .background(t.raised, in: RoundedRectangle(cornerRadius: t.radiusNav))
    }

    // MARK: Setups

    /// Everything above under a name, to come back to with one click.
    private var setups: some View {
        let prefs = store.prefs, named = !setupName.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: t.sp12) {
            heading("Setups")
            ForEach(prefs.setups) { setup in
                let on = prefs.isOn(setup)
                HStack(spacing: t.sp10) {
                    Button { store.use(setup) } label: {
                        HStack {
                            Text(verbatim: setup.name).style(\.rowTitle, \.ink).lineLimit(1)
                            Spacer(minLength: 0)
                            if on { Image(systemName: "checkmark").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.ink) }
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Use \(setup.name)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    mover("xmark", "Delete \(setup.name)", enabled: true) { prefs.setups.removeAll { $0.id == setup.id } }
                }
                .padding(.horizontal, t.sp10)
                .frame(height: t.navRow)
                .background(on ? t.raised : .clear, in: RoundedRectangle(cornerRadius: t.radiusNav))
            }
            HStack(spacing: t.sp10) {
                if store.isSnapshot {
                    Text(verbatim: "Name for how Desk looks now").style(\.rowTitle, \.inkMuted)
                } else {
                    TextField("Name for how Desk looks now", text: $setupName).textFieldStyle(.plain).font(t.rowTitle.font).foregroundStyle(t.ink)
                        .onSubmit(saveSetup)
                        .accessibilityLabel("Name of the setup")
                }
                Spacer(minLength: 0)
                Button("Save", action: saveSetup).buttonStyle(.deskSecondary).disabled(!named).help(named ? "Save this setup" : "Give it a name first")
            }
        }
    }

    private func saveSetup() {
        store.prefs.saveSetup(setupName)
        setupName = ""
    }

    // MARK: Sections of the tab on screen

    private var sections: some View {
        let tab = store.visibleTabs.contains(store.tab) ? store.tab : .today
        let saved = store.prefs.layouts[tab.rawValue]
        let ordered = TabLayout.ordered(tab, prefs: saved)
        return VStack(alignment: .leading, spacing: t.sp12) {
            HStack {
                heading("Sections on")
                Menu {
                    ForEach(store.visibleTabs) { other in
                        Button(store.prefs.title(other)) { store.show(other) }
                    }
                } label: {
                    HStack(spacing: t.sp4) {
                        Text(verbatim: store.prefs.title(tab)).style(\.smallStrong, \.ink)
                        Image(systemName: "chevron.down").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.ink)
                    }
                    .padding(.horizontal, t.sp10)
                    .padding(.vertical, t.sp6)
                    .background(t.raised, in: Capsule())
                    .contentShape(Capsule())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("Tab to customise")
                Spacer()
            }
            ForEach(DeskSection.Slot.allCases) { slot in
                let group = ordered.filter { $0.slot == slot }
                if slot == .gauge, !group.isEmpty {
                    HStack(spacing: t.sp8) {
                        Text(verbatim: "Gauge:").style(\.small, \.inkMuted)
                        DialMenu(tab: store.prefs.gauge(on: tab)) { store.prefs.setGauge($0, on: tab) }
                        Spacer(minLength: 0)
                    }
                }
                if !group.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: slot.rawValue).style(\.small, \.inkMuted).padding(.bottom, t.sp6)
                        ForEach(Array(group.enumerated()), id: \.element.id) { index, section in
                            row(section, tab: tab, hidden: TabLayout.isOff(section, saved), index: index, of: group.count)
                        }
                    }
                }
            }
            AddBlock(tab: tab)
        }
    }

    /// Where a block stands, and off the tab for one that came from elsewhere.
    @ViewBuilder private func places(_ section: DeskSection, tab: Tab) -> some View {
        let foreign = !TabLayout.sections(for: tab).contains { $0.id == section.id }
        if section.slot != .gauge, !store.isSnapshot {
            Menu {
                ForEach(DeskSection.Slot.allCases.filter { $0 != .gauge }) { slot in
                    Button { store.prefs.place(section.id, at: slot, tab: tab) } label: {
                        if slot == section.slot { Label(slot.rawValue, systemImage: "checkmark") } else { Text(verbatim: slot.rawValue) }
                    }
                }
                if foreign {
                    Divider()
                    Button("Take it off this tab") { store.prefs.remove(section.id, tab: tab) }
                }
            } label: {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.ink)
                    .frame(width: t.sp24, height: t.sp24).background(t.line, in: Circle()).contentShape(Circle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(Text(verbatim: "Move \(section.title) to another place"))
        }
    }

    /// A section moves among its neighbours in the same place on the page.
    private func row(_ section: DeskSection, tab: Tab, hidden: Bool, index: Int, of count: Int) -> some View {
        HStack(spacing: t.sp10) {
            Button {
                if section.isSpare { store.prefs.place(section.id, at: section.slot, tab: tab) } else { store.prefs.setHidden(!hidden, section: section.id, tab: tab) }
            } label: {
                Image(systemName: hidden ? "eye.slash" : "eye")
                    .font(.system(size: t.symbol, weight: .medium))
                    .foregroundStyle(hidden ? t.inkMuted : t.ink)
                    .frame(width: t.badgeSmall, height: t.badgeSmall)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: hidden ? "Show \(section.title)" : "Hide \(section.title)"))
            Text(verbatim: section.title).style(\.rowTitle, hidden ? \.inkMuted : \.ink).lineLimit(1)
            Spacer(minLength: 0)
            places(section, tab: tab)
            if count > 1 {
                mover("chevron.up", "Move \(section.title) up", enabled: index > 0) { move(section, by: -1, tab: tab) }
                mover("chevron.down", "Move \(section.title) down", enabled: index < count - 1) { move(section, by: 1, tab: tab) }
            }
        }
        .frame(height: t.navRow)
        .background { RowPlate() }
    }

    private func move(_ section: DeskSection, by step: Int, tab: Tab) {
        store.prefs.move(section.id, by: step, tab: tab, current: TabLayout.bySlot(TabLayout.ordered(tab, prefs: store.prefs.layouts[tab.rawValue])).map(\.id))
    }

    // MARK: Pieces

    private func heading(_ text: String) -> some View {
        Text(verbatim: text).style(\.section, \.ink)
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: t.sp6) {
            Text(verbatim: title).style(\.smallStrong, \.ink)
            content()
        }
    }

    private func switchRow(_ title: String, _ hint: String, _ isOn: Binding<Bool>) -> some View {
        HStack(spacing: t.sp10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).style(\.rowTitle, \.ink)
                Text(verbatim: hint).style(\.small, \.inkMuted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Toggle(isOn: isOn) { EmptyView() }
                .toggleStyle(PlateSwitch()).labelsHidden()
                .accessibilityLabel(title)
        }
    }

    private func mover(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: t.symbolSmall, weight: .bold))
                .foregroundStyle(t.ink)
                .frame(width: t.sp24, height: t.sp24)
                .background(t.line, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : t.outOfMonthOpacity)
        .accessibilityLabel(label)
    }
}

/// One colourway: its sheet and its needle, then its name.
private struct PaletteRow: View {
    @Environment(\.theme) private var t
    let palette: Palette
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        // The colourway in the mode on screen.
        let look = Theme(scheme: t.scheme, palette: palette, look: t.isInstrument ? .instrument : .glass)
        Button(action: action) {
            HStack(spacing: t.sp10) {
                Circle().fill(look.canvas).frame(width: t.swatch, height: t.swatch)
                    .overlay(Circle().strokeBorder(t.inkFaint, lineWidth: t.hairline))
                    .overlay(alignment: .center) { Capsule().fill(look.focus).frame(width: t.sp2 + t.hairline, height: t.sp10).rotationEffect(.degrees(t.sp32)) }
                Text(verbatim: palette.title).style(\.rowTitle, \.ink)
                Spacer(minLength: 0)
                Image(systemName: "checkmark").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.ink).opacity(chosen ? 1 : 0)
            }
            .padding(.horizontal, t.sp10)
            .frame(height: t.navRow)
            .background(chosen ? t.raised : .clear, in: RoundedRectangle(cornerRadius: t.radiusNav))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The button that adds a block of another tab, in Customise and on an empty tab of his own.
struct AddBlock: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let tab: Tab

    var body: some View {
        let face = Text(verbatim: "Add a block").style(\.smallStrong, \.ink).padding(.horizontal, t.sp12).padding(.vertical, t.sp6).background(t.raised, in: Capsule()).contentShape(Capsule())
        if store.isSnapshot {
            face
        } else {
            Menu { BlockList(store: store, tab: tab) } label: { face }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        }
    }
}

/// Every block of the other tabs, by tab. A block comes to the place it has at home.
struct BlockList: View {
    let store: Store
    let tab: Tab

    var body: some View {
        let has = Set(TabLayout.ordered(tab, prefs: store.prefs.layouts[tab.rawValue]).map(\.id))
        ForEach(TabLayout.catalogue.filter { $0.tab != tab }, id: \.tab) { group in
            Menu(group.tab.title) {
                ForEach(group.blocks.filter { !has.contains($0.id) }) { block in Button(block.title) { store.prefs.place(block.id, at: block.slot, tab: tab) } }
            }
        }
    }
}
