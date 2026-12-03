import Foundation
import HeadPilotCore

/// Saves every motion sample to ~/Library/Logs/HeadPilot-recording.csv for tuning gesture thresholds.
final class MotionRecorder {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/HeadPilot-recording.csv")

    private var handle: FileHandle?
    private var start: TimeInterval?
    private(set) var sampleCount = 0
    var isRecording: Bool { handle != nil }

    func begin() {
        try? FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: Self.url.path,
                                       contents: "t,yaw,pitch,roll,yawRate,pitchRate,rollRate,gesture\n".data(using: .utf8))
        handle = try? FileHandle(forWritingTo: Self.url)
        handle?.seekToEndOfFile()
        start = nil
        sampleCount = 0
    }

    func end() {
        try? handle?.close()
        handle = nil
    }

    func write(_ s: MotionSample, gesture: Gesture?) {
        guard let handle else { return }
        if start == nil { start = s.time }
        let line = String(format: "%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%@\n",
                          s.time - start!, s.yaw, s.pitch, s.roll, s.yawRate, s.pitchRate, s.rollRate,
                          gesture?.rawValue ?? "")
        handle.write(line.data(using: .utf8)!)
        sampleCount += 1
    }
}
