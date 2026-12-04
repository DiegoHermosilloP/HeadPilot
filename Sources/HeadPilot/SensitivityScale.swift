import SwiftUI
import HeadPilotCore

/// Shows what each sensitivity level asks of you: a speed scale per gesture with the
/// Low / Medium / High thresholds marked, your current setting, and (live) how fast you just moved.
struct SensitivityScale: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ScaleRow(title: "Quick turn (flick)",
                     detail: { c in String(format: L("Turn faster than %.0f°/s, at least %.0f°"), deg(c.flickRate), deg(c.flickMinAngle)) },
                     threshold: { $0.flickRate },
                     level: settings.sensitivityLevel,
                     yourSpeed: live.peakTurnRate)
            ScaleRow(title: "Nod and tilt",
                     detail: { c in String(format: L("Nod or tilt faster than %.0f°/s, at least %.0f°"), deg(c.nodRate), deg(c.nodMinAngle)) },
                     threshold: { $0.nodRate },
                     level: settings.sensitivityLevel,
                     yourSpeed: live.peakNodRate)
            HStack(spacing: 16) {
                legend(color: Theme.pop, text: "Your setting")
                legend(color: Theme.accent.opacity(0.35), text: "Counts as a gesture", square: true)
                if live.airpodsConnected { legend(color: Theme.ink, text: "How fast you just moved") }
            }
            .font(Theme.small).foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
    }

    private func legend(color: Color, text: String, square: Bool = false) -> some View {
        HStack(spacing: 6) {
            if square { Rectangle().fill(color).frame(width: 12, height: 8) }
            else { Circle().fill(color).frame(width: 7, height: 7) }
            Text(L(text))
        }
    }
}

private func deg(_ r: Double) -> Double { r * 180 / .pi }

private struct ScaleRow: View {
    let title: String
    let detail: (GestureConfig) -> String
    let threshold: (GestureConfig) -> Double
    let level: Double
    let yourSpeed: Double

    private let presets: [(String, Double)] = [("Low", Sensitivity.low.level), ("Medium", Sensitivity.medium.level),
                                               ("High", Sensitivity.high.level)]

    var body: some View {
        let current = threshold(GestureConfig.forLevel(level))
        // Scale from 0 to a bit past the hardest setting (level 0).
        let maxSpeed = threshold(GestureConfig.forLevel(0)) * 1.15

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L(title)).font(.system(size: 14)).foregroundStyle(Theme.text)
                Spacer()
                Text(detail(GestureConfig.forLevel(level)))
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.muted)
            }
            GeometryReader { geo in
                let w = geo.size.width
                // Faster on the left, gentler on the right, so it reads the same way as the
                // Less ↔ More slider above it (Low on the left, High on the right).
                let x = { (speed: Double) in (1 - CGFloat(min(speed, maxSpeed) / maxSpeed)) * w }
                ZStack(alignment: .topLeading) {
                    // Track; movements faster than your setting (to its left) count.
                    Rectangle().fill(Theme.paper).frame(height: 10).offset(y: 14)
                    Rectangle().fill(Theme.accent.opacity(0.35))
                        .frame(width: max(0, x(current)), height: 10)
                        .offset(y: 14)

                    // Preset ticks with labels above.
                    ForEach(presets, id: \.0) { name, presetLevel in
                        let px = x(threshold(GestureConfig.forLevel(presetLevel)))
                        Rectangle().fill(Theme.ink.opacity(0.45)).frame(width: 1, height: 16).offset(x: px, y: 11)
                        Text(L(name))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .fixedSize()
                            .offset(x: px - 16, y: -2)
                    }

                    // Your setting.
                    Rectangle().fill(Theme.pop).frame(width: 3, height: 24).offset(x: x(current) - 1.5, y: 7)

                    // How fast you just moved.
                    if yourSpeed > 0.05 {
                        Triangle()
                            .fill(Theme.ink)
                            .frame(width: 10, height: 8)
                            .offset(x: x(yourSpeed) - 5, y: 28)
                            .animation(.easeOut(duration: 0.12), value: yourSpeed)
                    }
                }
            }
            .frame(height: 38)
            HStack {
                Text(String(format: L("← Faster · %.0f°/s"), deg(maxSpeed)))
                Spacer()
                Text(L("Gentler →"))
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Theme.muted.opacity(0.8))
        }
        .animation(.easeOut(duration: 0.15), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(title))
        .accessibilityValue(detail(GestureConfig.forLevel(level)))
    }
}

private struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
