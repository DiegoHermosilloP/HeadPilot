import AppKit
import SwiftUI
import Combine
import Carbon
import HeadPilotCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings()
    private let live = LiveState()
    private let motion = MotionService()
    private let detector = GestureDetector()
    private let switcher = WindowSwitcher()
    private let clicker = Clicker()
    private let hud = FeedbackHUD()

    private var statusItem: NSStatusItem!
    private var monitorWindow: NSWindow?
    private var hotKey: HotKey?
    private var cancellables = Set<AnyCancellable>()
    private var lastUIUpdate: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()

        // Keep the detector and switcher in sync with settings.
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.applySettings() }
            .store(in: &cancellables)
        applySettings()

        motion.onStatus = { [weak self] status in
            self?.live.status = status.rawValue
            self?.updateIcon()
        }
        motion.onSample = { [weak self] s in self?.handle(s) }
        motion.start()

        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_P), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.togglePause()
        }

        checkAccessibility(prompt: true)
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.checkAccessibility(prompt: false)
        }

        // First launch: show the monitor so people can see it working.
        if !UserDefaults.standard.bool(forKey: "launchedBefore") {
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            openMonitor()
        }
    }

    private func applySettings() {
        // objectWillChange fires before the value is stored; read on the next runloop turn.
        DispatchQueue.main.async { [self] in
            detector.config = settings.gestureConfig
            switcher.moveCursor = settings.moveCursor
            updateIcon()
        }
    }

    // MARK: - Gestures

    private func handle(_ s: MotionSample) {
        // Throttle UI updates to ~15 fps.
        if s.time - lastUIUpdate > 1.0 / 15 || monitorWindow?.isVisible == true && s.time - lastUIUpdate > 1.0 / 30 {
            if monitorWindow?.isVisible == true { live.sample = s }
            lastUIUpdate = s.time
        }

        guard let g = detector.feed(s) else { return }
        guard !settings.paused else { return }

        var text: String?
        switch g {
        case .flickLeft, .flickRight:
            guard settings.switchingEnabled else { return }
            let dir = g == .flickLeft ? -1 : 1
            let arrow = dir < 0 ? "◀︎" : "▶︎"
            if let what = switcher.switchFocus(direction: dir, mode: settings.switchMode) {
                text = "\(arrow) \(what)"
            } else {
                text = "\(arrow) nothing there"
            }
        case .nod:
            guard settings.clickingEnabled else { return }
            text = clicker.leftClick()
        case .tiltLeft, .tiltRight:
            guard settings.clickingEnabled else { return }
            text = clicker.rightClick()
        }

        if let text {
            live.record(text)
            if settings.showFeedback { hud.show(text) }
            if settings.playSounds { NSSound(named: g == .nod ? "Tink" : "Pop")?.play() }
        }
    }

    private func togglePause() {
        settings.paused.toggle()
        detector.reset()
        hud.show(settings.paused ? "HeadPilot paused" : "HeadPilot on")
    }

    // MARK: - Permissions

    private func checkAccessibility(prompt: Bool) {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(opts)
        if live.accessibilityTrusted != trusted {
            live.accessibilityTrusted = trusted
            updateIcon()
        }
    }

    @objc private func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func openMotionSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Motion")!)
    }

    // MARK: - Menu bar

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let name = settings.paused ? "pause.circle" : "airpodspro"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "HeadPilot")
            ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: "HeadPilot")
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = settings.paused || motion.status != .connected || !live.accessibilityTrusted
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: live.status, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if motion.status == .notAuthorized {
            menu.addItem(item("Allow Motion Access…", #selector(openMotionSettings)))
        }
        if !live.accessibilityTrusted {
            menu.addItem(item("Grant Accessibility Access…", #selector(openAccessibilitySettings)))
        }
        menu.addItem(.separator())

        menu.addItem(toggle(settings.paused ? "Resume" : "Pause", false, #selector(togglePauseAction), key: "p",
                            modifiers: [.control, .option]))
        menu.addItem(toggle("Flick to Switch", settings.switchingEnabled, #selector(toggleSwitching)))
        menu.addItem(toggle("Nod to Click, Tilt to Right Click", settings.clickingEnabled, #selector(toggleClicking)))
        menu.addItem(.separator())

        let modeMenu = NSMenu()
        for m in SwitchMode.allCases {
            let i = toggle(m.title, settings.switchMode == m, #selector(setMode(_:)))
            i.representedObject = m.rawValue
            modeMenu.addItem(i)
        }
        let modeItem = NSMenuItem(title: "Switch Between", action: nil, keyEquivalent: "")
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)

        let sensMenu = NSMenu()
        for s in Sensitivity.allCases {
            let i = toggle(s.rawValue.capitalized, settings.sensitivity == s, #selector(setSensitivity(_:)))
            i.representedObject = s.rawValue
            sensMenu.addItem(i)
        }
        let sensItem = NSMenuItem(title: "Sensitivity", action: nil, keyEquivalent: "")
        sensItem.submenu = sensMenu
        menu.addItem(sensItem)

        menu.addItem(.separator())
        menu.addItem(item("Live Monitor & Settings…", #selector(openMonitor)))
        menu.addItem(.separator())
        menu.addItem(item("Quit HeadPilot", #selector(NSApplication.terminate(_:)), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = action == #selector(NSApplication.terminate(_:)) ? NSApp : self
        return i
    }

    private func toggle(_ title: String, _ on: Bool, _ action: Selector, key: String = "",
                        modifiers: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = modifiers
        i.target = self
        i.state = on ? .on : .off
        return i
    }

    @objc private func togglePauseAction() { togglePause() }
    @objc private func toggleSwitching() { settings.switchingEnabled.toggle() }
    @objc private func toggleClicking() { settings.clickingEnabled.toggle() }

    @objc private func setMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let m = SwitchMode(rawValue: raw) { settings.switchMode = m }
    }

    @objc private func setSensitivity(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let s = Sensitivity(rawValue: raw) { settings.sensitivity = s }
    }

    @objc private func openMonitor() {
        if monitorWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: LiveMonitorView(live: live, settings: settings)))
            w.title = "HeadPilot"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            monitorWindow = w
        }
        monitorWindow?.center()
        NSApp.activate()
        monitorWindow?.makeKeyAndOrderFront(nil)
    }
}
