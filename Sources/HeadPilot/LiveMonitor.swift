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

    // Actions the windows can trigger (wired up by AppDelegate).
    var recalibrate: (() -> Void)?
    var toggleRecording: (() -> Void)?
    var openSettings: ((SettingsSection) -> Void)?
    var runOnboarding: (() -> Void)?
    var finishOnboarding: (() -> Void)?
    var setLaunchAtLogin: ((Bool) -> Void)?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    func record(_ text: String) {
        gestureLog.insert("\(Self.timeFormatter.string(from: Date()))  \(text)", at: 0)
        if gestureLog.count > 12 { gestureLog.removeLast() }
    }

    func reportTestGesture(_ text: String) {
        testGestureCount += 1
        testGesture = text
    }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    static func openMotionSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Motion")!)
    }
}

/// The three live head-motion bars.
struct HeadPositionView: View {
    let sample: MotionSample

    var body: some View {
        VStack(spacing: 8) {
            AxisRow(name: "Turn", angle: sample.yaw, rate: sample.yawRate)
            AxisRow(name: "Nod", angle: sample.pitch, rate: sample.pitchRate)
            AxisRow(name: "Tilt", angle: sample.roll, rate: sample.rollRate)
        }
    }
}

struct AxisRow: View {
    let name: String
    let angle: Double
    let rate: Double

    var body: some View {
        HStack {
            Text(name).frame(width: 40, alignment: .leading)
            Text(String(format: "%+6.1f°", angle * 180 / .pi))
                .font(.system(.body, design: .monospaced)).frame(width: 70, alignment: .trailing)
                .foregroundStyle(.secondary)
            GeometryReader { geo in
                let w = geo.size.width
                let x = CGFloat(max(-1, min(1, rate / 4))) * w / 2
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.paperDeep)
                    Rectangle().fill(.secondary).frame(width: 1).offset(x: w / 2)
                    Capsule().fill(abs(rate) > 0.5 ? Theme.accent : Theme.muted.opacity(0.5))
                        .frame(width: abs(x)).offset(x: x < 0 ? w / 2 + x : w / 2)
                }
            }.frame(height: 8)
            Text(String(format: "%+4.1f", rate))
                .font(.system(.caption, design: .monospaced)).frame(width: 40, alignment: .trailing)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(Int(angle * 180 / .pi)) degrees")
        .accessibilityAddTraits([.isStaticText, .updatesFrequently])
    }
}
