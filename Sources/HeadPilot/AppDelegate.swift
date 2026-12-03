import AppKit
import SwiftUI
import Combine
import Carbon
import CoreMotion
import ServiceManagement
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
    private let lockRing = LockRing()
    private var pointerWasEnabled = false
    private var pointerEnabledAt: TimeInterval = 0
    /// Space / Return / Esc are grabbed system-wide only while the calibration target is up.
    private var calibrationKeys: [UInt32] = []

    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let nav = SettingsNavigation()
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
            self?.live.airpodsConnected = status == .connected
            self?.updatePermissions()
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
        live.openSettings = { [weak self] section in self?.openSettings(section) }
        live.runOnboarding = { [weak self] in self?.showOnboarding() }
        live.finishOnboarding = { [weak self] in self?.finishOnboarding() }
        live.setLaunchAtLogin = { [weak self] on in self?.setLaunchAtLogin(on) }
        live.launchAtLogin = SMAppService.mainApp.status == .enabled
        DebugLog.log("windows at launch: " + switcher.visibleWindows().map {
            "\(NSRunningApplication(processIdentifier: $0.pid)?.localizedName ?? "?") \(Int($0.bounds.width))x\(Int($0.bounds.height))"
        }.joined(separator: ", "))

        mouseWatcher.onRealMouseUse = { [weak self] in self?.realMouseUsed() }
        pointer.onLockChange = { [weak self] p in
            guard let self else { return }
            self.lockRing.show(at: self.settings.clickingEnabled && self.settings.pointerDwellLock ? p : nil)
        }

        updatePermissions()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updatePermissions()
        }

        // Developer hook: render every Settings page and setup step to PNGs, then quit.
        if let dir = ProcessInfo.processInfo.environment["HEADPILOT_SNAPSHOT"] {
            snapshotAll(to: URL(fileURLWithPath: dir))
            return
        }

        // First launch: walk through setup (permissions are requested from there, not with a surprise prompt).
        if !UserDefaults.standard.bool(forKey: "onboardingDone") {
            showOnboarding()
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
            pointer.lock.dwell = settings.pointerDwell
            pointer.lock.slack = settings.pointerLockSlack
            pointerEnabledChanged()
            updateIcon()
        }
    }

    // MARK: - Gestures

    private func handle(_ s: MotionSample) {
        // Live readings only while a window shows them, at ~30 fps.
        let onboarding = onboardingWindow?.isVisible == true
        let showingLive = onboarding || (settingsWindow?.isVisible == true && nav.section == .test)
        if showingLive, s.time - lastUIUpdate > 1.0 / 30 {
            live.sample = s
            lastUIUpdate = s.time
        }

        if max(abs(s.yawRate), abs(s.pitchRate), abs(s.rollRate)) > 1.0 {
            DebugLog.log(String(format: "motion  yawRate %+5.2f  pitchRate %+5.2f  rollRate %+5.2f   yaw %+6.1f°",
                                s.yawRate, s.pitchRate, s.rollRate, s.yaw * 180 / .pi))
        }

        pointer.remember(s)
        let pointing = settings.pointerEnabled && !settings.paused && !calibration.isShowing && pointer.isReady
        if pointing { pointer.feed(s) }
        // While the cursor is locked onto something, a nod counts even if the head wasn't perfectly still.
        detector.bypassStillness = pointing && settings.pointerDwellLock && pointer.lock.isHeld

        let detected = detector.feed(s)
        if recorder.isRecording {
            // Recording for tuning: save everything, show what was detected, but don't act on it.
            recorder.write(s, gesture: detected)
            if let g = detected { live.record("(recording) \(g.rawValue)") }
            return
        }
        guard let g = detected else { return }

        // Onboarding's "give it a try" step: show the gesture, don't act on it.
        if onboarding {
            switch g {
            case .flickLeft, .flickRight:
                live.testGesture = String(format: "Flick %@ · %.0f°", g == .flickLeft ? "left" : "right",
                                          detector.lastFlickAngle * 180 / .pi)
            case .nod: live.testGesture = "Nod"
            case .tiltLeft, .tiltRight: live.testGesture = "Tilt"
            }
            return
        }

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
        case .nod, .tiltLeft, .tiltRight:
            guard settings.clickingEnabled else { return }
            var at: CGPoint?
            if pointing {
                if settings.pointerDwellLock {
                    // Only click on a spot you rested on; ignores nods made while steering.
                    guard let locked = pointer.lockedTarget(forGestureAt: detector.lastGestureStart) else {
                        live.record("\(g == .nod ? "Nod" : "Tilt") ignored: rest on a spot first")
                        return
                    }
                    at = locked
                } else {
                    // A nod drags the pointer down and back; click where it was when the nod began.
                    at = pointer.position(at: detector.lastGestureStart)
                }
            }
            text = g == .nod ? clicker.leftClick(at: at) : clicker.rightClick(at: at)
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
        // The overlay can't always get keyboard focus (macOS may keep it with the app in front),
        // so capture the confirm/cancel keys directly. They're released as soon as it closes.
        releaseCalibrationKeys()
        for key in [kVK_Space, kVK_Return, kVK_ANSI_KeypadEnter] {
            calibrationKeys.append(hotKeys.register(keyCode: key, modifiers: 0) { [weak self] in
                guard let self, self.calibration.isShowing else { return }
                self.calibration.confirm()
            })
        }
        calibrationKeys.append(hotKeys.register(keyCode: kVK_Escape, modifiers: 0) { [weak self] in
            self?.calibration.cancel()
        })

        calibration.show(
            onConfirm: { [weak self] in
                guard let self else { return }
                let t = self.pointer.lastSampleTime
                self.finishCalibration(from: t - 0.4, to: t)
            },
            onCancel: { [weak self] in
                guard let self else { return }
                self.releaseCalibrationKeys()
                if !self.pointer.absolute.isCalibrated { self.settings.pointerEnabled = false }
            })
    }

    private func releaseCalibrationKeys() {
        calibrationKeys.forEach(hotKeys.unregister)
        calibrationKeys.removeAll()
    }

    private func finishCalibration(from: TimeInterval, to: TimeInterval) {
        releaseCalibrationKeys()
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
        pointer.reset()   // also clears the lock ring
        hud.show(settings.paused ? "HeadPilot paused" : "HeadPilot on")
    }

    // MARK: - Permissions

    private func updatePermissions() {
        let trusted = AXIsProcessTrusted()
        if live.accessibilityTrusted != trusted {
            live.accessibilityTrusted = trusted
            updateIcon()
        }
        let motionPermission: LiveState.Permission
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .authorized: motionPermission = .allowed
        case .denied, .restricted: motionPermission = .denied
        default: motionPermission = motion.status == .connected ? .allowed : .notAsked
        }
        if live.motionPermission != motionPermission { live.motionPermission = motionPermission }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            DebugLog.log("launch at login failed: \(error)")
            hud.show("Couldn't change Open at login")
        }
        live.launchAtLogin = SMAppService.mainApp.status == .enabled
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

        let status = NSMenuItem(title: settings.paused ? "HeadPilot is paused" : live.status, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if !live.accessibilityTrusted || live.motionPermission == .denied {
            menu.addItem(item("Finish Setting Up…", #selector(openGeneralSettings)))
        }
        menu.addItem(.separator())

        menu.addItem(toggle(settings.paused ? "Resume" : "Pause", false, #selector(togglePauseAction), key: "p",
                            modifiers: [.control, .option]))
        menu.addItem(.separator())
        menu.addItem(toggle("Flick to Switch", settings.switchingEnabled, #selector(toggleSwitching)))
        menu.addItem(toggle("Nod to Click", settings.clickingEnabled, #selector(toggleClicking)))
        menu.addItem(toggle("Head Pointer", settings.pointerEnabled, #selector(togglePointerAction),
                            key: "m", modifiers: [.control, .option]))
        if settings.pointerEnabled && settings.pointerStyle == .lookToPoint {
            let recal = item("Recalibrate", #selector(recalibrate))
            recal.keyEquivalent = "c"
            recal.keyEquivalentModifierMask = [.control, .option]
            recal.indentationLevel = 1
            menu.addItem(recal)
        }
        if recorder.isRecording {
            menu.addItem(item("Stop Recording Motion", #selector(toggleRecording)))
        }
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openGeneralSettings), key: ","))
        menu.addItem(item("Test & Tune…", #selector(openTestSettings)))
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

    @objc private func openGeneralSettings() { openSettings(.general) }
    @objc private func openTestSettings() { openSettings(.test) }

    // MARK: - Windows

    private func makeWindow(title: String, content: some View, size: NSSize, resizable: Bool) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: content))
        w.title = title
        w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        if resizable { w.styleMask.insert(.resizable) }
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .aqua)   // the design is light-only
        w.backgroundColor = NSColor(Theme.paper)
        w.isReleasedWhenClosed = false
        w.setContentSize(size)
        w.center()
        return w
    }

    private func openSettings(_ section: SettingsSection) {
        nav.section = section
        if settingsWindow == nil {
            let available = (NSScreen.main?.visibleFrame.height ?? 800) - 60
            settingsWindow = makeWindow(title: "HeadPilot Settings",
                                        content: SettingsView(settings: settings, live: live, nav: nav),
                                        size: NSSize(width: 900, height: min(680, available)), resizable: true)
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        live.testGesture = nil
        if onboardingWindow == nil {
            onboardingWindow = makeWindow(title: "Welcome to HeadPilot",
                                          content: OnboardingView(settings: settings, live: live),
                                          size: NSSize(width: 840, height: 620), resizable: false)
        }
        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "onboardingDone")
        onboardingWindow?.close()
        onboardingWindow = nil
        hud.show("HeadPilot is ready")
    }

    // MARK: - Design snapshots (developer hook)

    private func snapshotAll(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var jobs: [(String, () -> NSWindow?)] = SettingsSection.allCases.map { section in
            ("settings-\(section.rawValue)", { [unowned self] in self.openSettings(section); return self.settingsWindow })
        }
        for step in 0..<5 {
            jobs.append(("onboarding-\(step + 1)", { [unowned self] in
                self.onboardingWindow?.close()
                self.onboardingWindow = self.makeWindow(title: "Welcome",
                    content: OnboardingView(settings: self.settings, live: self.live, initialStep: step),
                    size: NSSize(width: 840, height: 620), resizable: false)
                self.onboardingWindow?.makeKeyAndOrderFront(nil)
                return self.onboardingWindow
            }))
        }
        func run(_ i: Int) {
            guard i < jobs.count else { NSApp.terminate(nil); return }
            let (name, open) = jobs[i]
            let window = open()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                // Capture the real window (our own windows don't need screen-recording permission).
                if let id = window?.windowNumber,
                   let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(id), [.boundsIgnoreFraming, .bestResolution]) {
                    let rep = NSBitmapImageRep(cgImage: cg)
                    try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
                }
                run(i + 1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { run(0) }
    }
}
