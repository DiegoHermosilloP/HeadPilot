import Foundation
import Combine
import HeadPilotCore

/// User preferences, persisted in UserDefaults.
final class Settings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var paused: Bool { didSet { d.set(paused, forKey: "paused") } }
    @Published var switchingEnabled: Bool { didSet { d.set(switchingEnabled, forKey: "switchingEnabled") } }
    @Published var clickingEnabled: Bool { didSet { d.set(clickingEnabled, forKey: "clickingEnabled") } }
    @Published var switchMode: SwitchMode { didSet { d.set(switchMode.rawValue, forKey: "switchMode") } }
    @Published var sensitivity: Sensitivity { didSet { d.set(sensitivity.rawValue, forKey: "sensitivity") } }
    @Published var moveCursor: Bool { didSet { d.set(moveCursor, forKey: "moveCursor") } }
    @Published var requireStillness: Bool { didSet { d.set(requireStillness, forKey: "requireStillness") } }
    @Published var invertYaw: Bool { didSet { d.set(invertYaw, forKey: "invertYaw") } }
    @Published var invertPitch: Bool { didSet { d.set(invertPitch, forKey: "invertPitch") } }
    @Published var invertRoll: Bool { didSet { d.set(invertRoll, forKey: "invertRoll") } }
    @Published var showFeedback: Bool { didSet { d.set(showFeedback, forKey: "showFeedback") } }
    @Published var playSounds: Bool { didSet { d.set(playSounds, forKey: "playSounds") } }

    init() {
        d.register(defaults: [
            "paused": false,
            "switchingEnabled": true,
            "clickingEnabled": false,        // off by default: opt in to avoid surprise clicks
            "switchMode": SwitchMode.auto.rawValue,
            "sensitivity": Sensitivity.medium.rawValue,
            "moveCursor": true,
            "requireStillness": true,
            "invertYaw": false,
            "invertPitch": false,
            "invertRoll": false,
            "showFeedback": true,
            "playSounds": false,
        ])
        paused = d.bool(forKey: "paused")
        switchingEnabled = d.bool(forKey: "switchingEnabled")
        clickingEnabled = d.bool(forKey: "clickingEnabled")
        switchMode = SwitchMode(rawValue: d.string(forKey: "switchMode") ?? "") ?? .auto
        sensitivity = Sensitivity(rawValue: d.string(forKey: "sensitivity") ?? "") ?? .medium
        moveCursor = d.bool(forKey: "moveCursor")
        requireStillness = d.bool(forKey: "requireStillness")
        invertYaw = d.bool(forKey: "invertYaw")
        invertPitch = d.bool(forKey: "invertPitch")
        invertRoll = d.bool(forKey: "invertRoll")
        showFeedback = d.bool(forKey: "showFeedback")
        playSounds = d.bool(forKey: "playSounds")
    }

    var gestureConfig: GestureConfig {
        var c = GestureConfig.preset(sensitivity)
        c.requireStillness = requireStillness
        c.invertYaw = invertYaw
        c.invertPitch = invertPitch
        c.invertRoll = invertRoll
        return c
    }
}
