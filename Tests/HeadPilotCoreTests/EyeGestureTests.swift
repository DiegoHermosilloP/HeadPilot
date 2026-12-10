import XCTest
@testable import HeadPilotCore

final class EyeGestureTests: XCTestCase {
    /// 30 fps segments of (duration, left openness, right openness), as fractions of an open eye.
    private func run(_ segments: [(Double, Double, Double)], config: EyeGestureConfig = EyeGestureConfig()) -> [EyeGesture] {
        let d = EyeGestureDetector(config: config)
        let open = 0.32                     // a typical raw eye aspect ratio
        var t = 0.0, out: [EyeGesture] = []
        for (duration, l, r) in [(1.0, 1.0, 1.0)] + segments {   // a second of open eyes to learn from
            for _ in 0..<Int((duration * 30).rounded()) {
                t += 1.0 / 30
                if let g = d.feed(EyeSample(time: t, left: open * l, right: open * r)) { out.append(g) }
            }
        }
        return out
    }

    private func kinds(_ g: [EyeGesture]) -> [String] {
        g.map {
            switch $0 {
            case .longBlink: return "long"
            case .wink(let left, _): return left ? "winkL" : "winkR"
            }
        }
    }

    func testNaturalBlinksAreIgnored() {
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (0.15, 0.1, 0.1), (0.8, 1, 1), (0.25, 0.1, 0.1), (1, 1, 1)])), [])
    }

    func testNaturalDoubleBlinkIsIgnored() {
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (0.12, 0.1, 0.1), (0.15, 1, 1), (0.12, 0.1, 0.1), (1, 1, 1)])), [])
    }

    func testLongBlinkClicks() {
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (0.7, 0.1, 0.1), (0.5, 1, 1)])), ["long"])
    }

    func testRestingEyesIsNotAClick() {
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (4.0, 0.1, 0.1), (0.5, 1, 1)])), [])
    }

    func testLookingDownAndSquintingIsNotAClick() {
        // Lids drop to ~60% when looking at the keyboard: not "closed".
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (1.0, 0.6, 0.6), (0.5, 1, 1)])), [])
    }

    func testWinksOnlyWhenEnabled() {
        let wink: [(Double, Double, Double)] = [(0.5, 1, 1), (0.5, 0.1, 1), (0.5, 1, 1)]
        XCTAssertEqual(kinds(run(wink)), [])
        var c = EyeGestureConfig(); c.winksEnabled = true
        XCTAssertEqual(kinds(run(wink, config: c)), ["winkL"])
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (0.5, 1, 0.1), (0.5, 1, 1)], config: c)), ["winkR"])
    }

    func testShortWinkIsIgnored() {
        var c = EyeGestureConfig(); c.winksEnabled = true
        XCTAssertEqual(kinds(run([(0.5, 1, 1), (0.15, 0.1, 1), (0.5, 1, 1)], config: c)), [])
    }

    func testWinkThatTurnsIntoBlinkIsALongBlinkNotAWink() {
        var c = EyeGestureConfig(); c.winksEnabled = true
        let g = kinds(run([(0.5, 1, 1), (0.2, 0.1, 1), (0.5, 0.1, 0.1), (0.5, 1, 1)], config: c))
        XCTAssertEqual(g, ["long"])
    }

    func testFaceLostCancels() {
        let d = EyeGestureDetector()
        var t = 0.0
        for _ in 0..<30 { t += 1.0 / 30; _ = d.feed(EyeSample(time: t, left: 0.32, right: 0.32)) }
        for _ in 0..<10 { t += 1.0 / 30; _ = d.feed(EyeSample(time: t, left: 0.03, right: 0.03)) }
        for _ in 0..<10 { t += 1.0 / 30; _ = d.feed(EyeSample(time: t, left: nil, right: nil)) }
        var got: EyeGesture?
        for _ in 0..<10 { t += 1.0 / 30; got = got ?? d.feed(EyeSample(time: t, left: 0.32, right: 0.32)) }
        XCTAssertNil(got)
    }

    func testProgressRisesWhileEyesClosed() {
        let d = EyeGestureDetector()
        var t = 0.0
        for _ in 0..<30 { t += 1.0 / 30; _ = d.feed(EyeSample(time: t, left: 0.32, right: 0.32)) }
        for _ in 0..<8 { t += 1.0 / 30; _ = d.feed(EyeSample(time: t, left: 0.03, right: 0.03)) }
        XCTAssertGreaterThan(d.progress, 0.3)
        XCTAssertLessThan(d.progress, 1)
    }
}
