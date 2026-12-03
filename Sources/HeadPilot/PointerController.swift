import AppKit
import HeadPilotCore

enum PointerStyle: String, CaseIterable {
    case lookToPoint, relative

    var title: String {
        switch self {
        case .lookToPoint: return "Look to point (calibrated)"
        case .relative: return "Move like a mouse"
        }
    }
}

/// Every mouse event HeadPilot posts carries this tag, so we can tell our own events from the real mouse.
let syntheticEventTag: Int64 = 0x4850_4C54   // 'HPLT'

/// Moves the real cursor from head motion.
final class PointerController {
    var style: PointerStyle = .lookToPoint
    var relative = PointerMapper()
    var absolute = AbsolutePointerMapper()
    /// Screen the look-to-point calibration was done on (CG coordinates).
    var calibratedScreen: CGRect = .zero

    /// Rest on something to lock onto it; nods then click the locked spot.
    var lock = DwellLock()
    /// Called with the locked spot when a lock is taken, or nil when it's released.
    var onLockChange: ((CGPoint?) -> Void)?
    private var lockShown = false

    private var remainder = CGPoint.zero   // sub-pixel movement carried to the next step
    private var history: [(time: TimeInterval, point: CGPoint)] = []
    private var recent: [MotionSample] = []

    var isReady: Bool { style == .relative || absolute.isCalibrated }

    func reset() {
        lock.reset()
        updateLockIndicator()
        relative.reset()
        absolute.resetSmoothing()
        remainder = .zero
        history.removeAll()
    }

    /// The locked spot to click for a gesture that started at `time`, if the lock was held then.
    func lockedTarget(forGestureAt time: TimeInterval) -> CGPoint? {
        lock.target(forGestureStartingAt: time).map { CGPoint(x: $0.x, y: $0.y) }
    }

    private func updateLockIndicator() {
        guard lock.isHeld != lockShown else { return }
        lockShown = lock.isHeld
        onLockChange?(lockShown ? lock.locked.map { CGPoint(x: $0.x, y: $0.y) } : nil)
    }

    /// Where the cursor was at `time` (motion clock), if we have it.
    func position(at time: TimeInterval) -> CGPoint? {
        history.last(where: { $0.time <= time })?.point
    }

    /// Keeps the last second of samples so calibration can average over them.
    func remember(_ s: MotionSample) {
        recent.append(s)
        if let first = recent.first, s.time - first.time > 1 { recent.removeFirst() }
    }

    /// Sets the neutral head position from the samples between `from` and `to` (motion clock).
    func calibrate(screen: CGRect, from: TimeInterval, to: TimeInterval) {
        var window = recent.filter { $0.time >= from && $0.time <= to }
        if window.isEmpty, let last = recent.last { window = [last] }
        absolute.calibrate(from: window)
        calibratedScreen = screen
        let center = CGPoint(x: screen.midX, y: screen.midY)
        move(to: center, from: CGEvent(source: nil)?.location ?? center)
    }

    var lastSampleTime: TimeInterval { recent.last?.time ?? 0 }

    func feed(_ s: MotionSample) {
        let here = CGEvent(source: nil)?.location ?? .zero
        history.append((s.time, here))
        lock.feed(.init(x: here.x, y: here.y), time: s.time)
        updateLockIndicator()
        if let first = history.first, s.time - first.time > 2 { history.removeFirst() }

        switch style {
        case .relative:
            let d = relative.delta(for: s)
            let fx = d.dx + remainder.x, fy = d.dy + remainder.y
            let ix = fx.rounded(.towardZero), iy = fy.rounded(.towardZero)
            remainder = CGPoint(x: fx - ix, y: fy - iy)
            guard ix != 0 || iy != 0 else { return }
            move(to: CGPoint(x: here.x + ix, y: here.y + iy), from: here)

        case .lookToPoint:
            let r = calibratedScreen
            guard let p = absolute.position(for: s, in: (r.minX, r.minY, r.width, r.height)) else { return }
            let target = CGPoint(x: p.x.rounded(), y: p.y.rounded())
            // Ignore sub-2px changes so the cursor sits still when you do.
            guard abs(target.x - here.x) >= 2 || abs(target.y - here.y) >= 2 else { return }
            move(to: target, from: here)
        }
    }

    private func move(to raw: CGPoint, from here: CGPoint) {
        let target = clampToDisplays(raw)
        // Post real mouse events (not a warp) so hover effects work and drags continue.
        let leftDown = NSEvent.pressedMouseButtons & 1 != 0
        let type: CGEventType = leftDown ? .leftMouseDragged : .mouseMoved
        guard let e = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState),
                              mouseType: type, mouseCursorPosition: target, mouseButton: .left) else { return }
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64(target.x - here.x))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64(target.y - here.y))
        e.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
        e.post(tap: .cghidEventTap)
    }

    /// Keeps the cursor on a screen, letting it cross between displays where they touch.
    private func clampToDisplays(_ p: CGPoint) -> CGPoint {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        let screens = ids.map { CGDisplayBounds($0) }
        if screens.contains(where: { $0.contains(p) }) { return p }
        var best = p, bestDist = CGFloat.infinity
        for r in screens {
            let c = CGPoint(x: min(max(p.x, r.minX), r.maxX - 1), y: min(max(p.y, r.minY), r.maxY - 1))
            let dist = hypot(c.x - p.x, c.y - p.y)
            if dist < bestDist { best = c; bestDist = dist }
        }
        return best
    }
}

/// Notices when the person uses a real mouse or trackpad (ignoring HeadPilot's own events).
final class MouseActivityWatcher {
    var onRealMouseUse: (() -> Void)?
    private var monitor: Any?
    private var travel: CGFloat = 0
    private var windowStart: TimeInterval = 0

    /// Movement (points) within half a second that counts as "using the mouse". Small bumps are ignored.
    var moveThreshold: CGFloat = 40

    func start() {
        guard monitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged,
                                           .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        monitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] e in self?.handle(e) }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        travel = 0
    }

    private func handle(_ e: NSEvent) {
        if e.cgEvent?.getIntegerValueField(.eventSourceUserData) == syntheticEventTag { return }
        switch e.type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged:
            let now = ProcessInfo.processInfo.systemUptime
            if now - windowStart > 0.5 { windowStart = now; travel = 0 }
            travel += abs(e.deltaX) + abs(e.deltaY)
            if travel >= moveThreshold { travel = 0; onRealMouseUse?() }
        default:
            onRealMouseUse?()   // a real click or scroll
        }
    }
}
