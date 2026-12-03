import XCTest
@testable import HeadPilotCore

final class PointerMapperTests: XCTestCase {
    /// Feeds a constant rotation for `duration` seconds at 50 Hz and returns the total cursor travel.
    private func travel(yawRate: Double = 0, pitchRate: Double = 0, duration: Double = 0.5,
                        config: PointerConfig = PointerConfig()) -> (dx: Double, dy: Double) {
        var m = PointerMapper(config: config)
        var dx = 0.0, dy = 0.0
        for i in 0...Int(duration * 50) {
            let d = m.delta(for: MotionSample(time: Double(i) / 50, pitchRate: pitchRate, yawRate: yawRate))
            dx += d.dx; dy += d.dy
        }
        return (dx, dy)
    }

    func testTurningRightMovesCursorRight() {
        let t = travel(yawRate: -1.0)
        XCTAssertGreaterThan(t.dx, 100)
        XCTAssertEqual(t.dy, 0, accuracy: 0.001)
    }

    func testLookingDownMovesCursorDown() {
        let t = travel(pitchRate: -1.0)
        XCTAssertGreaterThan(t.dy, 100)
        XCTAssertEqual(t.dx, 0, accuracy: 0.001)
    }

    func testTinyWobbleInsideDeadZoneDoesNothing() {
        let t = travel(yawRate: 0.08, pitchRate: -0.1)
        XCTAssertEqual(t.dx, 0, accuracy: 0.001)
        XCTAssertEqual(t.dy, 0, accuracy: 0.001)
    }

    func testHigherSpeedMovesFurther() {
        var fast = PointerConfig(); fast.speed = 2800
        XCTAssertGreaterThan(travel(yawRate: -1, config: fast).dx, travel(yawRate: -1).dx * 1.8)
    }

    func testInvertX() {
        var c = PointerConfig(); c.invertX = true
        XCTAssertLessThan(travel(yawRate: -1, config: c).dx, -100)
    }
}

final class SensitivityLevelTests: XCTestCase {
    func testPresetsMatchTheirLevels() {
        XCTAssertEqual(GestureConfig.preset(.medium), GestureConfig())
        XCTAssertEqual(Sensitivity.matching(level: 80), .high)
        XCTAssertNil(Sensitivity.matching(level: 70))
    }

    func testHigherLevelLowersThresholds() {
        XCTAssertLessThan(GestureConfig.forLevel(90).flickRate, GestureConfig.forLevel(20).flickRate)
        XCTAssertEqual(GestureConfig.forLevel(60).flickRate, 2.5, accuracy: 0.0001)
        XCTAssertEqual(GestureConfig.forLevel(100).flickRate, GestureConfig.gentlest.flickRate, accuracy: 0.0001)
        // Monotonic all the way up.
        var last = Double.infinity
        for level in stride(from: 0.0, through: 100, by: 5) {
            let r = GestureConfig.forLevel(level).flickRate
            XCTAssertLessThan(r, last)
            last = r
        }
    }
}

final class AbsolutePointerTests: XCTestCase {
    let screen = (x: 0.0, y: 0.0, width: 1440.0, height: 900.0)

    private func mapper() -> AbsolutePointerMapper {
        var c = AbsolutePointerConfig(); c.smoothing = 0
        var m = AbsolutePointerMapper(config: c)
        m.calibrate(yaw: 0.5, pitch: -0.2)
        return m
    }

    func testUncalibratedGivesNothing() {
        var m = AbsolutePointerMapper()
        XCTAssertNil(m.position(for: MotionSample(time: 0), in: screen))
    }

    func testNeutralIsScreenCenter() {
        var m = mapper()
        let p = m.position(for: MotionSample(time: 0, pitch: -0.2, yaw: 0.5), in: screen)!
        XCTAssertEqual(p.x, 720, accuracy: 0.01)
        XCTAssertEqual(p.y, 450, accuracy: 0.01)
    }

    func testTurningRightByRangeReachesRightEdge() {
        var m = mapper()
        let right = 0.5 - AbsolutePointerConfig().rangeX
        let p = m.position(for: MotionSample(time: 0, pitch: -0.2, yaw: right), in: screen)!
        XCTAssertEqual(p.x, 1440, accuracy: 0.01)
    }

    func testLookingDownMovesDown() {
        var m = mapper()
        let p = m.position(for: MotionSample(time: 0, pitch: -0.3, yaw: 0.5), in: screen)!
        XCTAssertGreaterThan(p.y, 450)
    }

    func testYawWrapsAroundPi() {
        var c = AbsolutePointerConfig(); c.smoothing = 0
        var m = AbsolutePointerMapper(config: c)
        m.calibrate(yaw: .pi - 0.01, pitch: 0)
        // Crossing from +179.4° to -179.4° is a tiny left turn, not a full spin.
        let p = m.position(for: MotionSample(time: 0, yaw: -.pi + 0.01), in: screen)!
        XCTAssertLessThan(p.x, 720)
        XCTAssertGreaterThan(p.x, 600)
    }

    func testCalibrateFromSamplesAveragesAngles() {
        var m = AbsolutePointerMapper()
        m.calibrate(from: [MotionSample(time: 0, pitch: 0.1, yaw: 0.2), MotionSample(time: 0.1, pitch: 0.3, yaw: 0.4)])
        XCTAssertEqual(m.neutral!.yaw, 0.3, accuracy: 0.001)
        XCTAssertEqual(m.neutral!.pitch, 0.2, accuracy: 0.001)
    }
}
