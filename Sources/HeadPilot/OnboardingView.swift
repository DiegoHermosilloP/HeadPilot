import SwiftUI
import HeadPilotCore

/// First-run setup: what it is → permissions → try a gesture → pick features → done.
struct OnboardingView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState
    @State private var step: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let steps = 5

    init(settings: Settings, live: LiveState, initialStep: Int = 0) {
        self.settings = settings
        self.live = live
        _step = State(initialValue: initialStep)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Eyebrow(text: "HeadPilot")
                    Spacer()
                    Text(String(format: "%02d/%02d", step + 1, steps))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                        .accessibilityLabel("Step \(step + 1) of \(steps)")
                }
                Spacer(minLength: 24)
                Group {
                    switch step {
                    case 0: welcome
                    case 1: permissions
                    case 2: tryIt
                    case 3: features
                    default: done
                    }
                }
                .transition(.opacity)
                Spacer(minLength: 24)
                footer
            }
            .padding(.horizontal, 44)
            .padding(.top, 58)       // clear of the window buttons
            .padding(.bottom, 40)
            .frame(width: 480)
            .frame(maxHeight: .infinity)

            artwork
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .headPilotWindowStyle()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: step)
        .onChange(of: live.testGestureCount) { _, _ in
            // Tell VoiceOver users what was detected on the "give it a try" step (repeats too).
            if let g = live.testGesture { AccessibilityNotification.Announcement(String(format: L("Detected: %@"), g)).post() }
        }
        .onChange(of: step) { _, new in live.onboardingStep = new }
        .onAppear { live.onboardingStep = step }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 22) {
            Headline(text: "Control your Mac\nwith a turn\nof the head.", size: 44)
            Text("HeadPilot uses the motion sensors in your AirPods to switch windows, click and point. No camera, no extra hardware.")
                .font(Theme.body).foregroundStyle(Theme.muted).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                point("01", "Flick your head", "to move between windows and screens")
                point("02", "Nod", "to click, hands-free")
                point("03", "Look", "to move the pointer")
            }
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 22) {
            Headline(text: "Two permissions,\nthen you're set.", size: 40)
            Text("Head movement stays on your Mac and is never sent anywhere.")
                .font(Theme.body).foregroundStyle(Theme.muted)
            VStack(spacing: 0) {
                Rectangle().fill(Theme.ink.opacity(0.5)).frame(height: 1)
                StatusRow(title: "Motion & Fitness",
                          ok: live.motionPermission == .allowed,
                          detail: live.motionPermission == .allowed ? "Allowed"
                            : live.motionPermission == .denied ? "Needed to read your head movement"
                            : "macOS asks when your AirPods connect",
                          fix: live.motionPermission == .denied ? ("Allow", LiveState.openMotionSettings) : nil,
                          pending: live.motionPermission == .notAsked)
                StatusRow(title: "Accessibility",
                          ok: live.accessibilityTrusted,
                          detail: live.accessibilityTrusted ? "Allowed" : "Lets HeadPilot switch windows and click",
                          fix: ("Allow", {
                              let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                              _ = AXIsProcessTrustedWithOptions(opts)
                              LiveState.openAccessibilitySettings()
                          }))
            }
            if !live.accessibilityTrusted {
                Text("In the list that opens, switch on HeadPilot. This page updates on its own.")
                    .font(Theme.small).foregroundStyle(Theme.muted)
            }
        }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 20) {
            Headline(text: "Put your AirPods in.\nGive it a try.", size: 40)
            Text(L(live.airpodsConnected
                 ? "Turn your head quickly to one side and back, or nod. Nothing will be switched or clicked yet."
                 : "Waiting for your AirPods. Make sure they're connected to this Mac."))
                .font(Theme.body).foregroundStyle(Theme.muted).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Circle().fill(live.testGesture == nil ? Theme.muted.opacity(0.4) : Theme.pop).frame(width: 8, height: 8)
                Text(live.testGesture ?? L("Waiting for a gesture…"))
                    .font(Theme.display(20)).foregroundStyle(live.testGesture == nil ? Theme.muted : Theme.ink)
                    .id(live.testGestureCount)       // a repeat of the same gesture still visibly refreshes
                    .transition(.opacity)
                if live.testGestureCount > 1 {
                    Text("· \(live.testGestureCount) detected")
                        .font(Theme.small).foregroundStyle(Theme.muted)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Nothing happening? Try a higher sensitivity.")
                    .font(Theme.small).foregroundStyle(Theme.muted)
                SensitivityPicker(settings: settings)
            }
        }
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 20) {
            Headline(text: "Choose what\nyou'd like to use.", size: 40)
            VStack(spacing: 0) {
                Rectangle().fill(Theme.ink.opacity(0.5)).frame(height: 1)
                SettingToggle(title: "Flick to switch", subtitle: "Turn your head to move between windows and screens",
                              isOn: $settings.switchingEnabled)
                SettingToggle(title: "Nod to click", subtitle: "Nod to click, tilt to right-click",
                              isOn: $settings.clickingEnabled)
                Row(title: "Head pointer", subtitle: "Move the mouse with your head. Turn it on anytime.") {
                    Text("⌃⌥M")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .overlay(Rectangle().stroke(Theme.ink.opacity(0.35), lineWidth: 1))
                }
            }
            Text("You can change all of this later in Settings.")
                .font(Theme.small).foregroundStyle(Theme.muted)
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 22) {
            Headline(text: "You're ready.", size: 48)
            Text("HeadPilot lives in your menu bar. A few shortcuts worth remembering:")
                .font(Theme.body).foregroundStyle(Theme.muted)
            VStack(spacing: 0) {
                Rectangle().fill(Theme.ink.opacity(0.5)).frame(height: 1)
                ShortcutRow(keys: "⌃⌥P", action: "Pause / resume")
                ShortcutRow(keys: "⌃⌥M", action: "Head pointer on / off")
                ShortcutRow(keys: "⌃⌥C", action: "Recalibrate head pointer")
            }
        }
    }

    // MARK: Pieces

    private func point(_ n: String, _ bold: String, _ rest: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(n).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(Theme.pop)
                    .accessibilityHidden(true)
                (Text(L(bold)).foregroundStyle(Theme.ink) + Text(" " + L(rest)).foregroundStyle(Theme.muted))
                    .font(Theme.body)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 11)
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var footer: some View {
        HStack(spacing: 28) {
            if step < steps - 1 {
                Button(step == 0 ? "Get started" : "Continue") { step += 1 }
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Start using HeadPilot") { live.finishOnboarding?() }
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            if step > 0 {
                ArrowLink(title: "Back", arrow: "←") { step -= 1 }
                    .keyboardShortcut("[", modifiers: .command)
            }
            Spacer()
            if step == steps - 1 {
                ArrowLink(title: "Open Settings") {
                    live.finishOnboarding?()
                    live.openSettings?(.general)
                }
            } else if step > 0 {
                Button("Skip setup") { live.finishOnboarding?() }
                    .buttonStyle(.plain).font(Theme.small).foregroundStyle(Theme.muted)
            }
        }
    }

    /// Right-hand panel: a calm pale-blue field with one symbol per step.
    @ViewBuilder private var artwork: some View {
        if step == LiveState.tryItStep {
            // The "give it a try" step uses the panel for the live head instead of a picture.
            HeadVisualizer(sample: live.sample, settings: settings, vertical: true)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.paperDeep)
        } else {
            artworkPicture
        }
    }

    private var artworkPicture: some View {
        let symbol = ["", "lock.shield", "waveform.path", "slider.horizontal.3", "checkmark"][step]
        return ZStack {
            Theme.paperDeep
            // Halftone-style dot field, echoing the palette's reference image.
            Canvas { ctx, size in
                let spacing: CGFloat = 9
                for y in stride(from: 0, through: size.height, by: spacing) {
                    for x in stride(from: 0, through: size.width, by: spacing) {
                        let dx = (x - size.width * 0.62) / size.width, dy = (y - size.height * 0.4) / size.height
                        let r = max(0, 2.4 - 6 * (dx * dx + dy * dy)) * (0.6 + 0.4 * sin(Double(x + y) / 60))
                        guard r > 0.15 else { continue }
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                                 with: .color(Theme.accent.opacity(0.55)))
                    }
                }
            }
            Group {
                if symbol.isEmpty {
                    // First step: the app's own icon.
                    // Load the .icns itself: applicationIconImage can be a small cached copy that blurs when enlarged.
                    Image(nsImage: Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage)
                        .resizable().interpolation(.high).frame(width: 180, height: 180)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 96, weight: .ultraLight))
                        .foregroundStyle(Theme.ink)
                }
            }
            .id(step)
            .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}
