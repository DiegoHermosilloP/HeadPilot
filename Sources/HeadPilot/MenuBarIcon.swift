import AppKit

/// HeadPilot's menu bar glyph: a head seen from above with a nose and turning arcs,
/// drawn as a template image so macOS tints it for light/dark menu bars.
enum MenuBarIcon {
    static func make(paused: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            let c = NSPoint(x: 10, y: 8.2)

            // Head
            let head = NSBezierPath(ovalIn: NSRect(x: c.x - 4.6, y: c.y - 4.6, width: 9.2, height: 9.2))
            if paused {
                head.lineWidth = 1.5
                head.stroke()
            } else {
                head.fill()
            }
            // Nose
            let nose = NSBezierPath()
            nose.move(to: NSPoint(x: c.x, y: c.y + 7.6))
            nose.line(to: NSPoint(x: c.x - 2.2, y: c.y + 4.2))
            nose.line(to: NSPoint(x: c.x + 2.2, y: c.y + 4.2))
            nose.close()
            nose.fill()
            // Turning arcs (hidden when paused)
            if !paused {
                for (start, end) in [(150.0, 210.0), (-30.0, 30.0)] {
                    let arc = NSBezierPath()
                    arc.appendArc(withCenter: c, radius: 7.6, startAngle: start, endAngle: end)
                    arc.lineWidth = 1.6
                    arc.lineCapStyle = .round
                    arc.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = paused ? "HeadPilot, paused" : "HeadPilot"
        return image
    }
}
