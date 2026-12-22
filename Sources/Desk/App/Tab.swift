import SwiftUI

/// The sidebar tabs, plus the Portfolio screen (⌘0).
enum Tab: String, CaseIterable, Identifiable, Codable {
    case today, year, studying, projects, internships, uni, tutoring, history, finance, health, system, portfolio
    /// Jose's own tabs. Their names, blocks and gauge are in the preferences.
    case own1, own2, own3

    static let own: [Tab] = [.own1, .own2, .own3]
    var isOwn: Bool { Self.own.contains(self) }

    /// The tabs shown in the sidebar.
    static let sidebar: [Tab] = [.today, .year, .studying, .own1, .own2, .own3, .projects, .internships, .uni, .tutoring, .history, .finance, .health, .system]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .year: "Year"
        case .own1, .own2, .own3: "My tab"
        case .studying: "Studying"
        case .projects: "Projects"
        case .internships: "Internship apps"
        case .uni: "Uni apps"
        case .tutoring: "Tutoring"
        case .history: "History"
        case .finance: "Finance"
        case .health: "Health"
        case .system: "System"
        case .portfolio: "Portfolio"
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .year: "circle.dotted"
        case .own1, .own2, .own3: "square.grid.2x2"
        case .studying: "book.closed"
        case .projects: "square.stack.3d.up"
        case .internships: "briefcase"
        case .uni: "graduationcap"
        case .tutoring: "person.2"
        case .history: "chart.bar.xaxis"
        case .finance: "creditcard"
        case .health: "heart"
        case .system: "cpu"
        case .portfolio: "rectangle.on.rectangle.angled"
        }
    }

    var accent: Accent {
        switch self {
        case .today, .year, .own1, .own2, .own3: .focus
        case .studying: .caution
        case .projects: .focus
        case .internships: .caution
        case .uni: .info
        case .tutoring: .caution
        case .history: .info
        case .finance: .good
        case .health: .good
        case .system, .portfolio: .deep
        }
    }

    /// The tabs a person may switch off. Today always stays; Finance and Health appear with their data.
    static let optional: [Tab] = [.year, .studying, .projects, .internships, .uni, .tutoring, .history, .system]
    /// What a new desk starts with, until the person chooses.
    static let starter: Set<Tab> = [.studying, .projects]

    /// One line for Setup and Customise: what the tab is for.
    var blurb: String {
        switch self {
        case .today: "Your day at a glance"
        case .year: "Every day of the year, and where the money goes"
        case .own1, .own2, .own3: "Your own blocks"
        case .studying: "An exam, a study plan, past papers"
        case .projects: "Projects and their next step"
        case .internships: "Job and internship applications"
        case .uni: "University applications and contacts"
        case .tutoring: "Students, lessons and payments"
        case .history: "What tutoring earned, by month"
        case .finance: "What came in and went out of the bank"
        case .health: "Training sessions"
        case .system: "Runs of a nightly Claude agent"
        case .portfolio: "The showcase"
        }
    }

    /// The ⌘ number: 1 to 9 in the bar, 0 for Portfolio. Tabs that came later have none, so the others kept theirs.
    var shortcut: Int? {
        if self == .portfolio { return 0 }
        return Tab.sidebar.filter { $0 != .finance && $0 != .year && !$0.isOwn }.firstIndex(of: self).map { $0 + 1 }
    }
}

/// The sidebar groups (DESIGN.md, "Sidebar").
enum TabGroup: String, CaseIterable, Identifiable {
    case focus = "Focus", own = "Yours", pipeline = "Pipeline", life = "Life", machine = "Machine"

    var id: String { rawValue }

    var tabs: [Tab] {
        switch self {
        case .focus: [.today, .year, .studying]
        case .own: Tab.own
        case .pipeline: [.projects, .internships, .uni]
        case .life: [.tutoring, .history, .finance, .health]
        case .machine: [.system]
        }
    }
}
