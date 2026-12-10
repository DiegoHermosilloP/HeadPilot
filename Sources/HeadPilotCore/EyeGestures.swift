import Foundation

/// One camera frame's reading of how open each eye is.
/// `left`/`right` are raw eye aspect ratios (eye height ÷ width); nil when no face was found.
public struct EyeSample: Equatable {
    public var time: TimeInterval
    public var left: Double?
    public var right: Double?
    public init(time: TimeInterval, left: Double?, right: Double?) {
        self.time = time; self.left = left; self.right = right
    }
}

public enum EyeGesture: Equatable {
    case longBlink(start: TimeInterval)              // both eyes closed on purpose for a moment
    case wink(leftEye: Bool, start: TimeInterval)    // one eye closed, the other open
}

public struct EyeGestureConfig: Equatable {
    /// How long both eyes must stay closed. Natural blinks last about 0.1–0.4 s.
    public var longBlinkMin: TimeInterval = 0.5
    /// Longer than this is resting your eyes, not a click.
    public var longBlinkMax: TimeInterval = 2.5
    /// How long one eye must stay closed (with the other open) to count as a wink.
    public var winkMin: TimeInterval = 0.3
    public var winkMax: TimeInterval = 2.0
    public var winksEnabled = false

    /// Openness (relative to your own open-eye level) below which an eye counts as closed,
    /// and above which it counts as open again. The gap avoids flicker.
    public var closedBelow = 0.45
    public var openAbove = 0.70

    public init() {}
}

/// Turns eye-openness readings into deliberate eye gestures, ignoring natural blinks.
///
/// Works relative to each eye's own open level, learned as you go (no calibration needed):
/// eye shape, glasses and camera distance all change the raw numbers, but not the ratio.
public final class EyeGestureDetector {
    public var config: EyeGestureConfig

    /// Learned open-eye aspect ratio for each eye.
    public private(set) var openLevel: (left: Double, right: Double)?

    /// Openness of each eye (1 ≈ normally open, 0 = shut), for display.
    public private(set) var openness: (left: Double, right: Double) = (1, 1)

    /// 0…1 while a gesture is under way (for the filling ring), else 0.
    public private(set) var progress: Double = 0

    private var leftClosed = false, rightClosed = false
    private var bothClosedSince: TimeInterval?
    private var winkSince: (left: Bool, time: TimeInterval)?
    private var winkSpoiled = false   // the other eye closed during the wink: it's a blink
    private var warmup: [(Double, Double)] = []

    public init(config: EyeGestureConfig = EyeGestureConfig()) { self.config = config }

    public func reset() {
        leftClosed = false; rightClosed = false
        bothClosedSince = nil; winkSince = nil; winkSpoiled = false
        progress = 0
    }

    public func feed(_ s: EyeSample) -> EyeGesture? {
        guard let l = s.left, let r = s.right, l > 0, r > 0 else {
            reset()           // face lost: forget any half-done gesture
            return nil
        }
        // Learn the open level: start from the first second of readings, then follow slowly,
        // only from frames where the eye looks open (so blinks don't drag it down).
        guard var open = openLevel else {
            warmup.append((l, r))
            if warmup.count >= 15 {
                let ls = warmup.map(\.0).sorted(), rs = warmup.map(\.1).sorted()
                openLevel = (ls[ls.count * 3 / 4], rs[rs.count * 3 / 4])
            }
            return nil
        }
        if l > open.left * config.openAbove { open.left += 0.01 * (l - open.left) }
        if r > open.right * config.openAbove { open.right += 0.01 * (r - open.right) }
        openLevel = open

        let ol = l / open.left, or = r / open.right
        openness = (ol, or)

        // Per-eye closed/open with hysteresis.
        if leftClosed { if ol > config.openAbove { leftClosed = false } } else if ol < config.closedBelow { leftClosed = true }
        if rightClosed { if or > config.openAbove { rightClosed = false } } else if or < config.closedBelow { rightClosed = true }

        let t = s.time
        var result: EyeGesture?

        // Both closed: a (possibly long) blink.
        if leftClosed && rightClosed {
            if bothClosedSince == nil { bothClosedSince = winkSince?.time ?? t }
            if winkSince != nil { winkSpoiled = true }
        } else if let start = bothClosedSince, !leftClosed && !rightClosed {
            let d = t - start
            if d >= config.longBlinkMin && d <= config.longBlinkMax { result = .longBlink(start: start) }
            bothClosedSince = nil
            winkSince = nil; winkSpoiled = false
        }

        // Exactly one eye closed: a wink in progress.
        if config.winksEnabled, bothClosedSince == nil {
            if leftClosed != rightClosed {
                let isLeft = leftClosed
                // The other eye must stay clearly open.
                let otherOpen = isLeft ? or > config.openAbove : ol > config.openAbove
                if winkSince == nil { winkSince = (isLeft, t) }
                if !otherOpen || winkSince!.left != isLeft { winkSpoiled = true }
            } else if !leftClosed && !rightClosed, let w = winkSince {
                let d = t - w.time
                if !winkSpoiled && d >= config.winkMin && d <= config.winkMax {
                    result = .wink(leftEye: w.left, start: w.time)
                }
                winkSince = nil; winkSpoiled = false
            }
        } else if !config.winksEnabled {
            winkSince = nil
        }

        // Progress for the ring.
        if let start = bothClosedSince {
            let d = t - start
            progress = d > config.longBlinkMax ? 0 : min(1, d / config.longBlinkMin)
        } else if config.winksEnabled, let w = winkSince, !winkSpoiled {
            progress = min(1, (t - w.time) / config.winkMin)
        } else {
            progress = 0
        }
        return result
    }
}
