import XCTest
@testable import HeadPilotCore

final class SwitchPlannerTests: XCTestCase {
    typealias W = SwitchPlanner.Window
    typealias D = SwitchPlanner.Display

    let laptop = D(x: 0, y: 0, width: 1440, height: 900)
    let monitor = D(x: 1440, y: 0, width: 1920, height: 1080)
    // Laptop: Settings (left) and Chrome (right). Monitor: Notes (left) and Mail (right).
    let settings = W(id: 1, centerX: 360, centerY: 450)
    let chrome = W(id: 2, centerX: 1080, centerY: 450)
    let notes = W(id: 3, centerX: 1900, centerY: 500)
    let mail = W(id: 4, centerX: 2900, centerY: 500)
    var all: [W] { [settings, chrome, notes, mail] }

    private func go(_ mode: SwitchMode = .auto, from current: UInt32?, _ direction: Int,
                    displays: [D]? = nil, windows: [W]? = nil, skip: Bool = false,
                    mouse: (Double, Double) = (720, 450)) -> SwitchPlanner.Action {
        SwitchPlanner.decide(mode: mode, windows: windows ?? all, current: current, mouse: mouse,
                             displays: displays ?? [laptop, monitor], direction: direction, skipWindows: skip)
    }

    func testAutoMovesToNextWindowOnSameDisplay() {
        XCTAssertEqual(go(from: 1, 1), .window(id: 2))
    }

    func testAutoAtRightEdgeGoesToNextDisplaysLeftmostWindow() {
        XCTAssertEqual(go(from: 2, 1), .display(index: 1, window: 3))
    }

    func testAutoLeftFromMonitorEntersLaptopAtItsRightmostWindow() {
        XCTAssertEqual(go(from: 3, -1), .display(index: 0, window: 2))
    }

    func testAutoPastLastDisplayGoesToSpace() {
        XCTAssertEqual(go(from: 4, 1), .space)
        XCTAssertEqual(go(from: 1, -1), .space)
    }

    func testSingleDisplayEdgeGoesToSpace() {
        XCTAssertEqual(go(from: 2, 1, displays: [laptop], windows: [settings, chrome]), .space)
    }

    func testBigTurnSkipsRemainingWindows() {
        XCTAssertEqual(go(from: 1, 1, skip: true), .display(index: 1, window: 3))
        XCTAssertEqual(go(from: 1, 1, displays: [laptop], windows: [settings, chrome], skip: true), .space)
    }

    func testDisplaysOnlyMode() {
        XCTAssertEqual(go(.displays, from: 1, 1), .display(index: 1, window: 3))
        XCTAssertEqual(go(.displays, from: 3, 1), .nothing)
    }

    func testWindowsModeIgnoresOtherDisplays() {
        XCTAssertEqual(go(.windows, from: 1, 1), .window(id: 2))
        XCTAssertEqual(go(.windows, from: 2, 1), .space)
    }

    func testSpacesModeAlwaysSwitchesSpace() {
        XCTAssertEqual(go(.spaces, from: 1, 1), .space)
    }

    func testEmptyDisplayIsStillAStop() {
        // Nothing open on the monitor: arriving there focuses no window, but still moves there.
        XCTAssertEqual(go(from: 2, 1, windows: [settings, chrome]), .display(index: 1, window: nil))
    }

    func testNoFocusedWindowUsesCursor() {
        // Desktop focused, cursor between the two laptop windows.
        XCTAssertEqual(go(from: nil, 1, mouse: (720, 450)), .window(id: 2))
        XCTAssertEqual(go(from: nil, -1, mouse: (720, 450)), .window(id: 1))
    }
}
