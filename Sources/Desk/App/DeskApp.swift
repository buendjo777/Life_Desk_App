import SwiftUI

struct DeskApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store: Store

    init() {
        let store = Store(prefs: Preferences(defaults: .standard), calendar: EventKitCalendar(), garmin: GarminExport.file)
        // Desk syncs the moment it opens: GitHub is asked before the window is drawn.
        store.sync()
        _store = State(initialValue: store)
    }

    var body: some Scene {
        Window("Desk", id: "main") {
            RootView()
                .environment(store)
                .frame(minWidth: Theme().minWindow.width, minHeight: Theme().minWindow.height)
                .fitsScreen()
                .onAppear { delegate.store = store }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(Theme().designSize)
        .commands { DeskCommands(store: store) }

        Settings {
            SettingsView().platform(store)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: Store?

    /// A tick made while a sync runs is still in memory, and a note that changed is not on GitHub yet: quitting waits a moment.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store, store.hasUnfinishedWork || store.hasUnsentNotes else { return .terminateNow }
        Task {
            await store.finishBeforeQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Outside its bundle (swift run) macOS does not treat it as an app yet. In the bundle it comes forward by itself,
        // and stays behind when it was opened in the background, as a login item is.
        guard Bundle.main.bundleIdentifier == nil else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Menu commands: ⌘1–⌘9 switch tabs (⌘0 Portfolio), ⌘R syncs and reads the Classes note, ⌘F searches,
/// View → Customise….
struct DeskCommands: Commands {
    let store: Store

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(after: .sidebar) {
            Button("Customise…") { store.showCustomise.toggle() }.keyboardShortcut("k", modifiers: .command)
            Menu("Add a Block") { BlockList(store: store, tab: store.tab) }.disabled(!store.visibleTabs.contains(store.tab))
            Divider()
            Button("Sync Now") { store.syncNow() }.keyboardShortcut("r", modifiers: .command)
            Button("Cockpit") { store.showCockpit.toggle() }.keyboardShortcut("d", modifiers: .command)
            if !store.prefs.setups.isEmpty {
                Menu("Setup") { ForEach(store.prefs.setups) { setup in Button(setup.name) { store.use(setup) } } }
            }
            Button("Find or Ask") { store.search() }.keyboardShortcut("f", modifiers: .command)
            Divider()
        }
        CommandMenu("Go") {
            ForEach(store.visibleTabs) { tab in
                Button(store.prefs.title(tab)) { store.show(tab) }
                    .keyboardShortcut(tab.shortcut.map { KeyboardShortcut(KeyEquivalent(Character(String($0))), modifiers: .command) })
            }
            Divider()
            Button(Tab.portfolio.title) { store.show(.portfolio) }
                .keyboardShortcut("0", modifiers: .command)
        }
    }
}
