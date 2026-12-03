import XCTest
@testable import HeadPilotCore

final class StripTests: XCTestCase {
    typealias I = Strip.Item
    // Left (id 3), middle (id 1), right (id 2)
    let row = [I(id: 1, centerX: 700), I(id: 2, centerX: 1200), I(id: 3, centerX: 200)]

    func testMovesToNeighbour() {
        XCTAssertEqual(Strip.step(items: row, current: 1, fromX: 0, direction: 1), .window(id: 2))
        XCTAssertEqual(Strip.step(items: row, current: 1, fromX: 0, direction: -1), .window(id: 3))
    }

    func testRightMostThenRightGoesPastEdge() {
        XCTAssertEqual(Strip.step(items: row, current: 2, fromX: 0, direction: 1), .pastEdge)
        XCTAssertEqual(Strip.step(items: row, current: 3, fromX: 0, direction: -1), .pastEdge)
    }

    func testStackedWindowsWalkOnceThenLeave() {
        // Two maximized windows with the same center: a right flick visits the other one, then leaves.
        let stacked = [I(id: 9, centerX: 720), I(id: 4, centerX: 720)]
        XCTAssertEqual(Strip.step(items: stacked, current: 4, fromX: 0, direction: 1), .window(id: 9))
        XCTAssertEqual(Strip.step(items: stacked, current: 9, fromX: 0, direction: 1), .pastEdge)
        XCTAssertEqual(Strip.step(items: stacked, current: 9, fromX: 0, direction: -1), .window(id: 4))
    }

    func testSingleWindowGoesPastEdge() {
        XCTAssertEqual(Strip.step(items: [I(id: 5, centerX: 720)], current: 5, fromX: 0, direction: 1), .pastEdge)
    }

    func testNoFocusedWindowUsesCursorSide() {
        XCTAssertEqual(Strip.step(items: row, current: nil, fromX: 900, direction: 1), .window(id: 2))
        XCTAssertEqual(Strip.step(items: row, current: nil, fromX: 900, direction: -1), .window(id: 1))
        XCTAssertEqual(Strip.step(items: row, current: nil, fromX: 1300, direction: 1), .pastEdge)
    }

    func testEntryFromEitherSide() {
        XCTAssertEqual(Strip.entry(items: row, direction: 1), 3)    // arriving from the left: left-most
        XCTAssertEqual(Strip.entry(items: row, direction: -1), 2)   // arriving from the right: right-most
        XCTAssertNil(Strip.entry(items: [], direction: 1))
    }
}
