import AppKit
import Foundation
import Combine
import HeadPilotCore

/// User preferences, persisted in UserDefaults.
final class Settings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var paused: Bool = false { didSet { save(paused, "paused") } }
    @Published var switchingEnabled: Bool = false { didSet { save(switchingEnabled, "switchingEnabled") } }
    @Published var clickingEnabled: Bool = false { didSet { save(clickingEnabled, "clickingEnabled") } }
    @Published var switchMode: SwitchMode = .auto { didSet { save(switchMode.rawValue, "switchMode") } }
    /// 0 (hardest to trigger) … 100 (easiest). Presets: Low 30, Medium 60, High 80.
    @Published var sensitivityLevel: Double = 0 { didSet { save(sensitivityLevel, "sensitivityLevel") } }
    @Published var pointerEnabled: Bool = false { didSet { save(pointerEnabled, "pointerEnabled") } }
    @Published var pointerSpeed: Double = 0 { didSet { save(pointerSpeed, "pointerSpeed") } }
    @Published var pointerDeadZone: Double = 0 { didSet { save(pointerDeadZone, "pointerDeadZone") } }
    @Published var pointerSmoothing: Double = 0 { didSet { save(pointerSmoothing, "pointerSmoothing") } }
    @Published var pointerStyle: PointerStyle = .lookToPoint { didSet { save(pointerStyle.rawValue, "pointerStyle") } }
    /// Look-to-point: degrees of head turn / tilt from the calibrated center to the screen edge.
    @Published var pointerRangeX: Double = 0 { didSet { save(pointerRangeX, "pointerRangeX") } }
    @Published var pointerRangeY: Double = 0 { didSet { save(pointerRangeY, "pointerRangeY") } }
    @Published var stopPointerOnMouse: Bool = false { didSet { save(stopPointerOnMouse, "stopPointerOnMouse") } }
    /// Head pointer: rest on a spot for `pointerDwell` seconds to lock onto it; nods click the locked spot.
    @Published var pointerDwellLock: Bool = false { didSet { save(pointerDwellLock, "pointerDwellLock") } }
    @Published var pointerDwell: Double = 0 { didSet { save(pointerDwell, "pointerDwell") } }
    @Published var pointerLockSlack: Double = 0 { didSet { save(pointerLockSlack, "pointerLockSlack") } }
    /// A flick that turns at least this far (degrees) skips the remaining windows on the display.
    @Published var bigTurnEnabled: Bool = false { didSet { save(bigTurnEnabled, "bigTurnEnabled") } }
    @Published var bigTurnAngle: Double = 0 { didSet { save(bigTurnAngle, "bigTurnAngle") } }
    @Published var moveCursor: Bool = false { didSet { save(moveCursor, "moveCursor") } }
    @Published var requireStillness: Bool = false { didSet { save(requireStillness, "requireStillness") } }
    @Published var invertYaw: Bool = false { didSet { save(invertYaw, "invertYaw") } }
    @Published var invertPitch: Bool = false { didSet { save(invertPitch, "invertPitch") } }
    @Published var invertRoll: Bool = false { didSet { save(invertRoll, "invertRoll") } }
    @Published var showFeedback: Bool = false { didSet { save(showFeedback, "showFeedback") } }
    /// Writes movements, gestures and switching decisions to ~/Library/Logs/HeadPilot.log.
    @Published var diagnosticsEnabled: Bool = false { didSet { save(diagnosticsEnabled, "diagnosticsEnabled") } }
    /// Eye click: rest the cursor, then close your eyes for `eyeBlinkTime` seconds (camera).
    @Published var eyeClickEnabled: Bool = false { didSet { save(eyeClickEnabled, "eyeClickEnabled") } }
    @Published var eyeWinks: Bool = false { didSet { save(eyeWinks, "eyeWinks") } }
    @Published var eyeBlinkTime: Double = 0 { didSet { save(eyeBlinkTime, "eyeBlinkTime") } }
    @Published var swapWinkSides: Bool = false { didSet { save(swapWinkSides, "swapWinkSides") } }
    /// System (follow macOS), Light or Dark, for HeadPilot's own windows.
    @Published var appearance: AppearanceMode = .system { didSet { save(appearance.rawValue, "appearance") } }
    @Published var playSounds: Bool = false { didSet { save(playSounds, "playSounds") } }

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
        "diagnosticsEnabled": false,
        "appearance": AppearanceMode.system.rawValue,
        "eyeClickEnabled": false,
        "eyeWinks": false,
        "eyeBlinkTime": 0.5,
        "swapWinkSides": false,
    ]

    /// True while values are being read from disk: don't write them straight back,
    /// so only what the person actually changed is stored and new defaults reach existing users.
    private var loading = false

    private func save(_ value: Any, _ key: String) {
        guard !loading else { return }
        d.set(value, forKey: key)
    }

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
        loading = true
        defer { loading = false }
        paused = d.bool(forKey: "paused")
        switchingEnabled = d.bool(forKey: "switchingEnabled")
        clickingEnabled = d.bool(forKey: "clickingEnabled")
        switchMode = SwitchMode(rawValue: d.string(forKey: "switchMode") ?? "") ?? .auto
        // object(forKey:) also returns registered defaults, so check what's actually stored.
        let stored = d.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        if stored["sensitivityLevel"] == nil,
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
        diagnosticsEnabled = d.bool(forKey: "diagnosticsEnabled")
        eyeClickEnabled = d.bool(forKey: "eyeClickEnabled")
        eyeWinks = d.bool(forKey: "eyeWinks")
        eyeBlinkTime = d.double(forKey: "eyeBlinkTime")
        swapWinkSides = d.bool(forKey: "swapWinkSides")
        appearance = AppearanceMode(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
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

enum AppearanceMode: String, CaseIterable {
    case system, light, dark

    /// nil = follow macOS.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}
