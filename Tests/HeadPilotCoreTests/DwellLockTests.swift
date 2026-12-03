import XCTest
@testable import HeadPilotCore

final class DwellLockTests: XCTestCase {
    typealias P = DwellLock.Point

    /// Feeds a constant position from `from` to `to` seconds at 50 Hz.
    private func hold(_ lock: inout DwellLock, at p: P, from: Double, to: Double) {
        var t = from
        while t <= to { lock.feed(p, time: t); t += 0.02 }
    }

    func testRestingLocksAfterDwell() {
        var lock = DwellLock(dwell: 0.8)
        hold(&lock, at: P(x: 100, y: 100), from: 0, to: 0.5)
        XCTAssertFalse(lock.isHeld)
        hold(&lock, at: P(x: 102, y: 101), from: 0.52, to: 1.0)
        XCTAssertTrue(lock.isHeld)
        XCTAssertEqual(lock.locked, P(x: 100, y: 100))
    }

    func testSlightDriftKeepsLockAndClicksLockedSpot() {
        var lock = DwellLock(dwell: 0.8, slack: 60)
        hold(&lock, at: P(x: 100, y: 100), from: 0, to: 1.0)
        hold(&lock, at: P(x: 140, y: 110), from: 1.02, to: 1.3)   // drifted ~41 px
        XCTAssertTrue(lock.isHeld)
        XCTAssertEqual(lock.target(forGestureStartingAt: 1.3), P(x: 100, y: 100))
    }

    func testNodThatMovesCursorAwayStillClicksLockedSpot() {
        var lock = DwellLock(dwell: 0.8, slack: 60)
        hold(&lock, at: P(x: 100, y: 100), from: 0, to: 1.0)
        // The nod starts at 1.0 and drags the cursor 200 px down.
        hold(&lock, at: P(x: 100, y: 300), from: 1.04, to: 1.3)
        XCTAssertFalse(lock.isHeld)
        XCTAssertEqual(lock.target(forGestureStartingAt: 1.0), P(x: 100, y: 100))
    }

    func testMovingAwayFirstReleasesLock() {
        var lock = DwellLock(dwell: 0.8, slack: 60)
        hold(&lock, at: P(x: 100, y: 100), from: 0, to: 1.0)
        hold(&lock, at: P(x: 400, y: 100), from: 1.02, to: 1.2)   // steered elsewhere
        XCTAssertNil(lock.target(forGestureStartingAt: 1.6))
    }

    func testNoLockWithoutResting() {
        var lock = DwellLock(dwell: 0.8)
        var t = 0.0
        for i in 0..<60 { lock.feed(P(x: Double(i) * 30, y: 100), time: t); t += 0.02 }
        XCTAssertNil(lock.target(forGestureStartingAt: t))
    }

    func testRestingSomewhereNewMovesTheLock() {
        var lock = DwellLock(dwell: 0.8, slack: 60)
        hold(&lock, at: P(x: 100, y: 100), from: 0, to: 1.0)
        hold(&lock, at: P(x: 500, y: 300), from: 1.02, to: 2.0)
        XCTAssertEqual(lock.target(forGestureStartingAt: 2.0), P(x: 500, y: 300))
    }
}
