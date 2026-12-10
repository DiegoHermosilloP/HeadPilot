import SwiftUI
import HeadPilotCore

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, switching, clicking, pointer, test, advanced
    var id: String { rawValue }

    var title: String { L(englishTitle) }

    private var englishTitle: String {
        switch self {
        case .general: return "General"
        case .switching: return "Switching"
        case .clicking: return "Clicking"
        case .pointer: return "Head Pointer"
        case .test: return "Test & Tune"
        case .advanced: return "Advanced"
        }
    }

    var headline: String { L(englishHeadline) }

    private var englishHeadline: String {
        switch self {
        case .general: return "Your head,\nyour controls."
        case .switching: return "Look away,\nland there."
        case .clicking: return "A nod\nis a click."
        case .pointer: return "Point with\na glance."
        case .test: return "See what\nHeadPilot sees."
        case .advanced: return "The fine\nprint."
        }
    }

    var intro: String { L(englishIntro) }

    private var englishIntro: String {
        switch self {
        case .general:
            return "Turn HeadPilot on or off, choose how sensitive it is, and check that everything is connected."
        case .switching:
            return "A quick turn of the head moves to the window on that side. Keep going and you're on the next screen."
        case .clicking:
            return "Nod to click, nod twice to double-click, tilt to right-click. Your hands stay where they are."
        case .pointer:
            return "Move the cursor with your head, then rest on something and nod to click it."
        case .test:
            return "Live readings from your AirPods and every gesture HeadPilot detects. Use it to find the right sensitivity."
        case .advanced:
            return "Direction fixes, diagnostics, and a way back to the defaults."
        }
    }
}

final class SettingsNavigation: ObservableObject {
    @Published var section: SettingsSection = .general
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState
    @ObservedObject var nav: SettingsNavigation

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Sections")
            Rectangle().fill(Theme.hairline).frame(width: 1).accessibilityHidden(true)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow(text: nav.section.title)
                    Headline(text: nav.section.headline, size: 44).padding(.top, 22)
                    Text(nav.section.intro)
                        .font(Theme.body).foregroundStyle(Theme.muted).lineSpacing(4)
                        .frame(maxWidth: 420, alignment: .leading)
                        .padding(.top, 16)
                    VStack(alignment: .leading, spacing: 0) { content }
                        .padding(.bottom, 40)
                }
                .padding(.horizontal, 48)
                .padding(.top, 44)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(nav.section)   // start each section scrolled to the top
        }
        .frame(minWidth: 820, minHeight: 560)
        .headPilotWindowStyle()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "HeadPilot").padding(.bottom, 34)
            ForEach(Array(SettingsSection.allCases.enumerated()), id: \.element) { i, s in
                let on = s == nav.section
                Button { nav.section = s } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(String(format: "%02d", i + 1))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(on ? Theme.pop : Theme.muted.opacity(0.7))
                        Text(s.title)
                            .font(Theme.display(18))
                            .foregroundStyle(on ? Theme.ink : Theme.muted)
                    }
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                .accessibilityLabel(s.title)
                .accessibilityHint(String(format: L("Command %d"), i + 1))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer()
            statusFooter
        }
        .padding(.horizontal, 28)
        .padding(.top, 44)
        .padding(.bottom, 24)
        .frame(width: 220)
        .background(Theme.paperDeep)
    }

    private var statusFooter: some View {
        let ready = live.airpodsConnected && live.accessibilityTrusted && !settings.paused
        return HStack(spacing: 8) {
            Circle().fill(ready ? Theme.good : Theme.warn).frame(width: 7, height: 7)
            Text(L(settings.paused ? "Paused" : (ready ? "Ready" : live.status)))
                .font(Theme.small).foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder private var content: some View {
        switch nav.section {
        case .general: GeneralSection(settings: settings, live: live)
        case .switching: SwitchingSection(settings: settings, live: live)
        case .clicking: ClickingSection(settings: settings, live: live)
        case .pointer: PointerSection(settings: settings, live: live)
        case .test: TestSection(settings: settings, live: live)
        case .advanced: AdvancedSection(settings: settings)
        }
    }
}

// MARK: - Sensitivity picker (shared by General and onboarding)

struct SensitivityPicker: View {
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextTabs(label: "Sensitivity preset",
                     options: [("Low", "low"), ("Medium", "medium"), ("High", "high"), ("Custom", "custom")],
                     selection: Binding(
                        get: { Sensitivity.matching(level: settings.sensitivityLevel)?.rawValue ?? "custom" },
                        set: { if let s = Sensitivity(rawValue: $0) { settings.sensitivityLevel = s.level } }))
            HStack(spacing: 12) {
                Text("Less").font(Theme.small).foregroundStyle(Theme.muted).accessibilityHidden(true)
                Slider(value: $settings.sensitivityLevel, in: 0...100, step: 1).tint(Theme.accent)
                    .accessibilityLabel("Gesture sensitivity")
                    .accessibilityValue(String(format: L("%d out of 100"), Int(settings.sensitivityLevel)))
                    .accessibilityHint(L("Higher means gentler movements count"))
                Text("More").font(Theme.small).foregroundStyle(Theme.muted).accessibilityHidden(true)
                Text("\(Int(settings.sensitivityLevel))").accessibilityHidden(true)
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.muted)
                    .frame(width: 30, alignment: .trailing)
            }
            .frame(maxWidth: 440)
        }
        .padding(.vertical, 14)
    }
}

