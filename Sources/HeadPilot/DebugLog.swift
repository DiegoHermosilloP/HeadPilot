import Foundation

/// Appends diagnostic lines to ~/Library/Logs/HeadPilot.log (cleared at each launch).
enum DebugLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/HeadPilot.log")
    private static var handle: FileHandle?
    private static let start = Date()

    static func reset() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try? FileHandle(forWritingTo: url)
    }

    static func log(_ message: String) {
        let t = String(format: "%8.3f", Date().timeIntervalSince(start))
        handle?.write("\(t)  \(message)\n".data(using: .utf8)!)
    }
}
