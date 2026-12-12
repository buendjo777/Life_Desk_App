import SwiftUI
import DeskKit

/// Light, dark, or whatever the Mac is set to.
enum Appearance: String {
    case system, light, dark

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Where the reader is in the story, and how they chose to see it.
@MainActor
@Observable
final class Reader {
    let story: Story
    /// Drawing to an image: no motion, no scroll view, nothing saved.
    let isSnapshot: Bool
    var chapter: Chapter {
        didSet {
            if chapter != .icai { projectOpen = false }
            if chapter != .desk { deskOpen = false }
        }
    }
    /// The ICAI chapter: which project faces the reader, and whether its bench is open.
    var project: Int
    var projectOpen = false
    /// The Thesis chapter: which stop of the pipeline is on the bench.
    var station = 0
    /// The Desk chapter: the demo's clock, whether Desk fills the window, and which of its screens is on then.
    let demo: DemoClock
    var deskOpen = false
    var deskScreen = 0
    /// Where the demo's picture and the story's title stand in the window. Nothing is drawn from these until something grows out of them or lands on them.
    @ObservationIgnored var stage = CGRect.zero
    @ObservationIgnored var title = CGRect.zero
    /// The day the timeline marks as today. Fixed in snapshots, so they do not change overnight.
    let today: Date
    /// "Ask the story". Nil where the Mac has no AI of its own, and in tests and snapshots: the button is then not there.
    var asking: Asking?
    var askOpen = false
    /// False until the window is on screen, so the first scene plays its entrance too.
    var started = false
    /// Play the launch sequence before the first scene. Off unless AboutApp turns it on, so snapshots and tests never play it.
    var intro = false
    var palette: Palette {
        didSet { defaults?.set(palette.rawValue, forKey: Keys.palette) }
    }
    var appearance: Appearance {
        didSet { defaults?.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    @ObservationIgnored private let defaults: UserDefaults?

    private enum Keys {
        static let palette = "palette"
        static let appearance = "appearance"
    }

    init(story: Story, chapter: Chapter = .opening, isSnapshot: Bool = false, defaults: UserDefaults? = nil) {
        self.story = story
        self.chapter = chapter
        self.isSnapshot = isSnapshot
        self.defaults = defaults
        demo = DemoClock(steps: story.desk.demo.steps)
        // A snapshot shows the demo in the middle of a click.
        if isSnapshot { demo.jump(to: 3, part: 0.7) }
        today = isSnapshot ? Date(timeIntervalSince1970: 1_794_787_200) : Date()
        // The middle project faces the reader first, so there is one waiting on each side.
        project = story.icai.projects.count / 2
        palette = defaults?.string(forKey: Keys.palette).flatMap(Palette.init(rawValue:)) ?? .ember
        appearance = defaults?.string(forKey: Keys.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
    }

    /// 0 on the first scene, 1 on the last: what the backdrop's tide follows.
    var progress: Double {
        Double(chapter.rawValue) / Double(max(Chapter.allCases.count - 1, 1))
    }

    var isLast: Bool { chapter == Chapter.allCases.last }

    /// Turns the ICAI carousel; it stops at both ends.
    func turnProject(_ by: Int) {
        project = max(0, min(story.icai.projects.count - 1, project + by))
    }

    /// Steps inside Desk, on the screen the demo was showing.
    func openDesk() {
        deskScreen = story.desk.screens.firstIndex { $0.file == demo.shot().screen } ?? 0
        deskOpen = true
    }

    /// The next of Desk's own tabs, round and round.
    func turnScreen(_ by: Int) {
        let count = story.desk.screens.count
        deskScreen = (deskScreen + by + count) % count
    }

    func step(_ by: Int) {
        guard let target = Chapter(rawValue: chapter.rawValue + by) else { return }
        chapter = target
    }
}
