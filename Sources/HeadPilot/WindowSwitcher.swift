import AppKit
import ApplicationServices

enum SwitchMode: String, CaseIterable {
    case auto, displays, windows

    var title: String {
        switch self {
        case .auto: return "Auto (displays if more than one)"
        case .displays: return "Between displays"
        case .windows: return "Between windows"
        }
    }
}

/// Moves focus to the window or display to the left/right of the current one.
/// All geometry uses global "CG" coordinates: origin at the top-left of the main display, y grows down.
final class WindowSwitcher {
    struct Window {
        let pid: pid_t
        let bounds: CGRect
        var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    }

    var moveCursor = true

    /// - Parameter direction: -1 = left, +1 = right.
    /// - Returns: a short description of what happened, for the on-screen feedback.
    @discardableResult
    func switchFocus(direction: Int, mode: SwitchMode) -> String? {
        let windows = visibleWindows()
        let current = currentWindow(in: windows)
        let displays = activeDisplays()

        let useDisplays: Bool
        switch mode {
        case .auto: useDisplays = displays.count > 1
        case .displays: useDisplays = true
        case .windows: useDisplays = false
        }

        if useDisplays {
            return switchDisplay(direction: direction, windows: windows, current: current, displays: displays)
        } else {
            return switchWindow(direction: direction, windows: windows, current: current)
        }
    }

    // MARK: - Displays

    private func switchDisplay(direction: Int, windows: [Window], current: Window?, displays: [CGRect]) -> String? {
        guard displays.count > 1 else { return nil }
        let reference = current?.center ?? mouseLocation()
        let idx = displays.firstIndex { $0.contains(reference) } ?? 0
        let target = idx + direction
        guard displays.indices.contains(target) else { return nil }
        let screen = displays[target]

        // Frontmost window whose center is on the target display (window list is front-to-back).
        if let w = windows.first(where: { screen.contains($0.center) }) {
            focus(w)
            if moveCursor { warpCursor(to: w.center) }
        } else if moveCursor {
            warpCursor(to: CGPoint(x: screen.midX, y: screen.midY))
        }
        return "Display \(target + 1)"
    }

    private func activeDisplays() -> [CGRect] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return ids.map { CGDisplayBounds($0) }
            .sorted { $0.minX != $1.minX ? $0.minX < $1.minX : $0.minY < $1.minY }
    }

    // MARK: - Windows

    private func switchWindow(direction: Int, windows: [Window], current: Window?) -> String? {
        let origin = current?.center ?? mouseLocation()
        let candidates = windows.filter { w in
            guard let c = current, w.pid == c.pid, w.bounds == c.bounds else {
                let dx = w.center.x - origin.x
                return direction < 0 ? dx < -20 : dx > 20
            }
            return false
        }
        // Prefer the nearest window horizontally, with a small penalty for vertical offset.
        guard let target = candidates.min(by: { score($0, origin) < score($1, origin) }) else { return nil }
        focus(target)
        if moveCursor { warpCursor(to: target.center) }
        return NSRunningApplication(processIdentifier: target.pid)?.localizedName
    }

    private func score(_ w: Window, _ origin: CGPoint) -> CGFloat {
        abs(w.center.x - origin.x) + 0.5 * abs(w.center.y - origin.y)
    }

    // MARK: - Window list & focus

    /// On-screen, normal-level windows, front-to-back.
    func visibleWindows() -> [Window] {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let me = getpid()
        return list.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int) == 0,
                  let pid = d[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let bd = d[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bd as CFDictionary),
                  rect.width >= 120, rect.height >= 80,
                  (d[kCGWindowAlpha as String] as? Double ?? 1) > 0.1
            else { return nil }
            return Window(pid: pid, bounds: rect)
        }
    }

    private func currentWindow(in windows: [Window]) -> Window? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return windows.first }
        return windows.first { $0.pid == pid } ?? windows.first
    }

    private func focus(_ w: Window) {
        let app = AXUIElementCreateApplication(w.pid)
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
           let axWindows = value as? [AXUIElement],
           let match = axWindows.min(by: { distance(frame(of: $0), w.bounds) < distance(frame(of: $1), w.bounds) }) {
            AXUIElementPerformAction(match, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(match, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(app, kAXFocusedWindowAttribute as CFString, match)
        }
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        NSRunningApplication(processIdentifier: w.pid)?.activate()
    }

    private func frame(of el: AXUIElement) -> CGRect {
        var pos = CGPoint.zero, size = CGSize.zero
        var v: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &v) == .success, let v {
            AXValueGetValue(v as! AXValue, .cgPoint, &pos)
        }
        if AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &v) == .success, let v {
            AXValueGetValue(v as! AXValue, .cgSize, &size)
        }
        return CGRect(origin: pos, size: size)
    }

    private func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.width - b.width) + abs(a.height - b.height)
    }

    // MARK: - Cursor

    private func mouseLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func warpCursor(to p: CGPoint) {
        CGWarpMouseCursorPosition(p)
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}
