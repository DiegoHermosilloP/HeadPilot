import SwiftUI

/// Short explanations shown by the ⓘ buttons. Kept together so the wording is easy to review.
enum Help {
    static let sensitivity = """
        How easily head movements count as gestures. Higher means gentler movements are enough.

        If gestures don't register, move it up. If looking around triggers things by accident, move it down. It applies to flicks, nods and tilts.
        """
    static let bigTurn = """
        A normal flick moves one window to the side. A bigger head turn skips the remaining windows on this screen and goes straight to the next display or Space.

        Test & Tune shows the angle of every flick, so you can set this between your small and big turns.
        """
    static let switchMode = """
        Auto: the next window on this screen, then the next display, then the next Space or full-screen app.

        Displays only: jumps between monitors.
        Windows, then Spaces: ignores other displays.
        Spaces only: like pressing ⌃← / ⌃→.
        """
    static let stillness = """
        A nod or tilt only counts if your head was still for a moment just before it.

        This stops the nodding you do while talking or listening from clicking things. Turn it off if clicks feel hard to trigger.
        """
    static let pointerStyle = """
        Look to point: the cursor goes where your head points. You set the center by looking at a target. Best for precise, hands-free use.

        Move like a mouse: the cursor moves while your head moves and stops when you stop. No calibration needed.
        """
    static let dwellLock = """
        Rest the cursor on something for a moment and a ring locks onto it. A nod then clicks that spot, even if your head drifted a little or the nod moved the cursor.

        Nods made while you're steering, without resting first, are ignored, so you don't click by accident.
        """
    static let stopOnMouse = """
        Grabbing the mouse or trackpad turns the head pointer off, so the two don't fight. Small bumps are ignored.
        """
    static let toEdge = """
        How far you turn (or tilt) your head from the center to reach the edge of the screen. Smaller means less head movement, but less precision.
        """
    static let smoothing = """
        Smooths out small shakes in your head movement. More smoothing gives a steadier cursor that follows a little later.
        """
    static let deadZone = """
        Head movements slower than this don't move the cursor, so it stays put while you hold still.
        """
    static let wiggleRoom = """
        How far the cursor can drift from a locked spot and still click it. Moving further releases the lock.
        """
    static let reverse = """
        Flip a direction if it's backwards for you, e.g. turning right moves you left. This can differ between AirPods models.
        """
    static let eyeClick = """
        Uses the Mac's camera to see when you close your eyes. Rest the cursor on something until the ring appears, then close your eyes until the ring fills: that's a click. Open them early to cancel.

        Normal blinks are too short to count, and blinks while the cursor is moving are ignored. Frames are analyzed on this Mac and never saved or sent. The camera is only on while this is turned on.
        """
    static let eyeBlinkTime = """
        How long to keep your eyes closed for a click. Natural blinks last about 0.1 to 0.4 seconds, so stay above that.
        """
    static let recording = """
        Saves every head-motion reading while you make some movements, for tuning sensitivity to how you move. While recording, gestures are shown but nothing is switched or clicked.
        """
}

/// A small ⓘ button that shows an explanation in a popover.
struct InfoButton: View {
    let title: String
    let text: String
    @State private var shown = false

    var body: some View {
        Button { shown.toggle() } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("What's this?")
        .accessibilityLabel(String(format: L("About %@"), L(title)))
        .popover(isPresented: $shown, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 10) {
                Eyebrow(text: title, mark: true)
                Text(L(text))
                    .font(Theme.body)
                    .foregroundStyle(Theme.text)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(width: 320, alignment: .leading)
            .background(Theme.paper)
        }
    }
}

/// Title (+ⓘ) with an optional description underneath.
struct RowLabel: View {
    let title: String
    var subtitle: String? = nil
    var info: String? = nil
    /// True when the row's control already carries this text as its label and hint,
    /// so VoiceOver doesn't read it twice. The ⓘ button stays reachable either way.
    var spokenByControl = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(L(title)).font(.system(size: 14)).foregroundStyle(Theme.text)
                    .accessibilityHidden(spokenByControl)
                if let info { InfoButton(title: title, text: info) }
            }
            if let subtitle {
                Text(L(subtitle)).font(Theme.small).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(spokenByControl)
            }
        }
    }
}

