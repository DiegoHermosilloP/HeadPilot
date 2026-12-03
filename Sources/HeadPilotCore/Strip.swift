import Foundation

/// Lays windows out as one left-to-right row and decides where a flick goes.
///
/// Windows are ordered by their horizontal center; windows with the same center
/// (e.g. two maximized windows stacked on top of each other) are ordered by ID so the
/// order is stable no matter which one is in front.
public enum Strip {
    public struct Item: Equatable {
        public let id: UInt32
        public let centerX: Double
        public init(id: UInt32, centerX: Double) { self.id = id; self.centerX = centerX }
    }

    public enum Step: Equatable {
        case window(id: UInt32)   // focus this window
        case pastEdge             // already at the end of the row: go to the next display / Space
    }

    public static func ordered(_ items: [Item]) -> [Item] {
        items.sorted { $0.centerX != $1.centerX ? $0.centerX < $1.centerX : $0.id < $1.id }
    }

    /// - Parameters:
    ///   - current: the focused window, if it is in `items`.
    ///   - fromX: where to start when there's no focused window in the row (e.g. the cursor).
    ///   - direction: -1 = left, +1 = right.
    public static func step(items: [Item], current: UInt32?, fromX: Double, direction: Int) -> Step {
        let row = ordered(items)
        if let current, let i = row.firstIndex(where: { $0.id == current }) {
            let j = i + direction
            return row.indices.contains(j) ? .window(id: row[j].id) : .pastEdge
        }
        // Nothing focused in this row: take the nearest window on that side of `fromX`.
        let side = direction > 0 ? row.first { $0.centerX > fromX } : row.last { $0.centerX < fromX }
        return side.map { .window(id: $0.id) } ?? .pastEdge
    }

    /// Which window to focus when arriving on a display from the left (+1) or right (-1).
    public static func entry(items: [Item], direction: Int) -> UInt32? {
        let row = ordered(items)
        return (direction > 0 ? row.first : row.last)?.id
    }
}
