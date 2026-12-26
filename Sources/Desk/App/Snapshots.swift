import SwiftUI

/// `Desk --render-snapshots <dir>`: every tab, light and dark, at the design size (SPEC "Verification").
@MainActor
enum Snapshots {
    static func run(directory: String) {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for tab in Tab.allCases where !tab.isOwn {
                for scheme in [ColorScheme.light, .dark] {
                    let store = desk()
                    store.tab = tab
                    let name = "\(tab.rawValue)-\(scheme == .dark ? "dark" : "light").png"
                    try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent(name))
                }
            }
            // One extra pair with the inspector open, to check the panel and the Markdown view.
            for scheme in [ColorScheme.light, .dark] {
                let store = desk()
                store.tab = .projects
                if let project = store.d.projects(.active).first { store.open(.project(project.path)) }
                try render(RootView().environment(store), scheme: scheme,
                           to: folder.appendingPathComponent("inspector-\(scheme == .dark ? "dark" : "light").png"))
            }
            // The Customise drawer over Today, then Comfortable density on the Today tab behind it for comparison.
            for scheme in [ColorScheme.light, .dark] {
                let store = desk()
                store.showCustomise = true
                try render(RootView().environment(store), scheme: scheme,
                           to: folder.appendingPathComponent("customise-\(scheme == .dark ? "dark" : "light").png"))
                store.showCustomise = false
                store.prefs.density = .comfortable
                try render(RootView().environment(store), scheme: scheme,
                           to: folder.appendingPathComponent("comfortable-\(scheme == .dark ? "dark" : "light").png"))
            }
            // Tutoring with this month opened, and one message for the two months a family has not paid.
            for scheme in [ColorScheme.light, .dark] {
                let store = desk()
                store.tab = .tutoring
                store.quantFolds["tutoring.early.\(store.d.currentMonth)"] = true
                if let late = store.d.waitingForPayment.first(where: { !store.d.otherInvoices($0).isEmpty }), let next = store.d.otherInvoices(late).last {
                    store.open(.message(next.id, reminder: false, merged: true))
                }
                try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent("message-\(scheme == .dark ? "dark" : "light").png"))
            }
            // Search, with a few results.
            for scheme in [ColorScheme.light, .dark] {
                let store = desk()
                store.showSearch = true
                store.query = "alpine"
                try render(RootView().environment(store), scheme: scheme,
                           to: folder.appendingPathComponent("search-\(scheme == .dark ? "dark" : "light").png"))
            }
            // An answer, the cockpit, and a tab of his own with blocks from four others.
            for scheme in [ColorScheme.light, .dark] {
                let name = scheme == .dark ? "dark" : "light", store = desk()
                store.showSearch = true
                store.query = "how much did I spend on food last month"
                try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent("ask-\(name).png"))
                store.showSearch = false
                store.showCockpit = true
                try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent("cockpit-\(name).png"))
                store.showCockpit = false
                store.prefs.ownTabs = [Tab.own1.rawValue: "Exam week"]
                store.prefs.setGauge(.studying, on: .own1)
                for (block, slot) in [("study.parts", DeskSection.Slot.lead), ("study.target", .side), ("today.three", .main), ("health.nights", .main), ("today.timeline", .rail)] {
                    store.prefs.place(block, at: slot, tab: .own1)
                }
                store.show(.own1)
                try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent("own-\(name).png"))
            }
            // Studying when the exam is over and the quant plan leads it, with most of the weeks before ticked. Then the pop-up, page by page.
            for scheme in [ColorScheme.light, .dark] {
                let name = scheme == .dark ? "dark" : "light", store = desk(on: "2026-12-01T08:12:00+01:00")
                store.tab = .studying
                if otherVault == nil {
                    let skipped = ["w01-b", "w02-d", "w04-d", "w05-b", "w05-c", "w05-d", "w05-e"]
                    for item in store.d.quant?.weeks.prefix(store.d.quantNow + 1).flatMap(\.items) ?? [] where item.kind != .extra && !skipped.contains(item.id) { store.setQuant(item, done: true) }
                    if let goal = store.quantGoal, goal.steps.count > 1 {
                        store.setQuantStep(0, of: goal, done: true)
                        store.hand = { _ in }
                        goal.steps[1].links.first.map { store.openQuant($0, of: goal) }
                    }
                }
                try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent("quant-\(name).png"))
                // The exam that is over, opened at the foot of the page: only a tall window shows it.
                store.quantFolds[FinishedExam.fold] = true
                try render(RootView().environment(store), scheme: scheme, size: CGSize(width: Theme().designSize.width, height: 2400), to: folder.appendingPathComponent("quant-exam-\(name).png"))
                store.quantFolds[FinishedExam.fold] = nil
                // `SNAPSHOT_GUIDE=w02-a,Quant library#Coding` draws those goals and notes besides.
                let more = ProcessInfo.processInfo.environment["SNAPSHOT_GUIDE"]?.split(separator: ",").map(String.init) ?? []
                let pages = [store.quantGoal].compactMap { $0 }.map { (title: "goal", page: GuidePage.goal($0.id)) } + store.d.guidePages
                    + more.map { (title: "x \($0)", page: store.d.quantItem($0) == nil ? store.d.guidePage(named: $0) ?? .progress : .goal($0)) }
                for (title, page) in pages {
                    store.guide = page == .weeks(nil) ? .weeks(store.d.quantNow) : page
                    try render(RootView().environment(store), scheme: scheme, to: folder.appendingPathComponent("guide-\(title.lowercased().replacingOccurrences(of: " ", with: "-"))-\(name).png"))
                }
            }
            // The Welcome screen a new person sees on first launch.
            for scheme in [ColorScheme.light, .dark] {
                let store = desk()
                store.showWelcome = true
                for step in 0..<WelcomeView.steps {
                    store.welcomeStep = step
                    try render(RootView().environment(store), scheme: scheme,
                               to: folder.appendingPathComponent("welcome-\(step + 1)-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
            print("Rendered \(drawn) snapshots to \(folder.path)")
        } catch {
            FileHandle.standardError.write(Data("Snapshot failed: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    /// The demo desk. `SNAPSHOT_PALETTE=oxblood` draws it in another colourway, `SNAPSHOT_LOOK=glass` in the earlier look,
    /// `SNAPSHOT_DENSITY=comfortable` with more room, `SNAPSHOT_VAULT=<folder>` from other notes than the demo's and
    /// `SNAPSHOT_DAY=<time>` on another day.
    private static func desk(on day: String? = nil) -> Store {
        let store = Store(isSnapshot: true, demoVault: otherVault ?? DemoVault.url, demoDay: ProcessInfo.processInfo.environment["SNAPSHOT_DAY"] ?? day)
        if let palette = ProcessInfo.processInfo.environment["SNAPSHOT_PALETTE"].flatMap(Palette.init(rawValue:)) { store.prefs.palette = palette }
        if let density = ProcessInfo.processInfo.environment["SNAPSHOT_DENSITY"].flatMap(Density.init(rawValue:)) { store.prefs.density = density }
        if let look = ProcessInfo.processInfo.environment["SNAPSHOT_LOOK"].flatMap(Look.init(rawValue:)) { store.prefs.look = look }
        return store
    }

    private static let otherVault = ProcessInfo.processInfo.environment["SNAPSHOT_VAULT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    private static var drawn = 0

    /// `SNAPSHOT_ONLY=year,ask-dark` draws just the pictures whose names begin so.
    private static let only = ProcessInfo.processInfo.environment["SNAPSHOT_ONLY"]?.split(separator: ",").map(String.init)

    static func render(_ view: some View, scheme: ColorScheme, size: CGSize = Theme().designSize, to url: URL) throws {
        if let only, !only.contains(where: url.lastPathComponent.hasPrefix) { return }
        try Snapshot.render(view, scheme: scheme, size: size, to: url)
        drawn += 1
    }
}
