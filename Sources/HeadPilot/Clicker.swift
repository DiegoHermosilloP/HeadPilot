import AppKit

/// Posts synthetic mouse clicks at the current cursor position.
/// Two left clicks close together in time are sent as a real double click.
final class Clicker {
    private var lastClickTime: TimeInterval = 0
    private var lastClickLocation: CGPoint = .zero
    private var clickCount = 0

    @discardableResult
    func leftClick(at point: CGPoint? = nil) -> String {
        let loc = point ?? cursor()
        let now = ProcessInfo.processInfo.systemUptime
        let close = hypot(loc.x - lastClickLocation.x, loc.y - lastClickLocation.y) < 6
        if close && now - lastClickTime <= NSEvent.doubleClickInterval {
            clickCount = min(clickCount + 1, 3)
        } else {
            clickCount = 1
        }
        lastClickTime = now
        lastClickLocation = loc
        post(.leftMouseDown, .leftMouseUp, button: .left, at: loc, count: clickCount)
        switch clickCount {
        case 2: return "Double click"
        case 3: return "Triple click"
        default: return "Click"
        }
    }

    @discardableResult
    func rightClick(at point: CGPoint? = nil) -> String {
        post(.rightMouseDown, .rightMouseUp, button: .right, at: point ?? cursor(), count: 1)
        return "Right click"
    }

    private func cursor() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

    private func post(_ down: CGEventType, _ up: CGEventType, button: CGMouseButton, at p: CGPoint, count: Int) {
        let src = CGEventSource(stateID: .hidSystemState)
        for type in [down, up] {
            guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { continue }
            e.setIntegerValueField(.mouseEventClickState, value: Int64(count))
            e.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            e.post(tap: .cghidEventTap)
        }
    }
}
