import Foundation

public struct PointerConfig: Equatable {
    /// Pixels of cursor travel per radian of head rotation (~1400 → about 24 px per degree).
    public var speed: Double = 1400
    /// Head rotation slower than this (rad/s) is ignored, so small wobbles don't move the cursor.
    public var deadZone: Double = 0.12
    /// Extra speed for fast movements: big turns cross the screen, slow ones stay precise.
    public var acceleration: Double = 0.4
    /// 0 = raw, closer to 1 = smoother but laggier.
    public var smoothing: Double = 0.5

    public var invertX = false
    public var invertY = false

    public init() {}
}

/// Turns head rotation speed into cursor movement, like a mouse:
/// move your head and the cursor moves; hold still and it stays put.
/// This uses rotation *rate* rather than absolute angle, so it doesn't suffer from yaw drift.
public struct PointerMapper {
    public var config: PointerConfig
    private var yawRate = 0.0
    private var pitchRate = 0.0
    private var lastTime: TimeInterval?

    public init(config: PointerConfig = PointerConfig()) { self.config = config }

    public mutating func reset() {
        yawRate = 0; pitchRate = 0; lastTime = nil
    }

    /// Cursor movement in screen pixels for this sample. +dx = right, +dy = down.
    public mutating func delta(for s: MotionSample) -> (dx: Double, dy: Double) {
        let dt = lastTime.map { min(max(s.time - $0, 0), 0.1) } ?? 0
        lastTime = s.time

        let a = 1 - min(max(config.smoothing, 0), 0.95)
        yawRate += a * (s.yawRate - yawRate)
        pitchRate += a * (s.pitchRate - pitchRate)

        // Turning right is a negative yaw rate; looking down is a negative pitch rate.
        var dx = -shaped(yawRate) * config.speed * dt
        var dy = -shaped(pitchRate) * config.speed * dt
        if config.invertX { dx = -dx }
        if config.invertY { dy = -dy }
        return (dx, dy)
    }

    private func shaped(_ rate: Double) -> Double {
        let m = max(0, abs(rate) - config.deadZone)
        return (rate < 0 ? -1 : 1) * m * (1 + config.acceleration * m)
    }
}

// MARK: - Look to point (calibrated, absolute)

public struct AbsolutePointerConfig: Equatable {
    /// Head turn (radians) from neutral that reaches the left/right edge of the screen.
    public var rangeX: Double = 20 * .pi / 180
    /// Head tilt up/down (radians) from neutral that reaches the top/bottom edge.
    public var rangeY: Double = 12 * .pi / 180
    /// 0 = raw, closer to 1 = smoother but laggier.
    public var smoothing: Double = 0.6
    public var invertX = false
    public var invertY = false

    public init() {}
}

/// Maps head *angle* to a screen position: looking at the calibration target puts the cursor
/// at the screen center, turning `rangeX` to either side reaches the screen edge.
public struct AbsolutePointerMapper {
    public var config: AbsolutePointerConfig
    public private(set) var neutral: (yaw: Double, pitch: Double)?
    private var smoothed: (x: Double, y: Double)?

    public init(config: AbsolutePointerConfig = AbsolutePointerConfig()) { self.config = config }

    public var isCalibrated: Bool { neutral != nil }

    /// Records the head angle the user has while looking at the center target.
    public mutating func calibrate(yaw: Double, pitch: Double) {
        neutral = (yaw, pitch)
        smoothed = nil
    }

    /// Averages a few samples so a tiny wobble at the moment of confirming doesn't skew the result.
    public mutating func calibrate(from samples: [MotionSample]) {
        guard !samples.isEmpty else { return }
        // Average yaw as a unit vector so values near ±180° don't cancel out.
        let sx = samples.map { cos($0.yaw) }.reduce(0, +), sy = samples.map { sin($0.yaw) }.reduce(0, +)
        let pitch = samples.map(\.pitch).reduce(0, +) / Double(samples.count)
        calibrate(yaw: atan2(sy, sx), pitch: pitch)
    }

    public mutating func resetSmoothing() { smoothed = nil }

    /// Cursor position within `screen` (CG coordinates: y grows downward). Nil until calibrated.
    public mutating func position(for s: MotionSample,
                                  in screen: (x: Double, y: Double, width: Double, height: Double)) -> (x: Double, y: Double)? {
        guard let n = neutral else { return nil }
        // Turning right / looking down give negative yaw / pitch deltas.
        var nx = -wrap(s.yaw - n.yaw) / config.rangeX     // -1 … +1 across the screen
        var ny = -(s.pitch - n.pitch) / config.rangeY
        if config.invertX { nx = -nx }
        if config.invertY { ny = -ny }
        let tx = screen.x + screen.width / 2 + nx * screen.width / 2
        let ty = screen.y + screen.height / 2 + ny * screen.height / 2

        let a = 1 - min(max(config.smoothing, 0), 0.95)
        if let p = smoothed {
            smoothed = (p.x + a * (tx - p.x), p.y + a * (ty - p.y))
        } else {
            smoothed = (tx, ty)
        }
        return smoothed
    }

    private func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
}
