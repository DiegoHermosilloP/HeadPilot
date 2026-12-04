import AppKit

/// Full-screen overlay with a target in the middle. The user looks at it and confirms
/// with a nod (handled by AppDelegate), Space/Return, or a click. Escape cancels.
final class CalibrationOverlay {
    private var window: KeyWindow?
    private var onConfirm: (() -> Void)?
    private var onCancel: (() -> Void)?

    var isShowing: Bool { window != nil }
    /// The screen being calibrated, in CG coordinates (top-left origin).
    private(set) var screenCGFrame: CGRect = .zero

    func show(onConfirm: @escaping () -> Void, onCancel: @escaping () -> Void) {
        dismiss()
        self.onConfirm = onConfirm
        self.onCancel = onCancel

        // Calibrate the screen the cursor is on.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main!
        screenCGFrame = Self.cgFrame(of: screen)

        let w = KeyWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.level = .screenSaver
        w.isOpaque = false
        w.backgroundColor = NSColor.black.withAlphaComponent(0.55)
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = TargetView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.onKey = { [weak self] code in
            switch code {
            case 53: self?.cancel()                 // Escape
            case 49, 36, 76: self?.confirm()        // Space, Return, Enter
            default: break
            }
        }
        view.onClick = { [weak self] in self?.confirm() }
        w.contentView = view
        w.setFrame(screen.frame, display: true)
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(view)
        window = w
    }

    func confirm() {
        let cb = onConfirm
        dismiss()
        cb?()
    }

    func cancel() {
        let cb = onCancel
        dismiss()
        cb?()
    }

    /// Closes the overlay without calling either callback.
    func close() { dismiss() }

    private func dismiss() {
        window?.orderOut(nil)
        window = nil
        onConfirm = nil
        onCancel = nil
    }

    static func cgFrame(of screen: NSScreen) -> CGRect {
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        return id.map { CGDisplayBounds($0) } ?? screen.frame
    }
}

private final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class TargetView: NSView {
    var onKey: ((UInt16) -> Void)?
    var onClick: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event.keyCode) }
    override func mouseDown(with event: NSEvent) { onClick?() }

    override func draw(_ dirtyRect: NSRect) {
        let c = NSPoint(x: bounds.midX, y: bounds.midY)

        // Concentric target
        let rings: [(CGFloat, NSColor)] = [(46, .white), (34, .systemRed), (22, .white), (10, .systemRed)]
        for (r, color) in rings {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
        }

        let title = L("Look straight at the target")
        let subtitle = L("Then nod, or press Space.  Esc to cancel.")
        draw(title, size: 28, weight: .semibold, y: c.y - 110, center: c.x)
        draw(subtitle, size: 17, weight: .regular, y: c.y - 145, center: c.x)
    }

    private func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, y: CGFloat, center: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor.white,
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        s.draw(at: NSPoint(x: center - s.size().width / 2, y: y))
    }
}
