import AppKit

/// A small click-through ring drawn around the locked spot, so you can see a nod will click there.
final class LockRing {
    private let size: CGFloat = 44
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .screenSaver
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = RingView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        return p
    }()

    /// - Parameter point: CG (top-left origin) coordinates, or nil to hide.
    func show(at point: CGPoint?) {
        guard let point else { panel.orderOut(nil); return }
        // Convert from CG (top-left of the main display) to Cocoa (bottom-left) coordinates.
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let cocoa = NSPoint(x: point.x, y: mainHeight - point.y)
        panel.setFrame(NSRect(x: cocoa.x - size / 2, y: cocoa.y - size / 2, width: size, height: size), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
    }
}

private final class RingView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 4, dy: 4)
        let path = NSBezierPath(ovalIn: r)
        path.lineWidth = 3
        NSColor.black.withAlphaComponent(0.35).setStroke()
        path.stroke()
        let inner = NSBezierPath(ovalIn: r.insetBy(dx: 1.5, dy: 1.5))
        inner.lineWidth = 2
        NSColor.controlAccentColor.setStroke()
        inner.stroke()
    }
}
