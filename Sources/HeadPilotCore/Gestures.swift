import Foundation

/// One reading of head orientation from the AirPods.
/// Angles are in radians, rates in radians per second.
public struct MotionSample: Equatable {
    public var time: TimeInterval
    public var pitch: Double   // nod axis (up/down)
    public var roll: Double    // tilt axis (ear toward shoulder)
    public var yaw: Double     // turn axis (left/right)
    public var pitchRate: Double
    public var rollRate: Double
    public var yawRate: Double

    public init(time: TimeInterval,
                pitch: Double = 0, roll: Double = 0, yaw: Double = 0,
                pitchRate: Double = 0, rollRate: Double = 0, yawRate: Double = 0) {
        self.time = time
        self.pitch = pitch; self.roll = roll; self.yaw = yaw
        self.pitchRate = pitchRate; self.rollRate = rollRate; self.yawRate = yawRate
    }
}

public enum Gesture: String, Equatable, CaseIterable {
    case flickLeft, flickRight   // quick head turn → switch window/display
    case nod                     // quick down-and-back → left click (double nod = double click)
    case tiltLeft, tiltRight     // quick ear-to-shoulder and back → right click
}

public enum Sensitivity: String, CaseIterable {
    case low, medium, high

    /// Where this preset sits on the 0–100 sensitivity slider.
    public var level: Double {
        switch self {
        case .low: return 30
        case .medium: return 60
        case .high: return 80
        }
    }

    /// The preset at exactly this slider level, if any.
    public static func matching(level: Double) -> Sensitivity? {
        allCases.first { abs($0.level - level) < 0.5 }
    }

    /// Multiplier applied to the default thresholds for levels 0–80.
    /// 0 → 1.6× (hardest to trigger), 30 → 1.3× (low), 60 → 1.0× (medium), 80 → 0.8× (high).
    /// Above 80, `GestureConfig.forLevel` eases toward `GestureConfig.gentlest` instead.
    public static func scale(forLevel level: Double) -> Double {
        1.6 - min(max(level, 0), 80) / 100
    }
}

private func deg(_ d: Double) -> Double { d * .pi / 180 }

public struct GestureConfig: Equatable {
    // Flick (yaw)
    public var flickRate = 2.5                 // rad/s needed to start a flick
    public var flickMinAngle = deg(12)
    public var flickMaxDuration = 0.5          // a turn longer than this is "looking around", not a flick
    public var flickCooldown = 0.6             // ignore the head coming back to center

    // Nod (pitch)
    public var nodRate = 1.5
    public var nodMinAngle = deg(8)
    public var nodMaxDuration = 0.35
    public var nodReturnWindow = 0.5           // time allowed to bring the head back up

    // Tilt (roll)
    public var tiltRate = 1.5
    public var tiltMinAngle = deg(10)
    public var tiltMaxDuration = 0.6
    public var tiltReturnWindow = 0.7

    /// Click gestures (nod, tilt) only count if the head was still just before them.
    /// This filters out conversational nodding.
    public var requireStillness = true
    public var stillRate = 0.35                // rad/s: below this on all axes counts as "still"
    public var stillDuration = 0.25

    /// An axis must be this many times faster than the others to start a gesture.
    public var dominance = 1.5
    /// How close (fraction of the stroke angle) the head must return to the start to finish a nod/tilt.
    public var returnTolerance = 0.45

    // Sign fixes, in case a given AirPods model reports an axis the other way round.
    public var invertYaw = false
    public var invertPitch = false
    public var invertRoll = false

    public init() {}

    public static func preset(_ s: Sensitivity) -> GestureConfig {
        forLevel(s.level)
    }

    /// The most sensitive setting (level 100), based on a recording of deliberately gentle
    /// flicks (0.55–1 rad/s, 4–9°), up-first nods (~0.6 rad/s, 5–8°) and tilts (0.6–1.2 rad/s, 8–18°).
    public static let gentlest: GestureConfig = {
        var c = GestureConfig()
        c.flickRate = 0.5; c.flickMinAngle = deg(2.5)
        c.nodRate = 0.45; c.nodMinAngle = deg(2.5)
        c.tiltRate = 0.45; c.tiltMinAngle = deg(4)
        return c
    }()

    /// Config for any sensitivity level from 0 (least sensitive) to 100 (most sensitive).
    public static func forLevel(_ level: Double) -> GestureConfig {
        let level = min(max(level, 0), 100)
        if level > 80 {
            // Ease geometrically from High (80) to the recorded gentlest movements (100).
            let hi = forLevel(80), lo = gentlest
            let t = (level - 80) / 20
            func mix(_ a: Double, _ b: Double) -> Double { pow(a, 1 - t) * pow(b, t) }
            var c = hi
            c.flickRate = mix(hi.flickRate, lo.flickRate); c.flickMinAngle = mix(hi.flickMinAngle, lo.flickMinAngle)
            c.nodRate = mix(hi.nodRate, lo.nodRate); c.nodMinAngle = mix(hi.nodMinAngle, lo.nodMinAngle)
            c.tiltRate = mix(hi.tiltRate, lo.tiltRate); c.tiltMinAngle = mix(hi.tiltMinAngle, lo.tiltMinAngle)
            return c
        }
        var c = GestureConfig()
        let k = Sensitivity.scale(forLevel: level)
        c.flickRate *= k; c.flickMinAngle *= k
        c.nodRate *= k; c.nodMinAngle *= k
        c.tiltRate *= k; c.tiltMinAngle *= k
        return c
    }
}

