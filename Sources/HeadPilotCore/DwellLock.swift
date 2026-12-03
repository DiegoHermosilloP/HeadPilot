import Foundation

/// "Rest the cursor on something to lock onto it."
///
/// When the cursor stays within `holdRadius` for `dwell` seconds, that spot becomes the lock.
/// The lock survives small drift (up to `slack` from the locked spot); moving further releases it.
/// A click gesture that *started* while the lock was held clicks the locked spot, even though
/// the nod itself moves the cursor away.
public struct DwellLock {
    public struct Point: Equatable {
        public var x: Double, y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
        func distance(to o: Point) -> Double { hypot(x - o.x, y - o.y) }
    }

    public var dwell: TimeInterval = 0.8
    public var holdRadius: Double = 18      // how still counts as "resting" (pixels)
    public var slack: Double = 60           // how far you can drift and keep the lock (pixels)

    private var candidate: Point?
    private var candidateSince: TimeInterval = 0
    public private(set) var locked: Point?
    private var lockedAt: TimeInterval = 0
    private var releasedAt: TimeInterval?

    public init(dwell: TimeInterval = 0.8, holdRadius: Double = 18, slack: Double = 60) {
        self.dwell = dwell; self.holdRadius = holdRadius; self.slack = slack
    }

    /// Whether the lock is currently held (for the on-screen ring).
    public var isHeld: Bool { locked != nil && releasedAt == nil }

    public mutating func reset() {
        candidate = nil; locked = nil; releasedAt = nil
    }

    /// Feed the cursor position at each motion sample.
    public mutating func feed(_ p: Point, time: TimeInterval) {
        // Resting detection
        if let c = candidate, c.distance(to: p) <= holdRadius {
            if time - candidateSince >= dwell, locked == nil || releasedAt != nil || locked!.distance(to: c) > holdRadius {
                locked = c; lockedAt = time; releasedAt = nil
            }
        } else {
            candidate = p
            candidateSince = time
        }
        // Drifting too far releases the lock (remember when, so a nod that started just before still counts).
        if let l = locked, releasedAt == nil, l.distance(to: p) > slack {
            releasedAt = time
        }
    }

    /// The locked spot, if the lock was held when a gesture started at `gestureStart`.
    /// `grace` allows for the gesture start being detected a little after the head began moving.
    public func target(forGestureStartingAt gestureStart: TimeInterval, grace: TimeInterval = 0.15) -> Point? {
        guard let l = locked, lockedAt <= gestureStart + grace else { return nil }
        if let r = releasedAt, r < gestureStart - grace { return nil }
        return l
    }
}
