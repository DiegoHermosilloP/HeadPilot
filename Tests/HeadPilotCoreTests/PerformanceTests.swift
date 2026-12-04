import XCTest
@testable import HeadPilotCore

/// How much CPU the per-reading work costs. AirPods deliver roughly 25–50 readings per second.
final class PerformanceTests: XCTestCase {
    func testPerReadingCost() {
        // 10 minutes of synthetic head movement at 50 Hz: flicks, nods and wandering.
        var samples: [MotionSample] = []
        var yaw = 0.0, pitch = 0.0, roll = 0.0
        for i in 0..<(50 * 600) {
            let t = Double(i) / 50
            let yr = 2.5 * sin(t * 1.7) * (sin(t * 0.3) > 0.6 ? 1 : 0.1)
            let pr = 1.2 * sin(t * 2.3) * (cos(t * 0.21) > 0.7 ? 1 : 0.1)
            let rr = 0.3 * sin(t * 0.9)
            yaw += yr / 50; pitch += pr / 50; roll += rr / 50
            samples.append(MotionSample(time: t, pitch: pitch, roll: roll, yaw: yaw,
                                        pitchRate: pr, rollRate: rr, yawRate: yr))
        }

        let detector = GestureDetector(config: .forLevel(100))
        var relative = PointerMapper()
        var absolute = AbsolutePointerMapper()
        absolute.calibrate(yaw: 0, pitch: 0)
        var lock = DwellLock()

        let start = DispatchTime.now().uptimeNanoseconds
        var sink = 0.0
        for s in samples {
            _ = detector.feed(s)
            let d = relative.delta(for: s)
            let p = absolute.position(for: s, in: (0, 0, 1440, 900))!
            lock.feed(.init(x: p.x, y: p.y), time: s.time)
            sink += d.dx + p.y
        }
        let ns = Double(DispatchTime.now().uptimeNanoseconds - start)
        let perReading = ns / Double(samples.count) / 1000
        let cpuAt50Hz = perReading * 50 / 1_000_000 * 100
        print(String(format: "PERF: %.2f µs per reading → %.4f%% of one core at 50 readings/s (sink %.0f)",
                     perReading, cpuAt50Hz, sink))
        XCTAssertLessThan(cpuAt50Hz, 0.5, "Gesture work should stay well under 0.5% CPU")
    }
}
