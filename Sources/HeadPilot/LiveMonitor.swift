import SwiftUI
import HeadPilotCore

/// Live readings shown in the monitor window, for checking axes and tuning sensitivity.
final class LiveState: ObservableObject {
    @Published var status = "Starting…"
    @Published var sample = MotionSample(time: 0)
    @Published var lastGesture = "—"
    @Published var gestureLog: [String] = []
    @Published var accessibilityTrusted = false
    var recalibrate: (() -> Void)?
    var toggleRecording: (() -> Void)?
    @Published var recording = false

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
        ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Circle().fill(live.status == "AirPods connected" ? .green : .orange).frame(width: 9, height: 9)
                Text(live.status).font(.headline)
                Spacer()
                if settings.paused { Text("Paused").foregroundStyle(.secondary) }
                Button(live.recording ? "■ Stop recording" : "● Record motion") { live.toggleRecording?() }
                    .tint(live.recording ? .red : nil)
                    .help("Saves every motion reading for tuning (⌃⌥R). Gestures are shown but not acted on while recording.")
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

            GroupBox("Gesture sensitivity: \(settings.sensitivityName)") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        ForEach(Sensitivity.allCases, id: \.self) { s in
                            Button(s.rawValue.capitalized) { settings.sensitivityLevel = s.level }
                                .buttonStyle(.bordered)
                                .tint(Sensitivity.matching(level: settings.sensitivityLevel) == s ? .accentColor : nil)
                        }
                    }
                    HStack {
                        Text("Less").font(.caption).foregroundStyle(.secondary)
                        Slider(value: $settings.sensitivityLevel, in: 0...100, step: 1)
                        Text("More").font(.caption).foregroundStyle(.secondary)
                    }
                    let c = settings.gestureConfig
                    Text(String(format: "Flick: turn faster than %.1f and at least %.0f°.  Nod/tilt: faster than %.1f.",
                                c.flickRate, c.flickMinAngle * 180 / .pi, c.nodRate))
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(4)
            }

            GroupBox("Head pointer (⌃⌥M)") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Move the mouse with your head", isOn: $settings.pointerEnabled)
                    Picker("Style", selection: $settings.pointerStyle) {
                        ForEach(PointerStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if settings.pointerStyle == .lookToPoint {
                        HStack {
                            Button("Calibrate center…") { live.recalibrate?() }
                            Text("⌃⌥C").font(.caption).foregroundStyle(.secondary)
                        }
                        LabeledSlider(title: "Turn to edge", value: $settings.pointerRangeX, range: 8...45,
                                      format: { String(format: "%.0f°", $0) })
                        LabeledSlider(title: "Tilt to edge", value: $settings.pointerRangeY, range: 5...30,
                                      format: { String(format: "%.0f°", $0) })
                        Text("Look at the target and nod to set the center. Then the cursor goes where your head points: turning by “Turn to edge” reaches the side of the screen. Recalibrate if it drifts.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        LabeledSlider(title: "Speed", value: $settings.pointerSpeed, range: 400...4000,
                                      format: { String(format: "%.0f px/rad", $0) })
                        LabeledSlider(title: "Ignore below", value: $settings.pointerDeadZone, range: 0.02...0.5,
                                      format: { String(format: "%.2f", $0) })
                        Text("The cursor moves while your head moves and stops when you stop, like a mouse.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    LabeledSlider(title: "Smoothing", value: $settings.pointerSmoothing, range: 0...0.9,
                                  format: { String(format: "%.0f%%", $0 * 100) })
                    Toggle("Turn off when I use the mouse or trackpad", isOn: $settings.stopPointerOnMouse)
                    Text("Flick switching pauses while the pointer is on. With clicking on, nod to click.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(4)
            }

            GroupBox("Settings") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Flick to switch windows/displays", isOn: $settings.switchingEnabled)
                    Toggle("Big turn skips to the next display / Space", isOn: $settings.bigTurnEnabled)
                    if settings.bigTurnEnabled {
                        LabeledSlider(title: "Big turn ≥", value: $settings.bigTurnAngle, range: 12...70,
                                      format: { String(format: "%.0f°", $0) })
                        Text("Each flick's angle is shown under Recent gestures, so you can set this between your small and big turns.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Toggle("Nod to click, tilt to right click", isOn: $settings.clickingEnabled)
                    Picker("Switch", selection: $settings.switchMode) {
                        ForEach(SwitchMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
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

            Text("Pause/resume anytime: ⌃⌥P   ·   Head pointer: ⌃⌥M   ·   Recalibrate: ⌃⌥C").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18)
        }
        .frame(width: 460)
        .frame(minHeight: 400, idealHeight: 740)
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

private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        HStack {
            Text(title).frame(width: 90, alignment: .leading)
            Slider(value: $value, in: range)
            Text(format(value)).font(.system(.caption, design: .monospaced)).frame(width: 80, alignment: .trailing)
        }
    }
}