// MARK: - Sections

private struct GeneralSection: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        SettingsGroup(title: "Status") {
            StatusRow(title: "AirPods", ok: live.airpodsConnected,
                      detail: live.airpodsConnected ? "Connected" : "Put them in and connect them to this Mac")
            StatusRow(title: "Motion access", ok: live.motionPermission == .allowed,
                      detail: live.motionPermission == .allowed ? "Allowed"
                        : live.motionPermission == .denied ? "HeadPilot can't read head movement" : "macOS asks when AirPods connect",
                      fix: live.motionPermission == .denied ? ("Allow", LiveState.openMotionSettings) : nil,
                      pending: live.motionPermission == .notAsked)
            StatusRow(title: "Accessibility access", ok: live.accessibilityTrusted,
                      detail: live.accessibilityTrusted ? "Allowed" : "Needed to switch windows and click",
                      fix: ("Allow", LiveState.openAccessibilitySettings))
        }

        SettingsGroup(title: "HeadPilot") {
            SettingToggle(title: "HeadPilot is on", subtitle: "Pause or resume anytime with ⌃⌥P",
                          isOn: Binding(get: { !settings.paused }, set: { settings.paused = !$0 }))
        }

        SettingsGroup(title: "Gesture sensitivity") {
            Row(title: "How easily movements count", info: Help.sensitivity) { EmptyView() }
            SensitivityPicker(settings: settings)
            SensitivityScale(settings: settings, live: live)
        }

        SettingsGroup(title: "Appearance and language") {
            Row(title: "Appearance") {
                TextTabs(label: "Appearance",
                         options: [("System", AppearanceMode.system), ("Light", .light), ("Dark", .dark)],
                         selection: $settings.appearance)
            }
            LanguageRow(live: live)
        }

        SettingsGroup(title: "Feedback") {
            SettingToggle(title: "Show a bubble for each gesture", isOn: $settings.showFeedback)
            SettingToggle(title: "Play sounds", isOn: $settings.playSounds)
            SettingToggle(title: "Open at login",
                          isOn: Binding(get: { live.launchAtLogin }, set: { live.setLaunchAtLogin?($0) }))
        }

        SettingsGroup(title: "Shortcuts") {
            ShortcutRow(keys: "⌃⌥P", action: "Pause / resume")
            ShortcutRow(keys: "⌃⌥M", action: "Head pointer on / off")
            ShortcutRow(keys: "⌃⌥C", action: "Recalibrate head pointer")
            ShortcutRow(keys: "⌃⌥R", action: "Record motion for tuning")
        }

        ArrowLink(title: "Run the setup again") { live.runOnboarding?() }.padding(.top, 30)
    }
}

