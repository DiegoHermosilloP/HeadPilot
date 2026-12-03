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
    private let pointer = PointerController()
    private let calibration = CalibrationOverlay()
    private let mouseWatcher = MouseActivityWatcher()
    private let recorder = MotionRecorder()
    private var pointerWasEnabled = false
    private var pointerEnabledAt: TimeInterval = 0

    private var statusItem: NSStatusItem!
    private var monitorWindow: NSWindow?
    private let hotKeys = HotKeys()
    private var cancellables = Set<AnyCancellable>()
    private var lastUIUpdate: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        DebugLog.reset()
        DebugLog.log("launch  sensitivity=\(settings.sensitivityName) invertYaw=\(settings.invertYaw) ax=\(AXIsProcessTrusted())")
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

        hotKeys.register(keyCode: kVK_ANSI_P, modifiers: controlKey | optionKey) { [weak self] in
            self?.togglePause()
        }
        hotKeys.register(keyCode: kVK_ANSI_M, modifiers: controlKey | optionKey) { [weak self] in
            self?.togglePointer()
        }
        hotKeys.register(keyCode: kVK_ANSI_C, modifiers: controlKey | optionKey) { [weak self] in
            self?.recalibrate()
        }
        hotKeys.register(keyCode: kVK_ANSI_R, modifiers: controlKey | optionKey) { [weak self] in
            self?.toggleRecording()
        }
        live.recalibrate = { [weak self] in self?.recalibrate() }
        live.toggleRecording = { [weak self] in self?.toggleRecording() }
        DebugLog.log("windows at launch: " + switcher.visibleWindows().map {
            "\(NSRunningApplication(processIdentifier: $0.pid)?.localizedName ?? "?") \(Int($0.bounds.width))x\(Int($0.bounds.height))"
        }.joined(separator: ", "))

        mouseWatcher.onRealMouseUse = { [weak self] in self?.realMouseUsed() }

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
            pointer.relative.config = settings.pointerConfig
            pointer.absolute.config = settings.absolutePointerConfig
            pointer.style = settings.pointerStyle
            pointerEnabledChanged()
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

        if max(abs(s.yawRate), abs(s.pitchRate), abs(s.rollRate)) > 1.0 {
            DebugLog.log(String(format: "motion  yawRate %+5.2f  pitchRate %+5.2f  rollRate %+5.2f   yaw %+6.1f°",
                                s.yawRate, s.pitchRate, s.rollRate, s.yaw * 180 / .pi))
        }

        pointer.remember(s)
        let pointing = settings.pointerEnabled && !settings.paused && !calibration.isShowing && pointer.isReady
        if pointing { pointer.feed(s) }

        let detected = detector.feed(s)
        if recorder.isRecording {
            // Recording for tuning: save everything, show what was detected, but don't act on it.
            recorder.write(s, gesture: detected)
            if let g = detected { live.record("(recording) \(g.rawValue)") }
            return
        }
        guard let g = detected else { return }

        // While the calibration target is up, a nod confirms it (using where the head was just before the nod).
        if calibration.isShowing {
            if g == .nod {
                let t = detector.lastGestureStart
                finishCalibration(from: t - 0.5, to: t - 0.05)
            }
            return
        }
        DebugLog.log("GESTURE \(g.rawValue) \(String(format: "%.0f°", detector.lastFlickAngle * 180 / .pi))  paused=\(settings.paused) switching=\(settings.switchingEnabled) clicking=\(settings.clickingEnabled) mode=\(settings.switchMode.rawValue) ax=\(live.accessibilityTrusted)")
        guard !settings.paused else { return }

        var text: String?
        switch g {
        case .flickLeft, .flickRight:
            // In pointer mode a fast turn just moves the cursor far; don't also switch windows.
            guard settings.switchingEnabled, !pointing else { return }
            let dir = g == .flickLeft ? -1 : 1
            let degrees = detector.lastFlickAngle * 180 / .pi
            let big = settings.bigTurnEnabled && degrees >= settings.bigTurnAngle
            let arrow = big ? (dir < 0 ? "⏪" : "⏩") : (dir < 0 ? "◀︎" : "▶︎")
            let what = switcher.switchFocus(direction: dir, mode: settings.switchMode, skipWindows: big)
            text = "\(arrow) \(what ?? "nothing there")"
            live.record(String(format: "%@  (%.0f°%@)", text!, degrees, big ? ", big turn" : ""))
            if settings.showFeedback { hud.show(text!) }
            if settings.playSounds { NSSound(named: "Pop")?.play() }
            return
        case .nod:
            guard settings.clickingEnabled else { return }
            // A nod drags the pointer down and back; click where it was when the nod began.
            text = clicker.leftClick(at: pointing ? pointer.position(at: detector.lastGestureStart) : nil)
        case .tiltLeft, .tiltRight:
            guard settings.clickingEnabled else { return }
            text = clicker.rightClick(at: pointing ? pointer.position(at: detector.lastGestureStart) : nil)
        }

        if let text {
            live.record(text)
            if settings.showFeedback { hud.show(text) }
            if settings.playSounds { NSSound(named: g == .nod ? "Tink" : "Pop")?.play() }
        }
    }

    @objc private func toggleRecording() {
        if recorder.isRecording {
            recorder.end()
            live.recording = false
            hud.show("Recording saved (\(recorder.sampleCount) samples)")
            DebugLog.log("recording saved  samples=\(recorder.sampleCount)")
        } else {
            recorder.begin()
            live.recording = true
            hud.show("● Recording motion")
            DebugLog.log("recording started")
        }
    }

    private func togglePointer() {
        settings.pointerEnabled.toggle()
    }

    /// Runs whenever settings change: reacts to the pointer being switched on or off from
    /// anywhere (menu, hotkey, Live Monitor toggle).
    private func pointerEnabledChanged() {
        let enabled = settings.pointerEnabled
        guard enabled != pointerWasEnabled else { return }
        pointerWasEnabled = enabled
        pointer.reset()
        if enabled {
            pointerEnabledAt = ProcessInfo.processInfo.systemUptime
            mouseWatcher.start()   // realMouseUsed() checks the setting
            if settings.pointerStyle == .lookToPoint {
                startCalibration()
            } else {
                hud.show("Head pointer on")
            }
        } else {
            mouseWatcher.stop()
            if calibration.isShowing { calibration.cancel() }
            hud.show("Head pointer off")
        }
    }

    // MARK: - Calibration

    @objc private func recalibrate() {
        if settings.pointerStyle != .lookToPoint { settings.pointerStyle = .lookToPoint }
        if !settings.pointerEnabled {
            settings.pointerEnabled = true     // turning it on starts calibration
        } else {
            startCalibration()
        }
    }

    private func startCalibration() {
        calibration.show(
            onConfirm: { [weak self] in
                guard let self else { return }
                let t = self.pointer.lastSampleTime
                self.finishCalibration(from: t - 0.4, to: t)
            },
            onCancel: { [weak self] in
                guard let self else { return }
                if !self.pointer.absolute.isCalibrated { self.settings.pointerEnabled = false }
            })
    }

    private func finishCalibration(from: TimeInterval, to: TimeInterval) {
        let screen = calibration.screenCGFrame
        calibration.close()
        pointer.calibrate(screen: screen, from: from, to: to)
        pointer.reset()
        pointerEnabledAt = ProcessInfo.processInfo.systemUptime
        DebugLog.log("calibrated  neutral=\(String(describing: pointer.absolute.neutral)) screen=\(screen)")
        hud.show("Calibrated · head pointer on")
    }

    private func realMouseUsed() {
        guard settings.pointerEnabled, settings.stopPointerOnMouse, !calibration.isShowing else { return }
        // Grace period: you may have just used the mouse to switch the pointer on.
        guard ProcessInfo.processInfo.systemUptime - pointerEnabledAt > 1.5 else { return }
        settings.pointerEnabled = false
        DispatchQueue.main.async { self.hud.show("Head pointer off · mouse in use") }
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
        menu.addItem(toggle("Head Pointer (move the mouse)", settings.pointerEnabled, #selector(togglePointerAction),
                            key: "m", modifiers: [.control, .option]))
        let rec = item(recorder.isRecording ? "Stop Recording Motion" : "Record Motion for Tuning",
                       #selector(toggleRecording))
        rec.keyEquivalent = "r"
        rec.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(rec)
        let recal = item("Recalibrate Head Pointer…", #selector(recalibrate))
        recal.keyEquivalent = "c"
        recal.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(recal)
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
            let i = toggle(s.rawValue.capitalized, Sensitivity.matching(level: settings.sensitivityLevel) == s,
                           #selector(setSensitivity(_:)))
            i.representedObject = s.rawValue
            sensMenu.addItem(i)
        }
        sensMenu.addItem(.separator())
        sensMenu.addItem(item("Custom… (slider in Live Monitor)", #selector(openMonitor)))
        let sensItem = NSMenuItem(title: "Sensitivity: \(settings.sensitivityName)", action: nil, keyEquivalent: "")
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
    @objc private func togglePointerAction() { togglePointer() }
    @objc private func toggleSwitching() { settings.switchingEnabled.toggle() }
    @objc private func toggleClicking() { settings.clickingEnabled.toggle() }

    @objc private func setMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let m = SwitchMode(rawValue: raw) { settings.switchMode = m }
    }

    @objc private func setSensitivity(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let s = Sensitivity(rawValue: raw) { settings.sensitivityLevel = s.level }
    }

    @objc private func openMonitor() {
        if monitorWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: LiveMonitorView(live: live, settings: settings)))
            w.title = "HeadPilot"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            let available = (NSScreen.main?.visibleFrame.height ?? 800) - 40
            w.setContentSize(NSSize(width: 460, height: min(760, available)))
            monitorWindow = w
        }
        monitorWindow?.center()
        NSApp.activate()
        monitorWindow?.makeKeyAndOrderFront(nil)
    }
}
