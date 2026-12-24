import SwiftUI

enum Appearance: String, CaseIterable, Identifiable, Codable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// What was open in the study plan when the day began: today's ticks are counted against it.
struct DayStart: Codable, Equatable {
    var day: String
    var key: String
    /// Open items in each group of the list (or the open papers, as one group).
    var groups: [Int]
}

/// What he did and put off today with Today's three, by id. A new day starts empty.
struct DayMoves: Codable, Equatable {
    var day: String
    var done: [String] = []
    var skipped: [String] = []
}

/// A tab's saved layout: the order of its blocks, the hidden ones, and what was moved, added or measured differently.
struct TabPrefs: Codable, Equatable {
    var order: [String] = []
    var hidden: Set<String> = []
    /// Block id → place (`DeskSection.Slot.key`), for blocks moved within the tab and blocks taken from other tabs.
    /// Optional, like `gauge`, so that layouts saved before they existed still load.
    var places: [String: String]?
    /// The tab whose gauge stands here instead of this tab's own.
    var gauge: String?
}

/// A named copy of what Customise sets: the look, the tabs and where every block stands.
struct Setup: Codable, Equatable, Identifiable {
    var name: String
    var look: String
    var palette: String
    var density: String
    var hiddenTabs: Set<String>
    var ownTabs: [String: String]
    var cockpit: [String]
    var layouts: [String: TabPrefs]
    var id: String { name }
}