/// One settings line: label on the left, control on the right, hairline underneath.
struct Row<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    var info: String? = nil
    var spokenByControl = false
    @ViewBuilder let control: () -> Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 24) {
                RowLabel(title: title, subtitle: subtitle, info: info, spokenByControl: spokenByControl)
                Spacer(minLength: 12)
                control()
            }
            .padding(.vertical, 13)
            Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
        }
    }
}

/// A titled block of rows: small tracked label, a rule, then the rows.
struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: title, mark: false).padding(.bottom, 10)
            Rectangle().fill(Theme.ink.opacity(0.5)).frame(height: 1)
            content()
        }
        .padding(.top, 34)
    }
}

/// "Show advanced ↓" disclosure in the same link style.
struct AdvancedDisclosure<Content: View>: View {
    var title = "Advanced"
    @State private var open = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ArrowLink(title: open ? "Hide \(title.lowercased())" : "Show \(title.lowercased())",
                      arrow: open ? "↑" : "↓") {
                withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
            }
            .padding(.top, 30)
            if open {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .transition(.opacity)
            }
        }
    }
}

struct SettingToggle: View {
    let title: String
    var subtitle: String? = nil
    var info: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Row(title: title, subtitle: subtitle, info: info, spokenByControl: true) {
            Toggle(L(title), isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(Theme.accent)
                .accessibilityHint(subtitle.map(L) ?? "")
        }
    }
}

struct SettingSlider: View {
    let title: String
    var subtitle: String? = nil
    var info: String? = nil
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        Row(title: title, subtitle: subtitle, info: info, spokenByControl: true) {
            HStack(spacing: 12) {
                Slider(value: $value, in: range).tint(Theme.accent).frame(width: 200)
                    .accessibilityLabel(L(title))
                    .accessibilityValue(format(value))
                    .accessibilityHint(subtitle.map(L) ?? "")
                Text(format(value))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 58, alignment: .trailing)
                    .accessibilityHidden(true)   // the slider announces its value
            }
        }
    }
}

/// ● status line, with a fix-it link when something's missing.
struct StatusRow: View {
    let title: String
    let ok: Bool
    let detail: String
    var fix: (title: String, run: () -> Void)? = nil
    /// Not granted yet, but nothing to fix either (e.g. macOS hasn't asked yet).
    var pending = false

    var body: some View {
        Row(title: title, subtitle: ok ? nil : detail) {
            if let fix, !ok {
                ArrowLink(title: fix.title, action: fix.run)
                    .accessibilityLabel("\(L(fix.title)) \(L(title))")
            } else {
                HStack(spacing: 8) {
                    Circle()
                        .fill(ok ? Theme.good : (pending ? Theme.muted.opacity(0.4) : Theme.warn))
                        .frame(width: 7, height: 7)
                    Text(L(ok ? detail : (pending ? "Not yet" : "Needed"))).font(Theme.small).foregroundStyle(Theme.muted)
                }
            }
        }
        .accessibilityElement(children: (fix != nil && !ok) ? .contain : .combine)
    }
}

struct ShortcutRow: View {
    let keys: String
    let action: String

    var body: some View {
        Row(title: action) {
            Text(keys)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .overlay(Rectangle().stroke(Theme.ink.opacity(0.35), lineWidth: 1))
                .accessibilityLabel(Self.spoken(keys))
        }
        .accessibilityElement(children: .combine)
    }

    /// "⌃⌥P" → "Control Option P", so VoiceOver reads shortcuts sensibly.
    static func spoken(_ keys: String) -> String {
        keys.map { c -> String in
            switch c {
            case "⌃": return "Control"
            case "⌥": return "Option"
            case "⇧": return "Shift"
            case "⌘": return "Command"
            default: return String(c)
            }
        }.joined(separator: " ")
    }
}
