import XCTest
@testable import Desk

final class ShellTests: XCTestCase {
    func testTabsInShortcutOrder() {
        XCTAssertEqual(Tab.sidebar.compactMap(\.shortcut), Array(1...9))
        XCTAssertNil(Tab.finance.shortcut)
        XCTAssertNil(Tab.year.shortcut)
        XCTAssertTrue(Tab.own.allSatisfy { $0.shortcut == nil && $0.isOwn && Tab.sidebar.contains($0) })
        XCTAssertEqual(Tab.sidebar.filter { !$0.isOwn }.map(\.title),
                       ["Today", "Year", "Studying", "Projects", "Internship apps", "Uni apps", "Tutoring", "History", "Finance", "Health", "System"])
        XCTAssertEqual(Tab.portfolio.shortcut, 0)
    }

    func testEveryTabBelongsToOneSidebarGroup() {
        XCTAssertEqual(TabGroup.allCases.flatMap(\.tabs), Tab.sidebar)
    }
}