/// App preferences. They live in `UserDefaults`, never in the vault.
/// With `defaults == nil` (tests, snapshots) nothing is read or saved.
@Observable
@MainActor
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults?

    static let defaultVaultPath = "~/jose-brain"

    var vaultPath: String { didSet { defaults?.set(vaultPath, forKey: "vaultPath") } }
    /// Live is used when this is on and the vault folder exists; otherwise Demo.
    var wantsLive: Bool { didSet { defaults?.set(wantsLive, forKey: "wantsLive") } }
    var density: Density { didSet { defaults?.set(density.rawValue, forKey: "density") } }
    var appearance: Appearance { didSet { defaults?.set(appearance.rawValue, forKey: "appearance") } }
    var look: Look { didSet { defaults?.set(look.rawValue, forKey: "look") } }
    var palette: Palette { didSet { defaults?.set(palette.rawValue, forKey: "palette") } }
    /// The needle's swing, the light on the gauge and the sparks. Reduce Motion switches them off as well.
    var motion: Bool { didSet { defaults?.set(motion, forKey: "motion") } }
    /// The Welcome screen has been answered. It is shown once, and only where no vault exists yet.
    var onboarded: Bool { didSet { defaults?.set(onboarded, forKey: "onboarded") } }
    /// Tabs switched off in Setup or Customise (their raw values). Today can never be here.
    var hiddenTabs: Set<String> { didSet { defaults?.set(hiddenTabs.sorted(), forKey: "hiddenTabs") } }
    /// Jose's own tabs: the tab's raw value → its name.
    var ownTabs: [String: String] { didSet { defaults?.set(ownTabs, forKey: "ownTabs") } }
    /// Read the Mac's calendar in Live mode. Off: Desk never asks for calendar access.
    var wantsCalendar: Bool { didSet { defaults?.set(wantsCalendar, forKey: "wantsCalendar") } }
    var dayMoves: DayMoves? { didSet { defaults?.set(try? JSONEncoder().encode(dayMoves), forKey: "dayMoves") } }
    /// The three dials of the cockpit, left to right; `nil` until he picks one.
    var cockpit: [Tab]? { didSet { defaults?.set(cockpit?.map(\.rawValue), forKey: "cockpit") } }
    var dayStart: DayStart? { didSet { defaults?.set(try? JSONEncoder().encode(dayStart), forKey: "dayStart") } }
    /// How big a week of the quant plan is.
    var quantSize: QuantSize { didSet { defaults?.set(quantSize.rawValue, forKey: "quantSize") } }
    /// The lines of the quant plan he opened or closed: they stay as he left them. The others stand as the page has them.
    var quantFolds: [String: Bool] { didSet { defaults?.set(quantFolds, forKey: "quantFolds") } }
    /// The steps he ticked and the links he opened in it, and the goal he is on.
    var quantMarks: QuantMarks? { didSet { defaults?.set(try? JSONEncoder().encode(quantMarks), forKey: "quantMarks") } }
    var layouts: [String: TabPrefs] {
        didSet { defaults?.set(try? JSONEncoder().encode(layouts), forKey: "layouts") }
    }

    /// Notes that hold two versions since a sync, until he has looked at them.
    var joinedNotes: [String] { didSet { defaults?.set(joinedNotes, forKey: "joinedNotes") } }

    var setups: [Setup] { didSet { defaults?.set(try? JSONEncoder().encode(setups), forKey: "setups") } }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        vaultPath = defaults?.string(forKey: "vaultPath") ?? Self.defaultVaultPath
        // Without stored preferences (tests, snapshots) Desk is always Demo: an in-memory store
        // must never pick up the real vault just because ~/jose-brain exists on this Mac.
        wantsLive = defaults.map { $0.object(forKey: "wantsLive") as? Bool ?? true } ?? false
        density = defaults?.string(forKey: "density").flatMap(Density.init) ?? .compact
        appearance = defaults?.string(forKey: "appearance").flatMap(Appearance.init) ?? .system
        look = defaults?.string(forKey: "look").flatMap(Look.init) ?? .instrument
        palette = defaults?.string(forKey: "palette").flatMap(Palette.init) ?? .ember
        // Without stored preferences (tests, snapshots) nothing moves: clicks land where the layout says.
        motion = defaults.map { $0.object(forKey: "motion") as? Bool ?? true } ?? false
        onboarded = defaults.map { $0.bool(forKey: "onboarded") } ?? true
        hiddenTabs = Set(defaults?.stringArray(forKey: "hiddenTabs") ?? [])
        ownTabs = defaults?.dictionary(forKey: "ownTabs") as? [String: String] ?? [:]
        wantsCalendar = defaults.map { $0.object(forKey: "wantsCalendar") as? Bool ?? true } ?? true
        dayMoves = defaults?.data(forKey: "dayMoves").flatMap { try? JSONDecoder().decode(DayMoves.self, from: $0) }
        quantSize = defaults?.string(forKey: "quantSize").flatMap(QuantSize.init) ?? .core
        quantFolds = defaults?.dictionary(forKey: "quantFolds") as? [String: Bool] ?? [:]
        quantMarks = defaults?.data(forKey: "quantMarks").flatMap { try? JSONDecoder().decode(QuantMarks.self, from: $0) }
        cockpit = Self.dials(defaults?.stringArray(forKey: "cockpit") ?? [])
        joinedNotes = defaults?.stringArray(forKey: "joinedNotes") ?? []
        dayStart = defaults?.data(forKey: "dayStart").flatMap { try? JSONDecoder().decode(DayStart.self, from: $0) }
        setups = defaults?.data(forKey: "setups").flatMap { try? JSONDecoder().decode([Setup].self, from: $0) } ?? []
        layouts = defaults?.data(forKey: "layouts").flatMap { try? JSONDecoder().decode([String: TabPrefs].self, from: $0) } ?? [:]
    }

    var vaultURL: URL {
        URL(fileURLWithPath: (vaultPath as NSString).expandingTildeInPath, isDirectory: true)
    }

    var vaultExists: Bool {
        // An empty path would otherwise mean the folder Desk was started from.
        guard !vaultPath.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: vaultURL.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    func shows(_ tab: Tab) -> Bool { tab.isOwn ? ownTabs[tab.rawValue] != nil : tab == .today || !hiddenTabs.contains(tab.rawValue) }

    func title(_ tab: Tab) -> String { ownTabs[tab.rawValue].flatMap { $0.isEmpty ? nil : $0 } ?? tab.title }

    func setShown(_ shown: Bool, tab: Tab) {
        guard tab != .today else { return }
        if shown { hiddenTabs.remove(tab.rawValue) } else { hiddenTabs.insert(tab.rawValue) }
    }

    /// Customise: put a block of this tab, or of another one, in a place on this tab.
    func place(_ block: String, at slot: DeskSection.Slot, tab: Tab) {
        layouts[tab.rawValue, default: TabPrefs()].places = (layouts[tab.rawValue]?.places ?? [:]).merging([block: slot.key]) { $1 }
        layouts[tab.rawValue]?.hidden.remove(block)
    }

    /// Customise: take a block from another tab off this one.
    func remove(_ block: String, tab: Tab) {
        layouts[tab.rawValue]?.places?[block] = nil
        layouts[tab.rawValue]?.order.removeAll { $0 == block }
    }

    /// The tab whose gauge stands on `tab`.
    func gauge(on tab: Tab) -> Tab { layouts[tab.rawValue]?.gauge.flatMap(Tab.init) ?? (tab.isOwn ? .today : tab) }

    func setGauge(_ gauge: Tab, on tab: Tab) { layouts[tab.rawValue, default: TabPrefs()].gauge = gauge == tab ? nil : gauge.rawValue }

    /// The next free tab of his own, with a name; `nil` when all are taken.
    func addOwnTab(_ name: String = "My tab") -> Tab? {
        guard let tab = Tab.own.first(where: { ownTabs[$0.rawValue] == nil }) else { return nil }
        ownTabs[tab.rawValue] = name
        return tab
    }

    func removeOwnTab(_ tab: Tab) {
        ownTabs[tab.rawValue] = nil
        layouts[tab.rawValue] = nil
    }

    private static func dials(_ names: [String]) -> [Tab]? {
        let tabs = names.compactMap(Tab.init)
        return tabs.count == 3 ? tabs : nil
    }

    /// Desk as it stands now, under a name.
    private func current(_ name: String) -> Setup {
        // A tab that only went back to its defaults is no difference.
        Setup(name: name, look: look.rawValue, palette: palette.rawValue, density: density.rawValue, hiddenTabs: hiddenTabs, ownTabs: ownTabs,
              cockpit: (cockpit ?? []).map(\.rawValue), layouts: layouts.filter { $0.value != TabPrefs() })
    }

    func isOn(_ setup: Setup) -> Bool { current(setup.name) == setup }

    /// Customise → Setups → Save. A name that is taken is saved over.
    func saveSetup(_ name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        guard !name.isEmpty else { return }
        if let index = setups.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) { setups[index] = current(name) } else { setups.append(current(name)) }
    }

    static let lastSetup = "The one before"

    /// What stood here and was never saved is kept as "The one before", so that a click loses nothing.
    func use(_ setup: Setup) {
        if !setups.contains(where: isOn) { saveSetup(Self.lastSetup) }
        look = Look(rawValue: setup.look) ?? look
        palette = Palette(rawValue: setup.palette) ?? palette
        density = Density(rawValue: setup.density) ?? density
        hiddenTabs = setup.hiddenTabs
        ownTabs = setup.ownTabs
        cockpit = Self.dials(setup.cockpit)
        layouts = setup.layouts
    }

    /// Restores the default layout and density (Customise → Reset). His own tabs keep their blocks.
    func resetLayout() {
        layouts = layouts.filter { Tab(rawValue: $0.key)?.isOwn == true }
        density = .compact
    }

    /// Customise: show or hide one section of a tab.
    func setHidden(_ hidden: Bool, section: String, tab: Tab) {
        var layout = layouts[tab.rawValue] ?? TabPrefs()
        if hidden { layout.hidden.insert(section) } else { layout.hidden.remove(section) }
        layouts[tab.rawValue] = layout
    }

    /// Customise: move a section up (-1) or down (+1) within `current`, the tab's present order.
    func move(_ section: String, by offset: Int, tab: Tab, current: [String]) {
        guard let index = current.firstIndex(of: section), current.indices.contains(index + offset) else { return }
        var order = current
        order.swapAt(index, index + offset)
        var layout = layouts[tab.rawValue] ?? TabPrefs()
        layout.order = order
        layouts[tab.rawValue] = layout
    }
}
