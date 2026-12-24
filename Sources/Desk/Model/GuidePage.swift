/// A page of the pop-up that holds the whole quant plan: a goal, a part of the plan that Desk draws itself, or one of his notes.
enum GuidePage: Hashable {
    case goal(String)
    /// Every week, with one of them open.
    case weeks(Int?)
    case progress, projects, tests, firms
    /// A note by its path, open at one of its headings.
    case note(String, at: String? = nil)

    /// The notes it is drawn from, by their titles.
    var notes: [String] {
        switch self {
        case .goal, .note: []
        case .weeks: ["Week by week"]
        case .progress: ["Progress"]
        case .projects: ["Projects"]
        case .tests: ["Tests", "Test log"]
        case .firms: ["Firms and dates"]
        }
    }

    /// The same page, whatever stands open on it.
    func isSame(as other: GuidePage) -> Bool {
        switch (self, other) {
        case (.weeks, .weeks): true
        case (.note(let one, _), .note(let two, _)): one == two
        default: self == other
        }
    }
}
