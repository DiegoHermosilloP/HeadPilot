import XCTest
@testable import HeadPilotCore

/// Replays a real recording (made with "Record Motion for Tuning", ⌃⌥R) through the detector
/// at several sensitivity levels. Skipped unless HEADPILOT_RECORDING points at a CSV file:
///
///     HEADPILOT_RECORDING=~/Library/Logs/HeadPilot-recording.csv swift test --filter RecordingReplay
final class RecordingReplayTests: XCTestCase {
    func testReplayRecording() throws {
        guard let path = ProcessInfo.processInfo.environment["HEADPILOT_RECORDING"] else {
            throw XCTSkip("Set HEADPILOT_RECORDING to a recording CSV to run this.")
        }
        let text = try String(contentsOfFile: (path as NSString).expandingTildeInPath, encoding: .utf8)
        let samples: [MotionSample] = text.split(separator: "\n").dropFirst().compactMap { line in
            let f = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 7, let v = Optional(f.prefix(7).compactMap(Double.init)), v.count == 7 else { return nil }
            return MotionSample(time: v[0], pitch: v[2], roll: v[3], yaw: v[1],
                                pitchRate: v[5], rollRate: v[6], yawRate: v[4])
        }
        for level in [60.0, 80, 85, 90, 95, 100] {
            let d = GestureDetector(config: .forLevel(level))
            var found: [String] = []
            for s in samples {
                if let g = d.feed(s) {
                    let extra = (g == .flickLeft || g == .flickRight) ? String(format: " %.0f°", d.lastFlickAngle * 180 / .pi) : ""
                    found.append(String(format: "%.1f %@", s.time, g.rawValue) + extra)
                }
            }
            print("level \(Int(level)): \(found.count) gestures  \(found.joined(separator: ", "))")
        }
    }
}
