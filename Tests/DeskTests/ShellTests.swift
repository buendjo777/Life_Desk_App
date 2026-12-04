import XCTest
@testable import Desk

final class ShellTests: XCTestCase {
    func testTabsInShortcutOrder() {
        XCTAssertEqual(Tab.sidebar.compactMap(\.shortcut), Array(1...9))
        XCTAssertNil(Tab.finance.shortcut)
        XCTAssertEqual(Tab.sidebar.map(\.title),
                       ["Today", "Studying", "Projects", "Internship apps", "Uni apps", "Tutoring", "History", "Finance", "Health", "System"])
        XCTAssertEqual(Tab.portfolio.shortcut, 0)
    }

    func testEveryTabBelongsToOneSidebarGroup() {
        XCTAssertEqual(TabGroup.allCases.flatMap(\.tabs), Tab.sidebar)
    }
}
