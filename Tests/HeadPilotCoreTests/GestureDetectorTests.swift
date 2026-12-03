import XCTest
@testable import HeadPilotCore

/// Builds a synthetic 50 Hz motion stream from segments of constant rotation speed.
struct Motion {
    struct Segment { var duration: Double; var yaw = 0.0; var pitch = 0.0; var roll = 0.0 }

    static func run(_ segments: [Segment], detector: GestureDetector = GestureDetector()) -> [Gesture] {
        let dt = 1.0 / 50
        var t = 0.0, yaw = 0.0, pitch = 0.0, roll = 0.0
        var out: [Gesture] = []
        for seg in segments {
            let steps = Int((seg.duration / dt).rounded())
            for _ in 0..<steps {
                t += dt
                yaw += seg.yaw * dt; pitch += seg.pitch * dt; roll += seg.roll * dt
                let s = MotionSample(time: t, pitch: pitch, roll: roll, yaw: yaw,
                                     pitchRate: seg.pitch, rollRate: seg.roll, yawRate: seg.yaw)
                if let g = detector.feed(s) { out.append(g) }
            }
        }
        return out
    }

    static func still(_ d: Double) -> Segment { Segment(duration: d) }
}

final class GestureDetectorTests: XCTestCase {
    typealias S = Motion.Segment

    func testFlickLeftThenReturnGivesOneFlick() {
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.15, yaw: 4),     // ~34° fast turn left
            Motion.still(0.2),
            S(duration: 0.2, yaw: -3),     // coming back to center
            Motion.still(0.5),
        ])
        XCTAssertEqual(g, [.flickLeft])
    }

    func testFlickRight() {
        let g = Motion.run([Motion.still(0.5), S(duration: 0.15, yaw: -4), Motion.still(0.5)])
        XCTAssertEqual(g, [.flickRight])
    }

    func testTwoSeparateFlicks() {
        let g = Motion.run([
            Motion.still(0.5), S(duration: 0.15, yaw: 4), Motion.still(1.0),
            S(duration: 0.15, yaw: 4), Motion.still(0.5),
        ])
        XCTAssertEqual(g, [.flickLeft, .flickLeft])
    }

    func testFlickReportsHowFarTheHeadTurned() {
        let small = GestureDetector(), big = GestureDetector()
        XCTAssertEqual(Motion.run([Motion.still(0.5), S(duration: 0.1, yaw: -3), Motion.still(0.5)], detector: small),
                       [.flickRight])
        XCTAssertEqual(Motion.run([Motion.still(0.5), S(duration: 0.3, yaw: -3), Motion.still(0.5)], detector: big),
                       [.flickRight])
        let deg = 180 / Double.pi
        XCTAssertEqual(small.lastFlickAngle * deg, 17, accuracy: 3)   // 3 rad/s × 0.1 s ≈ 17°
        XCTAssertEqual(big.lastFlickAngle * deg, 52, accuracy: 4)     // 3 rad/s × 0.3 s ≈ 52°
    }

    func testSlowTurnIsIgnored() {
        let g = Motion.run([Motion.still(0.5), S(duration: 1.0, yaw: 1.0), Motion.still(0.5)])
        XCTAssertEqual(g, [])
    }

    func testLongFastTurnIsIgnored() {
        // Turning ~100° to look at someone: fast, but too long to be a flick.
        let g = Motion.run([Motion.still(0.5), S(duration: 0.6, yaw: 3), Motion.still(0.5)])
        XCTAssertEqual(g, [])
    }

    func testNodAfterStillness() {
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.12, pitch: -2.5),   // head down ~17°
            S(duration: 0.12, pitch: 2.5),    // and back up
            Motion.still(0.5),
        ])
        XCTAssertEqual(g, [.nod])
    }

    func testUpFirstNod() {
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.12, pitch: 2.5),    // chin up first
            S(duration: 0.12, pitch: -2.5),   // and back down
            Motion.still(0.5),
        ])
        XCTAssertEqual(g, [.nod])
    }

    func testDoubleNod() {
        let nod: [S] = [S(duration: 0.12, pitch: -2.5), S(duration: 0.12, pitch: 2.5)]
        let g = Motion.run([Motion.still(0.5)] + nod + [Motion.still(0.3)] + nod + [Motion.still(0.5)])
        XCTAssertEqual(g, [.nod, .nod])
    }

    func testNodWithoutStillnessIsIgnored() {
        // Head is wandering (e.g. talking) right before the nod.
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.6, yaw: 0.6, roll: 0.5),
            S(duration: 0.12, pitch: -2.5),
            S(duration: 0.12, pitch: 2.5),
            Motion.still(0.5),
        ])
        XCTAssertEqual(g, [])
    }

    func testNodWithoutStillnessCountsWhenGateDisabled() {
        var c = GestureConfig(); c.requireStillness = false
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.6, yaw: 0.6, roll: 0.5),
            S(duration: 0.12, pitch: -2.5),
            S(duration: 0.12, pitch: 2.5),
            Motion.still(0.5),
        ], detector: GestureDetector(config: c))
        XCTAssertEqual(g, [.nod])
    }

    func testLookingUpAndStayingIsNotANod() {
        let g = Motion.run([Motion.still(0.5), S(duration: 0.12, pitch: 2.5), Motion.still(1.0)])
        XCTAssertEqual(g, [])
    }

    func testBypassStillnessAllowsNodWhileMoving() {
        let d = GestureDetector()
        d.bypassStillness = true
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.6, yaw: 0.6, roll: 0.5),
            S(duration: 0.12, pitch: -2.5),
            S(duration: 0.12, pitch: 2.5),
            Motion.still(0.5),
        ], detector: d)
        XCTAssertEqual(g, [.nod])
    }

    func testLookingDownAndStayingIsNotANod() {
        let g = Motion.run([Motion.still(0.5), S(duration: 0.12, pitch: -2.5), Motion.still(1.0)])
        XCTAssertEqual(g, [])
    }

    func testTiltRightAndBack() {
        let g = Motion.run([
            Motion.still(0.5),
            S(duration: 0.15, roll: 2.0),
            S(duration: 0.15, roll: -2.0),
            Motion.still(0.5),
        ])
        XCTAssertEqual(g, [.tiltRight])
    }

    func testInvertYawSwapsDirection() {
        var c = GestureConfig(); c.invertYaw = true
        let g = Motion.run([Motion.still(0.5), S(duration: 0.15, yaw: 4), Motion.still(0.5)],
                           detector: GestureDetector(config: c))
        XCTAssertEqual(g, [.flickRight])
    }

    func testLowSensitivityIgnoresGentleFlick() {
        let gentle: [S] = [Motion.still(0.5), S(duration: 0.15, yaw: 2.6), Motion.still(0.5)]
        XCTAssertEqual(Motion.run(gentle, detector: GestureDetector(config: .preset(.medium))), [.flickLeft])
        XCTAssertEqual(Motion.run(gentle, detector: GestureDetector(config: .preset(.low))), [])
    }
}
