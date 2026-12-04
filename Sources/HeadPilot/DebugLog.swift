import Foundation

/// Appends diagnostic lines to ~/Library/Logs/HeadPilot.log (cleared each time it's switched on).
/// Off unless the person turns on "Keep a diagnostic log" in Settings → Advanced.
enum DebugLog {
    /// Nothing is written while this is false.
    static var enabled = false {
        didSet {
            guard enabled != oldValue else { return }
            if enabled { reset() } else { try? handle?.close(); handle = nil }
        }
    }

    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/HeadPilot.log")
    private static var handle: FileHandle?
    private static let start = Date()

    private static func reset() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try? FileHandle(forWritingTo: url)
    }

    static func log(_ message: @autoclosure () -> String) {
        guard enabled, let handle else { return }
        let message = message()
        let t = String(format: "%8.3f", Date().timeIntervalSince(start))
        handle.write("\(t)  \(message)\n".data(using: .utf8)!)
    }
}
