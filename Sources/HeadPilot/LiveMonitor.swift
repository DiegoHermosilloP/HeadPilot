import SwiftUI
import HeadPilotCore

/// App state the Settings and onboarding windows show live: connection, permissions, head motion, gestures.
final class LiveState: ObservableObject {
    enum Permission { case allowed, notAsked, denied }

    @Published var status = "Starting…"
    @Published var airpodsConnected = false
    @Published var motionPermission = Permission.notAsked
    @Published var accessibilityTrusted = false
    @Published var sample = MotionSample(time: 0)
    @Published var gestureLog: [String] = []
    @Published var recording = false
    /// Set by onboarding's "try it" step: the last gesture you made there,
    /// and how many gestures have been detected (so repeats of the same one still register).
    @Published var testGesture: String?
    @Published var testGestureCount = 0
    /// Which setup step is showing; gestures are only held back on the "give it a try" step.
    @Published var onboardingStep = 0
    static let tryItStep = 2
    @Published var launchAtLogin = false
    /// Recent peak turning / nodding speed (rad/s), slowly decaying, for the sensitivity scale.
    @Published var eyeStatus = "Camera off"
    @Published var eyeOpenness: (left: Double, right: Double) = (1, 1)
    @Published var eyeProgress = 0.0
    @Published var eyeFace = false
    @Published var peakTurnRate = 0.0
    @Published var peakNodRate = 0.0

    // Actions the windows can trigger (wired up by AppDelegate).
    var recalibrate: (() -> Void)?
    var toggleRecording: (() -> Void)?
    var openSettings: ((SettingsSection) -> Void)?
    var runOnboarding: (() -> Void)?
    var finishOnboarding: (() -> Void)?
    var setLaunchAtLogin: ((Bool) -> Void)?
    var restart: (() -> Void)?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    func record(_ text: String) {
        gestureLog.insert("\(Self.timeFormatter.string(from: Date()))  \(L(text))", at: 0)
        if gestureLog.count > 12 { gestureLog.removeLast() }
    }

    func reportTestGesture(_ text: String) {
        testGestureCount += 1
        testGesture = text
    }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    static func openCameraSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
    }

    static func openMotionSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Motion")!)
    }
}