/// A single fast movement along one axis.
struct Stroke: Equatable {
    let direction: Int        // +1 or -1
    let angle: Double         // radians travelled
    let start: TimeInterval
    let end: TimeInterval
    let startAngle: Double    // axis angle when the stroke began
}

/// Finds fast, short movements on a single axis by integrating the rotation rate.
struct StrokeTracker {
    var startRate: Double
    var minAngle: Double
    var maxDuration: Double

    private enum State { case idle, active, blocked }
    private var state = State.idle
    private var dir = 0
    private var travelled = 0.0
    private var start: TimeInterval = 0
    private var startAngle = 0.0
    private var lastTime: TimeInterval?

    init(startRate: Double, minAngle: Double, maxDuration: Double) {
        self.startRate = startRate
        self.minAngle = minAngle
        self.maxDuration = maxDuration
    }

    /// The stroke ends once speed drops below this fraction of `startRate`.
    private var endRate: Double { startRate * 0.35 }

    /// Returns `(strokeStarted, completedStroke)`.
    mutating func feed(rate: Double, angle: Double, time: TimeInterval, canStart: Bool) -> (started: Bool, stroke: Stroke?) {
        let dt = lastTime.map { min(max(time - $0, 0), 0.1) } ?? 0
        lastTime = time

        switch state {
        case .blocked:
            // A movement that was too slow/long; wait until it settles.
            if abs(rate) < endRate { state = .idle }
            return (false, nil)

        case .idle:
            guard canStart, abs(rate) >= startRate else { return (false, nil) }
            state = .active
            dir = rate > 0 ? 1 : -1
            travelled = abs(rate) * dt
            start = time - dt
            startAngle = angle - rate * dt
            return (true, nil)

        case .active:
            let along = rate * Double(dir)
            if along > endRate {
                travelled += along * dt
                if time - start > maxDuration { state = .blocked }
                return (false, nil)
            }
            state = .idle
            // The speed integral misses the slow start and tail of a movement; the change in
            // angle catches those, so use whichever is larger.
            let moved = abs(atan2(sin(angle - startAngle), cos(angle - startAngle)))
            let total = max(travelled, moved)
            guard total >= minAngle else { return (false, nil) }
            return (false, Stroke(direction: dir, angle: total, start: start, end: time, startAngle: startAngle))
        }
    }
}

/// Turns a stream of `MotionSample`s into discrete `Gesture`s.
public final class GestureDetector {
    public var config: GestureConfig {
        didSet { rebuildTrackers() }
    }

    private var yaw: StrokeTracker
    private var pitch: StrokeTracker
    private var roll: StrokeTracker

    private var yawCooldownUntil: TimeInterval = 0
    private var pitchCooldownUntil: TimeInterval = 0
    private var rollCooldownUntil: TimeInterval = 0

    // Stillness bookkeeping
    private var stillSince: TimeInterval?
    private var lastStillDuration: TimeInterval = 0
    private var movementBegan: TimeInterval = -.infinity

    // Whether the stroke currently forming on each click axis was preceded by stillness.
    private var pitchStrokeGated = false
    private var rollStrokeGated = false

    private struct Pending { let stroke: Stroke }

    /// When the movement behind the most recent gesture began (same clock as `MotionSample.time`).
    /// Lets head-pointer mode click where the cursor was *before* the nod moved it.
    public private(set) var lastGestureStart: TimeInterval = 0
    /// When true, nods and tilts count even if the head wasn't still first.
    /// Head-pointer mode sets this while the cursor is locked onto a spot (the lock already shows intent).
    public var bypassStillness = false

    /// How far the head turned (radians) for the most recent flick. Lets a big turn mean "skip ahead".
    public private(set) var lastFlickAngle: Double = 0
    private var pendingNod: Pending?
    private var pendingTilt: Pending?

    public init(config: GestureConfig = GestureConfig()) {
        self.config = config
        yaw = StrokeTracker(startRate: 0, minAngle: 0, maxDuration: 0)
        pitch = yaw
        roll = yaw
        rebuildTrackers()
    }

    public func reset() {
        rebuildTrackers()
        yawCooldownUntil = 0; pitchCooldownUntil = 0; rollCooldownUntil = 0
        stillSince = nil; lastStillDuration = 0; movementBegan = -.infinity
        pendingNod = nil; pendingTilt = nil
    }

