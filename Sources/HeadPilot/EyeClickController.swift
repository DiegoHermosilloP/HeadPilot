import AppKit
import HeadPilotCore

/// Eye click: rest the cursor on something (the ring appears), then close your eyes for a
/// moment (the ring fills) to click it. Optionally, wink to click / right-click.
///
/// Works with any pointer: the head pointer, a mouse or a trackpad. Blinks while the cursor
/// isn't resting on something are ignored, which filters out almost all natural blinking.
final class EyeClickController {
    let tracker = EyeTracker()
    let detector = EyeGestureDetector()
    var lock = DwellLock()
    var swapWinkSides = false

    /// Click at a point: `right` for a right click.
    var onClick: ((_ at: CGPoint, _ right: Bool, _ gesture: String) -> Void)?
    var onIgnored: ((String) -> Void)?
    var onStatus: ((EyeTracker.Status) -> Void)?
    /// Live openness of each eye (≈1 open, 0 shut) and gesture progress, for Settings.
    var onReading: ((_ left: Double, _ right: Double, _ progress: Double, _ face: Bool) -> Void)?

    private let ring = LockRing()
    private var ringAt: CGPoint?
    private(set) var isRunning = false
    private var recording: FileHandle?
    private var recordStart: TimeInterval?

    static let recordingURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/HeadPilot-eyes.csv")

    init() {
        tracker.onSample = { [weak self] in self?.handle($0) }
        tracker.onStatus = { [weak self] in self?.onStatus?($0) }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        detector.reset()
        lock.reset()
        tracker.start()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        tracker.stop()
        hideRing()
    }

    // MARK: Recording (for tuning, alongside the head-motion recording)

    func startRecording() {
        try? FileManager.default.createDirectory(at: Self.recordingURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: Self.recordingURL.path, contents: "t,leftRaw,rightRaw,leftOpen,rightOpen,gesture\n".data(using: .utf8))
        recording = try? FileHandle(forWritingTo: Self.recordingURL)
        recording?.seekToEndOfFile()
        recordStart = nil
    }

    func stopRecording() {
        try? recording?.close()
        recording = nil
    }

    // MARK: Frames

    private func handle(_ s: EyeSample) {
        let cursor = CGEvent(source: nil)?.location ?? .zero
        lock.feed(.init(x: cursor.x, y: cursor.y), time: s.time)

        let gesture = detector.feed(s)
        let face = s.left != nil
        onReading?(detector.openness.left, detector.openness.right, detector.progress, face)
        record(s, gesture)

        // Ring: around the locked spot, filling while a gesture is under way.
        if lock.isHeld, let p = lock.locked {
            showRing(at: CGPoint(x: p.x, y: p.y))
        } else if detector.progress == 0 {
            hideRing()   // keep it while eyes are closed, even if the head pointer drifts
        }
        ring.setProgress(detector.progress)

        guard let gesture else { return }
        let start: TimeInterval
        let right: Bool
        let name: String
        switch gesture {
        case .longBlink(let t):
            start = t; right = false; name = "Long blink"
        case .wink(let leftEye, let t):
            start = t
            let isLeft = leftEye != swapWinkSides
            right = !isLeft
            name = isLeft ? "Left wink" : "Right wink"
        }
        if let target = lock.target(forGestureStartingAt: start) {
            onClick?(CGPoint(x: target.x, y: target.y), right, name)
        } else {
            onIgnored?(name)
        }
        ring.setProgress(0)
    }

    private func showRing(at p: CGPoint) {
        guard ringAt != p else { return }
        ringAt = p
        ring.show(at: p)
    }

    private func hideRing() {
        guard ringAt != nil else { return }
        ringAt = nil
        ring.setProgress(0)
        ring.show(at: nil)
    }

    private func record(_ s: EyeSample, _ g: EyeGesture?) {
        guard let recording else { return }
        if recordStart == nil { recordStart = s.time }
        let name: String
        switch g {
        case .longBlink?: name = "longBlink"
        case .wink(let left, _)?: name = left ? "winkLeft" : "winkRight"
        case nil: name = ""
        }
        let line = String(format: "%.3f,%.4f,%.4f,%.3f,%.3f,%@\n", s.time - recordStart!,
                          s.left ?? -1, s.right ?? -1, detector.openness.left, detector.openness.right, name)
        recording.write(line.data(using: .utf8)!)
    }
}