private struct SwitchingSection: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        SettingsGroup(title: "Flick") {
            SettingToggle(title: "Flick to switch",
                          subtitle: "A quick head turn moves to the window, display or Space on that side.",
                          isOn: $settings.switchingEnabled)
            SettingToggle(title: "Big turn skips ahead", subtitle: "Jump straight to the next display or Space.",
                          info: Help.bigTurn, isOn: $settings.bigTurnEnabled)
            if settings.bigTurnEnabled {
                SettingSlider(title: "Big turn at", value: $settings.bigTurnAngle, range: 12...70,
                              format: { String(format: "%.0f°", $0) })
            }
        }
        if settings.pointerEnabled {
            Text("Switching is paused while the head pointer is on.")
                .font(Theme.small).foregroundStyle(Theme.ink).padding(.top, 12)
        }

        AdvancedDisclosure {
            SettingsGroup(title: "Where flicks go") {
                Row(title: "Switch between", info: Help.switchMode) {
                    Picker("Switch between", selection: $settings.switchMode) {
                        Text("Auto").tag(SwitchMode.auto)
                        Text("Displays only").tag(SwitchMode.displays)
                        Text("Windows, then Spaces").tag(SwitchMode.windows)
                        Text("Spaces only").tag(SwitchMode.spaces)
                    }
                    .labelsHidden().pickerStyle(.menu).frame(width: 200)
                }
                SettingToggle(title: "Move the cursor with focus", isOn: $settings.moveCursor)
            }
        }
    }
}

private struct ClickingSection: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        SettingsGroup(title: "Head clicks") {
            SettingToggle(title: "Nod to click, tilt to right-click",
                          subtitle: "Off by default, so nothing gets clicked by surprise.",
                          isOn: $settings.clickingEnabled)
        }

        SettingsGroup(title: "Gestures") {
            Row(title: "Nod", subtitle: "Down and back, or up and back") { legend("Click") }
            Row(title: "Two nods") { legend("Double-click") }
            Row(title: "Tilt", subtitle: "Ear toward your shoulder and back, either side") { legend("Right-click") }
        }
        .opacity(settings.clickingEnabled ? 1 : 0.5)

        Text("Clicks use the gesture sensitivity from General.")
            .font(Theme.small).foregroundStyle(Theme.muted).padding(.top, 14)

        SettingsGroup(title: "Eye click (camera)") {
            SettingToggle(title: "Close your eyes to click",
                          subtitle: "Rest the cursor on something, then close your eyes for a moment. Uses the camera; nothing is recorded or sent.",
                          info: Help.eyeClick, isOn: $settings.eyeClickEnabled)
            if settings.eyeClickEnabled {
                StatusRow(title: "Camera", ok: live.eyeStatus == EyeTracker.Status.tracking.rawValue,
                          detail: live.eyeStatus,
                          fix: live.eyeStatus == EyeTracker.Status.denied.rawValue
                            ? ("Allow", LiveState.openCameraSettings) : nil,
                          pending: live.eyeStatus != EyeTracker.Status.denied.rawValue)
                SettingToggle(title: "Wink to click", subtitle: "Left wink clicks, right wink right-clicks.",
                              isOn: $settings.eyeWinks)
                EyeReadingView(live: live, settings: settings).padding(.vertical, 14)
            }
        }

        AdvancedDisclosure {
            SettingsGroup(title: "Accidental clicks") {
                SettingToggle(title: "Still head first", subtitle: "Ignore nods that come straight out of other movement.",
                              info: Help.stillness, isOn: $settings.requireStillness)
            }
            if settings.eyeClickEnabled {
                SettingsGroup(title: "Eye click") {
                    SettingSlider(title: "Eyes closed for", info: Help.eyeBlinkTime, value: $settings.eyeBlinkTime,
                                  range: 0.3...1.5, format: { String(format: "%.1f s", $0) })
                    SettingToggle(title: "Swap wink sides", subtitle: "If a left wink acts as a right wink.",
                                  isOn: $settings.swapWinkSides)
                }
            }
        }
    }

    private func legend(_ text: String) -> some View {
        Text(L(text)).font(Theme.display(17)).foregroundStyle(Theme.ink)
    }
}