    private func rebuildTrackers() {
        yaw = StrokeTracker(startRate: config.flickRate, minAngle: config.flickMinAngle, maxDuration: config.flickMaxDuration)
        pitch = StrokeTracker(startRate: config.nodRate, minAngle: config.nodMinAngle, maxDuration: config.nodMaxDuration)
        roll = StrokeTracker(startRate: config.tiltRate, minAngle: config.tiltMinAngle, maxDuration: config.tiltMaxDuration)
    }

    /// Whether the head had been still long enough right before movement started.
    private var wasStillBeforeMovement: Bool {
        !config.requireStillness || lastStillDuration >= config.stillDuration
    }

    public func feed(_ raw: MotionSample) -> Gesture? {
        var s = raw
        if config.invertYaw { s.yawRate = -s.yawRate; s.yaw = -s.yaw }
        if config.invertPitch { s.pitchRate = -s.pitchRate; s.pitch = -s.pitch }
        if config.invertRoll { s.rollRate = -s.rollRate; s.roll = -s.roll }
        let t = s.time

        updateStillness(s)

        let ay = abs(s.yawRate), ap = abs(s.pitchRate), ar = abs(s.rollRate)
        let d = config.dominance
        let yawDominant = ay >= d * max(ap, ar)
        let pitchDominant = ap >= d * max(ay, ar)
        let rollDominant = ar >= d * max(ay, ap)

        var result: Gesture?

        // --- Flick (yaw) ---
        let (_, yawStroke) = yaw.feed(rate: s.yawRate, angle: s.yaw, time: t,
                                      canStart: yawDominant && t >= yawCooldownUntil)
        if let st = yawStroke, st.start >= yawCooldownUntil {
            // Positive yaw rate = turning left (counter-clockwise seen from above).
            result = st.direction > 0 ? .flickLeft : .flickRight
            lastGestureStart = st.start
            lastFlickAngle = st.angle
            yawCooldownUntil = st.end + config.flickCooldown
            // A head turn shouldn't also leave a half-finished click behind.
            pendingNod = nil
            pendingTilt = nil
        }

        // --- Nod (pitch): fast stroke down or up, then head returns near where it started ---
        let (pitchStarted, pitchStroke) = pitch.feed(rate: s.pitchRate, angle: s.pitch, time: t,
                                                     canStart: pitchDominant && t >= pitchCooldownUntil)
        if pitchStarted { pitchStrokeGated = wasStillBeforeMovement || bypassStillness }
        // `st.start >= pitchCooldownUntil` skips the return half of a nod that already fired.
        if let st = pitchStroke, pitchStrokeGated, pendingNod == nil, st.start >= pitchCooldownUntil {
            pendingNod = Pending(stroke: st)
        }
        if let p = pendingNod {
            if t - p.stroke.end > config.nodReturnWindow {
                pendingNod = nil
            } else if pitchStroke == nil || pitchStroke!.end != p.stroke.end,
                      returned(current: s.pitch, from: p.stroke) {
                pendingNod = nil
                pitchCooldownUntil = t + 0.15
                if result == nil { result = .nod; lastGestureStart = p.stroke.start }
            }
        }

        // --- Tilt (roll): fast stroke to one side, then back ---
        let (rollStarted, rollStroke) = roll.feed(rate: s.rollRate, angle: s.roll, time: t,
                                                  canStart: rollDominant && t >= rollCooldownUntil)
        if rollStarted { rollStrokeGated = wasStillBeforeMovement || bypassStillness }
        if let st = rollStroke, rollStrokeGated, pendingTilt == nil, st.start >= rollCooldownUntil {
            pendingTilt = Pending(stroke: st)
        }
        if let p = pendingTilt {
            if t - p.stroke.end > config.tiltReturnWindow {
                pendingTilt = nil
            } else if rollStroke == nil || rollStroke!.end != p.stroke.end,
                      returned(current: s.roll, from: p.stroke) {
                pendingTilt = nil
                rollCooldownUntil = t + 0.4   // swallow the return stroke
                // Positive roll rate = right ear moving down toward the right shoulder.
                if result == nil {
                    result = p.stroke.direction > 0 ? .tiltRight : .tiltLeft
                    lastGestureStart = p.stroke.start
                }
            }
        }

        return result
    }

    private func returned(current: Double, from stroke: Stroke) -> Bool {
        abs(current - stroke.startAngle) <= stroke.angle * config.returnTolerance
    }

    private func updateStillness(_ s: MotionSample) {
        let r = config.stillRate
        let still = abs(s.yawRate) < r && abs(s.pitchRate) < r && abs(s.rollRate) < r
        if still {
            if stillSince == nil { stillSince = s.time }
        } else if let since = stillSince {
            lastStillDuration = s.time - since
            movementBegan = s.time
            stillSince = nil
        } else if s.time - movementBegan > 0.3 {
            // Moving continuously for a while: the earlier stillness no longer counts.
            lastStillDuration = 0
        }
    }
}
