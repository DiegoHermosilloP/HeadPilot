import Foundation
import Combine
import HeadPilotCore

/// User preferences, persisted in UserDefaults.
final class Settings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var paused: Bool = false { didSet { d.set(paused, forKey: "paused") } }
    @Published var switchingEnabled: Bool = false { didSet { d.set(switchingEnabled, forKey: "switchingEnabled") } }
    @Published var clickingEnabled: Bool = false { didSet { d.set(clickingEnabled, forKey: "clickingEnabled") } }
    @Published var switchMode: SwitchMode = .auto { didSet { d.set(switchMode.rawValue, forKey: "switchMode") } }
    /// 0 (hardest to trigger) … 100 (easiest). Presets: Low 30, Medium 60, High 80.
    @Published var sensitivityLevel: Double = 0 { didSet { d.set(sensitivityLevel, forKey: "sensitivityLevel") } }
    @Published var pointerEnabled: Bool = false { didSet { d.set(pointerEnabled, forKey: "pointerEnabled") } }
    @Published var pointerSpeed: Double = 0 { didSet { d.set(pointerSpeed, forKey: "pointerSpeed") } }
    @Published var pointerDeadZone: Double = 0 { didSet { d.set(pointerDeadZone, forKey: "pointerDeadZone") } }
    @Published var pointerSmoothing: Double = 0 { didSet { d.set(pointerSmoothing, forKey: "pointerSmoothing") } }
    @Published var pointerStyle: PointerStyle = .lookToPoint { didSet { d.set(pointerStyle.rawValue, forKey: "pointerStyle") } }
    /// Look-to-point: degrees of head turn / tilt from the calibrated center to the screen edge.
    @Published var pointerRangeX: Double = 0 { didSet { d.set(pointerRangeX, forKey: "pointerRangeX") } }
    @Published var pointerRangeY: Double = 0 { didSet { d.set(pointerRangeY, forKey: "pointerRangeY") } }
    @Published var stopPointerOnMouse: Bool = false { didSet { d.set(stopPointerOnMouse, forKey: "stopPointerOnMouse") } }
    /// Head pointer: rest on a spot for `pointerDwell` seconds to lock onto it; nods click the locked spot.
    @Published var pointerDwellLock: Bool = false { didSet { d.set(pointerDwellLock, forKey: "pointerDwellLock") } }
    @Published var pointerDwell: Double = 0 { didSet { d.set(pointerDwell, forKey: "pointerDwell") } }
    @Published var pointerLockSlack: Double = 0 { didSet { d.set(pointerLockSlack, forKey: "pointerLockSlack") } }
    /// A flick that turns at least this far (degrees) skips the remaining windows on the display.
    @Published var bigTurnEnabled: Bool = false { didSet { d.set(bigTurnEnabled, forKey: "bigTurnEnabled") } }
    @Published var bigTurnAngle: Double = 0 { didSet { d.set(bigTurnAngle, forKey: "bigTurnAngle") } }
    @Published var moveCursor: Bool = false { didSet { d.set(moveCursor, forKey: "moveCursor") } }
    @Published var requireStillness: Bool = false { didSet { d.set(requireStillness, forKey: "requireStillness") } }
    @Published var invertYaw: Bool = false { didSet { d.set(invertYaw, forKey: "invertYaw") } }
    @Published var invertPitch: Bool = false { didSet { d.set(invertPitch, forKey: "invertPitch") } }
    @Published var invertRoll: Bool = false { didSet { d.set(invertRoll, forKey: "invertRoll") } }
    @Published var showFeedback: Bool = false { didSet { d.set(showFeedback, forKey: "showFeedback") } }
    @Published var playSounds: Bool = false { didSet { d.set(playSounds, forKey: "playSounds") } }

    private static let defaults: [String: Any] = [
        "paused": false,
        "switchingEnabled": true,
        "clickingEnabled": false,        // off by default: opt in to avoid surprise clicks
        "switchMode": SwitchMode.auto.rawValue,
        "sensitivityLevel": Sensitivity.medium.level,
        "pointerEnabled": false,
        "pointerSpeed": PointerConfig().speed,
        "pointerDeadZone": PointerConfig().deadZone,
        "pointerSmoothing": PointerConfig().smoothing,
        "pointerStyle": PointerStyle.lookToPoint.rawValue,
        "pointerRangeX": 20.0,
        "pointerRangeY": 12.0,
        "stopPointerOnMouse": true,
        "bigTurnEnabled": true,
        "pointerDwellLock": true,
        "pointerDwell": 0.8,
        "pointerLockSlack": 60.0,
        "bigTurnAngle": 30.0,
        "moveCursor": true,
        "requireStillness": true,
        "invertYaw": false,
        "invertPitch": false,
        "invertRoll": false,
        "showFeedback": true,
        "playSounds": false,
    ]

    init() {
        d.register(defaults: Self.defaults)
        reload()
    }

    /// Puts every setting back to its default (doesn't touch first-run / onboarding state).
    func resetToDefaults() {
        for key in Self.defaults.keys { d.removeObject(forKey: key) }
        d.removeObject(forKey: "sensitivity")
        reload()
    }

    private func reload() {
        paused = d.bool(forKey: "paused")
        switchingEnabled = d.bool(forKey: "switchingEnabled")
        clickingEnabled = d.bool(forKey: "clickingEnabled")
        switchMode = SwitchMode(rawValue: d.string(forKey: "switchMode") ?? "") ?? .auto
        if d.object(forKey: "sensitivityLevel") == nil,
           let old = Sensitivity(rawValue: d.string(forKey: "sensitivity") ?? "") {
            sensitivityLevel = old.level   // carry over the preset chosen in an earlier version
        } else {
            sensitivityLevel = d.double(forKey: "sensitivityLevel")
        }
        pointerEnabled = d.bool(forKey: "pointerEnabled")
        pointerSpeed = d.double(forKey: "pointerSpeed")
        pointerDeadZone = d.double(forKey: "pointerDeadZone")
        pointerSmoothing = d.double(forKey: "pointerSmoothing")
        pointerStyle = PointerStyle(rawValue: d.string(forKey: "pointerStyle") ?? "") ?? .lookToPoint
        pointerRangeX = d.double(forKey: "pointerRangeX")
        pointerRangeY = d.double(forKey: "pointerRangeY")
        stopPointerOnMouse = d.bool(forKey: "stopPointerOnMouse")
        bigTurnEnabled = d.bool(forKey: "bigTurnEnabled")
        pointerDwellLock = d.bool(forKey: "pointerDwellLock")
        pointerDwell = d.double(forKey: "pointerDwell")
        pointerLockSlack = d.double(forKey: "pointerLockSlack")
        bigTurnAngle = d.double(forKey: "bigTurnAngle")
        moveCursor = d.bool(forKey: "moveCursor")
        requireStillness = d.bool(forKey: "requireStillness")
        invertYaw = d.bool(forKey: "invertYaw")
        invertPitch = d.bool(forKey: "invertPitch")
        invertRoll = d.bool(forKey: "invertRoll")
        showFeedback = d.bool(forKey: "showFeedback")
        playSounds = d.bool(forKey: "playSounds")
    }

    var gestureConfig: GestureConfig {
        var c = GestureConfig.forLevel(sensitivityLevel)
        c.requireStillness = requireStillness
        c.invertYaw = invertYaw
        c.invertPitch = invertPitch
        c.invertRoll = invertRoll
        return c
    }

    var pointerConfig: PointerConfig {
        var c = PointerConfig()
        c.speed = pointerSpeed
        c.deadZone = pointerDeadZone
        c.smoothing = pointerSmoothing
        c.invertX = invertYaw
        c.invertY = invertPitch
        return c
    }

    var absolutePointerConfig: AbsolutePointerConfig {
        var c = AbsolutePointerConfig()
        c.rangeX = pointerRangeX * .pi / 180
        c.rangeY = pointerRangeY * .pi / 180
        c.smoothing = pointerSmoothing
        c.invertX = invertYaw
        c.invertY = invertPitch
        return c
    }

    /// "Low", "Medium", "High", or "Custom (72)".
    var sensitivityName: String {
        Sensitivity.matching(level: sensitivityLevel)?.rawValue.capitalized ?? "Custom (\(Int(sensitivityLevel.rounded())))"
    }
}
