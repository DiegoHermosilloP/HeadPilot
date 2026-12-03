import AppKit
import ApplicationServices
import HeadPilotCore

/// Private but long-stable API (used by most window managers) that gives an AX window's CGWindowID.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

enum SwitchMode: String, CaseIterable {
    case auto, displays, windows, spaces

    var title: String {
        switch self {
        case .auto: return "Auto (windows, then displays, then Spaces)"
        case .displays: return "Between displays only"
        case .windows: return "Between windows, then Spaces"
        case .spaces: return "Between Spaces / full-screen apps only"
        }
    }
}

/// Moves focus to the window or display to the left/right of the current one.
/// All geometry uses global "CG" coordinates: origin at the top-left of the main display, y grows down.
final class WindowSwitcher {
    struct Window {
        let id: CGWindowID
        let pid: pid_t
        let bounds: CGRect
        let ax: AXUIElement?
        var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    }

    var moveCursor = true

    /// Everything is one row, left to right: the windows on this display, then past the edge
    /// the next display (if there is one on that side), then the next Space / full-screen app.
    ///
    /// - Parameters:
    ///   - direction: -1 = left, +1 = right.
    ///   - skipWindows: a big head turn: jump past the remaining windows on this display
    ///     straight to the next display / Space.
    /// - Returns: a short description of what happened, for the on-screen feedback.
    @discardableResult
    func switchFocus(direction: Int, mode: SwitchMode, skipWindows: Bool = false) -> String? {
        let windows = visibleWindows()
        let current = currentWindow(in: windows)
        let displays = activeDisplays()

        DebugLog.log("switch  dir=\(direction) skip=\(skipWindows) mode=\(mode.rawValue) displays=\(displays.map { describe($0) })")
        DebugLog.log("        current=\(current.map(describe) ?? "nil")")
        for w in windows.prefix(12) { DebugLog.log("        window \(describe(w))") }

        switch mode {
        case .spaces:
            return switchSpace(direction: direction)
        case .displays:
            return switchDisplay(direction: direction, windows: windows, current: current, displays: displays)
        case .windows:
            if skipWindows { return switchSpace(direction: direction) }
            return switchWithinDisplay(direction: direction, windows: windows, current: current, displays: displays)
                ?? switchSpace(direction: direction)
        case .auto:
            let within = skipWindows ? nil
                : switchWithinDisplay(direction: direction, windows: windows, current: current, displays: displays)
            return within
                ?? switchDisplay(direction: direction, windows: windows, current: current, displays: displays)
                ?? switchSpace(direction: direction)
        }
    }

    // MARK: - Windows

    /// The windows on the display we're on, as a left-to-right row.
    private func row(on screen: CGRect, _ windows: [Window]) -> [Window] {
        windows.filter { screen.contains($0.center) }
    }

    private func displayIndex(of current: Window?, _ displays: [CGRect]) -> Int {
        let reference = current?.center ?? mouseLocation()
        return displays.firstIndex { $0.contains(reference) } ?? 0
    }

    /// Next window along the row on this display, or nil at the edge.
    private func switchWithinDisplay(direction: Int, windows: [Window], current: Window?, displays: [CGRect]) -> String? {
        guard !displays.isEmpty else { return nil }
        let here = row(on: displays[displayIndex(of: current, displays)], windows)
        let items = here.map { Strip.Item(id: $0.id, centerX: $0.center.x) }
        let step = Strip.step(items: items, current: current?.id, fromX: mouseLocation().x, direction: direction)
        DebugLog.log("        row=\(Strip.ordered(items).map(\.id)) step=\(step)")
        guard case .window(let id) = step, let target = here.first(where: { $0.id == id }) else { return nil }
        focus(target)
        if moveCursor { warpCursor(to: target.center) }
        return NSRunningApplication(processIdentifier: target.pid)?.localizedName
    }

    // MARK: - Displays

