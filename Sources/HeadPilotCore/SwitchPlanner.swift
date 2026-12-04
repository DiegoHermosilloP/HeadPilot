import Foundation

/// Where a flick should go. Pure geometry, no system calls, so it can be unit-tested;
/// the app's WindowSwitcher gathers the windows and displays and carries out the decision.
///
/// Everything is one left-to-right row: the windows on this display, then past the edge the
/// display on that side (if any), then the next Space / full-screen app.
public enum SwitchMode: String, CaseIterable {
    case auto, displays, windows, spaces
}

public enum SwitchPlanner {
    public struct Window: Equatable {
        public let id: UInt32
        public let centerX: Double
        public let centerY: Double
        public init(id: UInt32, centerX: Double, centerY: Double) {
            self.id = id; self.centerX = centerX; self.centerY = centerY
        }
    }

    public struct Display: Equatable {
        public let x: Double, y: Double, width: Double, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
        func contains(_ px: Double, _ py: Double) -> Bool {
            px >= x && px < x + width && py >= y && py < y + height
        }
    }

    public enum Action: Equatable {
        case window(id: UInt32)                     // focus this window on the current display
        case display(index: Int, window: UInt32?)   // move to this display, focusing this window (if any)
        case space                                  // move one Space / full-screen app in the flick's direction
        case nothing                                // nowhere to go (e.g. "Displays only" at the last display)
    }

    /// - Parameters:
    ///   - windows: on-screen windows, in any order.
    ///   - current: the focused window's ID, if it's among `windows`.
    ///   - mouse: cursor position, used when no window is focused.
    ///   - displays: sorted left to right.
    ///   - direction: -1 = left, +1 = right.
    ///   - skipWindows: a big head turn: skip the rest of this display's windows.
    public static func decide(mode: SwitchMode, windows: [Window], current: UInt32?,
                              mouse: (x: Double, y: Double), displays: [Display],
                              direction: Int, skipWindows: Bool = false) -> Action {
        let focused = windows.first { $0.id == current }
        let ref = focused.map { ($0.centerX, $0.centerY) } ?? (mouse.x, mouse.y)
        let here = displays.firstIndex { $0.contains(ref.0, ref.1) } ?? 0

        func row(on index: Int) -> [Strip.Item] {
            guard displays.indices.contains(index) else { return [] }
            return windows.filter { displays[index].contains($0.centerX, $0.centerY) }
                .map { Strip.Item(id: $0.id, centerX: $0.centerX) }
        }

        func withinDisplay() -> Action? {
            guard !displays.isEmpty else { return nil }
            if case .window(let id) = Strip.step(items: row(on: here), current: focused?.id,
                                                fromX: mouse.x, direction: direction) {
                return .window(id: id)
            }
            return nil
        }

        func nextDisplay() -> Action? {
            let target = here + direction
            guard displays.count > 1, displays.indices.contains(target) else { return nil }
            return .display(index: target, window: Strip.entry(items: row(on: target), direction: direction))
        }

        switch mode {
        case .spaces:
            return .space
        case .displays:
            return nextDisplay() ?? .nothing
        case .windows:
            return (skipWindows ? nil : withinDisplay()) ?? .space
        case .auto:
            return (skipWindows ? nil : withinDisplay()) ?? nextDisplay() ?? .space
        }
    }
}