private struct PointerSection: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        SettingsGroup(title: "Head pointer") {
            SettingToggle(title: "Move the mouse with your head", subtitle: "Or press ⌃⌥M from anywhere",
                          isOn: $settings.pointerEnabled)
            Row(title: "Style", info: Help.pointerStyle) {
                TextTabs(label: "Pointer style",
                         options: [("Look to point", PointerStyle.lookToPoint), ("Move like a mouse", PointerStyle.relative)],
                         selection: $settings.pointerStyle)
            }
            if settings.pointerStyle == .lookToPoint {
                Row(title: "Center", subtitle: "Look at a target and nod. Redo it if the center drifts.") {
                    ArrowLink(title: "Calibrate  ⌃⌥C") { live.recalibrate?() }
                }
            }
        }

        SettingsGroup(title: "Clicking with the pointer") {
            SettingToggle(title: "Rest to lock, nod to click",
                          subtitle: settings.clickingEnabled ? nil : "Turn on head clicks in Clicking to use this.",
                          info: Help.dwellLock, isOn: $settings.pointerDwellLock)
            SettingToggle(title: "Turn off when I use the mouse", info: Help.stopOnMouse,
                          isOn: $settings.stopPointerOnMouse)
        }

        AdvancedDisclosure {
            SettingsGroup(title: "Fine-tuning") {
                if settings.pointerStyle == .lookToPoint {
                    SettingSlider(title: "Turn to reach the edge", info: Help.toEdge, value: $settings.pointerRangeX,
                                  range: 8...45, format: { String(format: "%.0f°", $0) })
                    SettingSlider(title: "Tilt to reach top/bottom", value: $settings.pointerRangeY,
                                  range: 5...30, format: { String(format: "%.0f°", $0) })
                } else {
                    SettingSlider(title: "Speed", value: $settings.pointerSpeed, range: 400...4000,
                                  format: { String(format: "%.0f", $0) })
                    SettingSlider(title: "Ignore below", info: Help.deadZone, value: $settings.pointerDeadZone,
                                  range: 0.02...0.5, format: { String(format: "%.2f", $0) })
                }
                SettingSlider(title: "Smoothing", info: Help.smoothing, value: $settings.pointerSmoothing,
                              range: 0...0.9, format: { String(format: "%.0f%%", $0 * 100) })
                if settings.pointerDwellLock {
                    SettingSlider(title: "Rest for", value: $settings.pointerDwell, range: 0.3...2.0,
                                  format: { String(format: "%.1f s", $0) })
                    SettingSlider(title: "Wiggle room", info: Help.wiggleRoom, value: $settings.pointerLockSlack,
                                  range: 20...150, format: { String(format: "%.0f px", $0) })
                }
            }
        }
    }
}

private struct TestSection: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        SettingsGroup(title: "Head position") {
            HeadVisualizer(sample: live.sample, settings: settings)
                .padding(.top, 14)
            Text(L(live.airpodsConnected ? "The head mirrors yours. Each bar shows how far you've turned, nodded or tilted from center."
                                         : "Waiting for AirPods…"))
                .font(Theme.small).foregroundStyle(Theme.muted).padding(.top, 10)
        }

        if settings.eyeClickEnabled {
            SettingsGroup(title: "Eyes") {
                EyeReadingView(live: live, settings: settings).padding(.vertical, 14)
            }
        }

        SettingsGroup(title: "Recent gestures") {
            VStack(alignment: .leading, spacing: 0) {
                if live.gestureLog.isEmpty {
                    Text("Nothing yet. Try a quick head turn.")
                        .font(Theme.body).foregroundStyle(Theme.muted).padding(.vertical, 14)
                }
                ForEach(Array(live.gestureLog.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.text)
                        .padding(.vertical, 6)
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                }
            }
        }

        SettingsGroup(title: "Current thresholds") {
            let c = settings.gestureConfig
            Row(title: "Flick", subtitle: "Turn speed and distance needed") {
                Text(String(format: "%.1f rad/s · %.0f°", c.flickRate, c.flickMinAngle * 180 / .pi))
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.muted)
            }
            Row(title: "Nod and tilt") {
                Text(String(format: "%.1f rad/s", c.nodRate))
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.muted)
            }
        }

        HStack(spacing: 8) {
            ArrowLink(title: live.recording ? "Stop recording" : "Record my movements",
                      arrow: live.recording ? "■" : "●") { live.toggleRecording?() }
            InfoButton(title: "Recording", text: Help.recording)
        }
        .padding(.top, 30)
    }
}