    /// Moves to the display on that side, focusing its nearest window
    /// (its left-most when moving right, its right-most when moving left). Nil if there's none.
    private func switchDisplay(direction: Int, windows: [Window], current: Window?, displays: [CGRect]) -> String? {
        guard displays.count > 1 else { return nil }
        let target = displayIndex(of: current, displays) + direction
        guard displays.indices.contains(target) else { return nil }
        let screen = displays[target]
        let there = row(on: screen, windows)
        let items = there.map { Strip.Item(id: $0.id, centerX: $0.center.x) }
        if let id = Strip.entry(items: items, direction: direction), let w = there.first(where: { $0.id == id }) {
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

    // MARK: - Spaces

    /// Sends ⌃← / ⌃→ ("Move left/right a space"), which also moves between full-screen apps.
    private func switchSpace(direction: Int) -> String? {
        let key: CGKeyCode = direction < 0 ? 0x7B : 0x7C   // left / right arrow
        let src = CGEventSource(stateID: .hidSystemState)
        // Arrow keys carry the fn and numeric-pad flags; macOS needs them to match the Spaces shortcut.
        let flags: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down) else { continue }
            e.flags = flags
            e.post(tap: .cghidEventTap)
        }
        DebugLog.log("        → Space \(direction < 0 ? "left" : "right")")
        return "Space"
    }

    private func describe(_ r: CGRect) -> String {
        "[\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))]"
    }

    private func describe(_ w: Window) -> String {
        "\(NSRunningApplication(processIdentifier: w.pid)?.localizedName ?? "?") \(describe(w.bounds))"
    }

    // MARK: - Window list & focus

    /// On-screen, real app windows, front-to-back.
    ///
    /// The CG window list also contains helper windows that aren't really windows to the user,
    /// e.g. the thin tab-bar strips Chrome creates in full screen. So we only keep windows that the
    /// Accessibility API reports as standard windows, matched by their exact window ID.
    func visibleWindows() -> [Window] {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let me = getpid()
        var axCache: [pid_t: [CGWindowID: AXUIElement]?] = [:]

        return list.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int) == 0,
                  let pid = d[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let number = d[kCGWindowNumber as String] as? Int,
                  let bd = d[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bd as CFDictionary),
                  rect.width >= 120, rect.height >= 80,
                  (d[kCGWindowAlpha as String] as? Double ?? 1) > 0.1
            else { return nil }
            let id = CGWindowID(number)

            if axCache[pid] == nil { axCache[pid] = standardWindows(of: pid) }
            if let known = axCache[pid] ?? nil {
                // The app told us its real windows: skip anything else.
                guard let el = known[id] else { return nil }
                return Window(id: id, pid: pid, bounds: rect, ax: el)
            }
            // App didn't answer Accessibility queries: fall back to a size check.
            guard rect.height >= 200 else { return nil }
            return Window(id: id, pid: pid, bounds: rect, ax: nil)
        }
    }

    /// The app's standard windows keyed by window ID, or nil if the app can't be queried.
    private func standardWindows(of pid: pid_t) -> [CGWindowID: AXUIElement]? {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let axWindows = value as? [AXUIElement] else { return nil }
        var result: [CGWindowID: AXUIElement] = [:]
        for el in axWindows {
            var sub: CFTypeRef?
            AXUIElementCopyAttributeValue(el, kAXSubroleAttribute as CFString, &sub)
            let subrole = sub as? String
            guard subrole == kAXStandardWindowSubrole as String || subrole == kAXDialogSubrole as String else { continue }
            var wid: CGWindowID = 0
            if _AXUIElementGetWindow(el, &wid) == .success, wid != 0 { result[wid] = el }
        }
        return result
    }

    private func currentWindow(in windows: [Window]) -> Window? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return windows.first }
        return windows.first { $0.pid == pid } ?? windows.first
    }

    private func focus(_ w: Window) {
        let app = AXUIElementCreateApplication(w.pid)
        var target = w.ax
        if target == nil {
            // No exact match known: pick the AX window whose frame is closest.
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
               let axWindows = value as? [AXUIElement] {
                target = axWindows.min(by: { distance(frame(of: $0), w.bounds) < distance(frame(of: $1), w.bounds) })
            }
        }
        if let el = target {
            AXUIElementPerformAction(el, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(el, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(app, kAXFocusedWindowAttribute as CFString, el)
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
