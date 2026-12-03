import SwiftUI
import HeadPilotCore

/// Live readings shown in the monitor window, for checking axes and tuning sensitivity.
final class LiveState: ObservableObject {
    @Published var status = "Starting…"
    @Published var sample = MotionSample(time: 0)
    @Published var lastGesture = "—"
    @Published var gestureLog: [String] = []
    @Published var accessibilityTrusted = false

    func record(_ text: String) {
        lastGesture = text
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        gestureLog.insert("\(f.string(from: Date()))  \(text)", at: 0)
        if gestureLog.count > 12 { gestureLog.removeLast() }
    }
}

struct LiveMonitorView: View {
    @ObservedObject var live: LiveState
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Circle().fill(live.status == "AirPods connected" ? .green : .orange).frame(width: 9, height: 9)
                Text(live.status).font(.headline)
                Spacer()
                if settings.paused { Text("Paused").foregroundStyle(.secondary) }
            }
            if !live.accessibilityTrusted {
                Text("Accessibility access is needed to switch windows and click. Open System Settings → Privacy & Security → Accessibility and turn on HeadPilot.")
                    .font(.callout).foregroundStyle(.orange)
            }

            GroupBox("Head position") {
                VStack(spacing: 6) {
                    AxisRow(name: "Turn (yaw)", angle: live.sample.yaw, rate: live.sample.yawRate)
                    AxisRow(name: "Nod (pitch)", angle: live.sample.pitch, rate: live.sample.pitchRate)
                    AxisRow(name: "Tilt (roll)", angle: live.sample.roll, rate: live.sample.rollRate)
                }.padding(4)
            }

            GroupBox("Recent gestures") {
                VStack(alignment: .leading, spacing: 2) {
                    if live.gestureLog.isEmpty {
                        Text("None yet. Try a quick head turn.").foregroundStyle(.secondary)
                    }
                    ForEach(live.gestureLog, id: \.self) { Text($0).font(.system(.body, design: .monospaced)) }
                }
                .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                .padding(4)
            }

            GroupBox("Settings") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Flick to switch windows/displays", isOn: $settings.switchingEnabled)
                    Toggle("Nod to click, tilt to right click", isOn: $settings.clickingEnabled)
                    Picker("Switch", selection: $settings.switchMode) {
                        ForEach(SwitchMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Sensitivity", selection: $settings.sensitivity) {
                        ForEach(Sensitivity.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("Clicks need a still head first (fewer accidents)", isOn: $settings.requireStillness)
                    Toggle("Move cursor with focus", isOn: $settings.moveCursor)
                    HStack {
                        Text("Reverse:")
                        Toggle("Turn", isOn: $settings.invertYaw)
                        Toggle("Nod", isOn: $settings.invertPitch)
                        Toggle("Tilt", isOn: $settings.invertRoll)
                    }
                    Toggle("Show feedback bubble", isOn: $settings.showFeedback)
                    Toggle("Play sounds", isOn: $settings.playSounds)
                }.padding(4)
            }

            Text("Pause/resume anytime: ⌃⌥P").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(width: 440)
    }
}

private struct AxisRow: View {
    let name: String
    let angle: Double
    let rate: Double

    var body: some View {
        HStack {
            Text(name).frame(width: 90, alignment: .leading)
            Text(String(format: "%+6.1f°", angle * 180 / .pi))
                .font(.system(.body, design: .monospaced)).frame(width: 70, alignment: .trailing)
            GeometryReader { geo in
                let w = geo.size.width
                let x = CGFloat(max(-1, min(1, rate / 4))) * w / 2
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Rectangle().fill(.secondary).frame(width: 1).offset(x: w / 2)
                    Capsule().fill(abs(rate) > 1.5 ? Color.accentColor : .gray)
                        .frame(width: abs(x)).offset(x: x < 0 ? w / 2 + x : w / 2)
                }
            }.frame(height: 8)
            Text(String(format: "%+4.1f", rate))
                .font(.system(.caption, design: .monospaced)).frame(width: 40, alignment: .trailing)
        }
    }
}