private struct AdvancedSection: View {
    @ObservedObject var settings: Settings
    @State private var confirmReset = false

    var body: some View {
        SettingsGroup(title: "Reverse a direction") {
            Row(title: "If a gesture goes the wrong way", info: Help.reverse) { EmptyView() }
            SettingToggle(title: "Turn (left / right)", isOn: $settings.invertYaw)
            SettingToggle(title: "Nod (up / down)", isOn: $settings.invertPitch)
            SettingToggle(title: "Tilt (left / right)", isOn: $settings.invertRoll)
        }

        SettingsGroup(title: "Diagnostics") {
            SettingToggle(title: "Keep a diagnostic log",
                          subtitle: "Saves movements, gestures and switching decisions on this Mac, to help track down problems. Off by default; nothing is ever sent anywhere.",
                          isOn: $settings.diagnosticsEnabled)
            if settings.diagnosticsEnabled {
                Row(title: "Diagnostic log") {
                    ArrowLink(title: "Show") { NSWorkspace.shared.activateFileViewerSelecting([DebugLog.url]) }
                }
            }
            Row(title: "Last motion recording") {
                ArrowLink(title: "Show") { NSWorkspace.shared.activateFileViewerSelecting([MotionRecorder.url]) }
            }
        }

        SettingsGroup(title: "Defaults") {
            Row(title: "Reset all settings", subtitle: "Puts every option back the way it started.") {
                Button("Reset") { confirmReset = true }.buttonStyle(InkButtonStyle())
            }
        }
        .confirmationDialog("Reset all HeadPilot settings?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { settings.resetToDefaults() }
        } message: {
            Text("Sensitivity, head pointer and every other option go back to their defaults.")
        }
    }
}

/// Language picker; a change applies after HeadPilot restarts.
private struct LanguageRow: View {
    @ObservedObject var live: LiveState
    @State private var language = AppLanguage.current
    private let original = AppLanguage.current

    var body: some View {
        Row(title: "Language", subtitle: language != original ? "Restart HeadPilot to switch language." : nil) {
            HStack(spacing: 16) {
                if language != original {
                    Button(L("Restart")) { live.restart?() }.buttonStyle(InkButtonStyle())
                }
                Picker(L("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases) { Text(verbatim: $0.name).tag($0) }
                }
                .labelsHidden().pickerStyle(.menu).frame(width: 170)
                .onChange(of: language) { _, new in new.apply() }
            }
        }
    }
}

/// Live openness of each eye, with the "closed" line, and the long-blink progress.
struct EyeReadingView: View {
    @ObservedObject var live: LiveState
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            eyeBar("Left eye", live.eyeOpenness.left)
            eyeBar("Right eye", live.eyeOpenness.right)
            HStack(spacing: 8) {
                Circle().fill(live.eyeProgress > 0 ? Theme.pop : Theme.muted.opacity(0.4)).frame(width: 7, height: 7)
                Text(L(!live.eyeFace ? "Looking for your face" : (live.eyeProgress > 0 ? "Keep your eyes closed…" : "Eyes open")))
                    .font(Theme.small).foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func eyeBar(_ title: String, _ value: Double) -> some View {
        let v = max(0, min(1.2, live.eyeFace ? value : 0))
        let closedLine = EyeGestureConfig().closedBelow / 1.2
        return HStack(spacing: 12) {
            Text(L(title)).font(.system(size: 13)).foregroundStyle(Theme.text).frame(width: 90, alignment: .leading)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.paperDeep).frame(height: 10)
                    Capsule().fill(value < EyeGestureConfig().closedBelow ? Theme.pop : Theme.accent)
                        .frame(width: w * CGFloat(v / 1.2), height: 10)
                    Rectangle().fill(Theme.ink.opacity(0.5)).frame(width: 1, height: 16).offset(x: w * CGFloat(closedLine))
                }
                .animation(.linear(duration: 1.0 / 20), value: v)
            }
            .frame(height: 16)
            Text(L(value < EyeGestureConfig().closedBelow && live.eyeFace ? "Closed" : "Open"))
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.muted).frame(width: 60, alignment: .trailing)
        }
    }
}
