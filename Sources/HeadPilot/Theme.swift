import SwiftUI

/// Visual language for HeadPilot's windows: warm paper, deep burgundy ink, serif headlines,
/// small tracked uppercase labels, hairline rules and square buttons.
enum Theme {
    // Palette: #FFFFFF · #EEF6FF · #FF5CAE · #00A3D9 · #0B3D91
    static let paper = Color(hex: 0xFFFFFF)
    static let paperDeep = Color(hex: 0xEEF6FF)
    static let ink = Color(hex: 0x0B3D91)       // deep blue: headlines, buttons, links
    static let accent = Color(hex: 0x00A3D9)    // cyan: switches, sliders, live readings
    static let pop = Color(hex: 0xFF5CAE)       // pink: the ✳ mark, selection, attention
    static let text = Color(hex: 0x0E2247)      // near-navy body text
    static let muted = Color(hex: 0x5D6B85)     // secondary text
    static let hairline = ink.opacity(0.12)
    static let good = accent
    static let warn = pop

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static let body = Font.system(size: 13.5)
    static let small = Font.system(size: 12)
}

/// "✳ SMALL TRACKED LABEL"
struct Eyebrow: View {
    let text: String
    var mark = true

    var body: some View {
        HStack(spacing: 10) {
            if mark { Text("✳").font(.system(size: 13)).foregroundStyle(Theme.pop) }
            Text(text.uppercased())
                .font(.system(size: 10.5, weight: .medium))
                .tracking(2.4)
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)            // normal casing, and no "✳"
        .accessibilityAddTraits(.isHeader)
    }
}

/// Big serif headline in ink.
struct Headline: View {
    let text: String
    var size: CGFloat = 40

    var body: some View {
        Text(text)
            .font(Theme.display(size))
            .tracking(-0.5)
            .lineSpacing(-4)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text.replacingOccurrences(of: "\n", with: " "))
            .accessibilityAddTraits(.isHeader)
    }
}

/// Square, solid ink button ("See the work").
struct InkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Rectangle().fill(Theme.ink.opacity(configuration.isPressed ? 0.82 : 1)))
            .contentShape(Rectangle())
    }
}

/// Text link with an arrow and an underline rule ("Meet Carafe ↗").
struct ArrowLink: View {
    let title: String
    var arrow = "↗"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 22) {
                    Text(title)
                    Text(arrow)
                }
                Rectangle().fill(Theme.ink).frame(height: 1)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(Theme.ink)
        .accessibilityLabel(title)   // the arrow is decoration
    }
}

/// Plain text tabs, the selected one in ink with an underline (like a site's top navigation).
struct TextTabs<T: Hashable>: View {
    var label: String = ""
    let options: [(title: String, value: T)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 22) {
            ForEach(options.indices, id: \.self) { i in
                let o = options[i]
                let on = o.value == selection
                Button { selection = o.value } label: {
                    VStack(spacing: 5) {
                        Text(o.title)
                            .font(.system(size: 13, weight: on ? .medium : .regular))
                            .foregroundStyle(on ? Theme.ink : Theme.muted)
                        Rectangle().fill(on ? Theme.pop : .clear).frame(height: 2)
                    }
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(o.title)
                .accessibilityValue(on ? "selected" : "")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

extension View {
    /// Paper background, light appearance, ink accents: the HeadPilot window look.
    func headPilotWindowStyle() -> some View {
        self
            .ignoresSafeArea()   // run under the transparent title bar, edge to edge
            .background(Theme.paper)
            .tint(Theme.accent)
            .environment(\.colorScheme, .light)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
