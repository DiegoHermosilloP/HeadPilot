import AppKit
import SwiftUI
import Combine
import Carbon
import CoreMotion
import ServiceManagement
import HeadPilotCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let settings = Settings()
    let live = LiveState()
    let motion = MotionService()
    let detector = GestureDetector()
    let switcher = WindowSwitcher()
    let clicker = Clicker()
    let hud = FeedbackHUD()
    let pointer = PointerController()
    let calibration = CalibrationOverlay()
    let mouseWatcher = MouseActivityWatcher()
    let recorder = MotionRecorder()
    let lockRing = LockRing()
    let eyes = EyeClickController()
    var pointerWasEnabled = false
    var pointerEnabledAt: TimeInterval = 0
    /// Space / Return / Esc are grabbed system-wide only while the calibration target is up.
    var calibrationKeys: [UInt32] = []

    var statusItem: NSStatusItem!
    var settingsWindow: NSWindow?
    var onboardingWindow: NSWindow?
    let nav = SettingsNavigation()
    let hotKeys = HotKeys()
    var cancellables = Set<AnyCancellable>()
    var lastUIUpdate: TimeInterval = 0
    var peakTurn = 0.0
    var peakNod = 0.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        DebugLog.enabled = settings.diagnosticsEnabled
        if !settings.diagnosticsEnabled { try? FileManager.default.removeItem(at: DebugLog.url) }
        DebugLog.log("launch  sensitivity=\(settings.sensitivityName) invertYaw=\(settings.invertYaw) ax=\(AXIsProcessTrusted())")
        buildMainMenu()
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
        live.restart = {
            // Start a fresh copy a moment after this one quits (a new language applies at launch).
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
            try? p.run()
            NSApp.terminate(nil)
        }
        live.launchAtLogin = SMAppService.mainApp.status == .enabled
        DebugLog.log("windows at launch: " + switcher.visibleWindows().map {
            "\(NSRunningApplication(processIdentifier: $0.pid)?.localizedName ?? "?") \(Int($0.bounds.width))x\(Int($0.bounds.height))"
        }.joined(separator: ", "))

        mouseWatcher.onRealMouseUse = { [weak self] in self?.realMouseUsed() }
        eyes.onStatus = { [weak self] status in self?.live.eyeStatus = status.rawValue }
        eyes.onReading = { [weak self] l, r, progress, face in
            guard let self, self.settingsWindow?.isVisible == true,
                  self.nav.section == .clicking || self.nav.section == .test else { return }
            self.live.eyeOpenness = (l, r)
            self.live.eyeProgress = progress
            self.live.eyeFace = face
        }
        eyes.onClick = { [weak self] point, right, gesture in
            guard let self else { return }
            let text = right ? self.clicker.rightClick(at: point) : self.clicker.leftClick(at: point)
            self.live.record("\(L(gesture)) → \(L(text))")
            if self.settings.showFeedback { self.hud.show(text) }
            if self.settings.playSounds { NSSound(named: "Tink")?.play() }
        }
        eyes.onIgnored = { [weak self] gesture in
            self?.live.record("\(L(gesture)): \(L("ignored, rest on a spot first"))")
        }
        pointer.onLockChange = { [weak self] p in
            guard let self else { return }
            // With eye click on, its own ring (which also shows progress) takes over.
            let show = self.settings.clickingEnabled && self.settings.pointerDwellLock && !self.settings.eyeClickEnabled
            self.lockRing.show(at: show ? p : nil)
        }

        updatePermissions()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updatePermissions()
        }

        #if DEBUG
        // Developer hook (debug builds only): render every Settings page and setup step, then quit.
        if let dir = ProcessInfo.processInfo.environment["HEADPILOT_SNAPSHOT"] {
            snapshotAll(to: URL(fileURLWithPath: dir))
            return
        }
        #endif

        // First launch: walk through setup (permissions are requested from there, not with a surprise prompt).
        if !UserDefaults.standard.bool(forKey: "onboardingDone") {
            showOnboarding()
        }
    }

    func applySettings() {
        // objectWillChange fires before the value is stored; read on the next runloop turn.
        DispatchQueue.main.async { [self] in
            detector.config = settings.gestureConfig
            switcher.moveCursor = settings.moveCursor
            pointer.relative.config = settings.pointerConfig
            pointer.absolute.config = settings.absolutePointerConfig
            pointer.style = settings.pointerStyle
            pointer.lock.dwell = settings.pointerDwell
            pointer.lock.slack = settings.pointerLockSlack
            DebugLog.enabled = settings.diagnosticsEnabled
            for w in [settingsWindow, onboardingWindow] { w?.appearance = settings.appearance.nsAppearance }
            eyes.detector.config.longBlinkMin = settings.eyeBlinkTime
            eyes.detector.config.winksEnabled = settings.eyeWinks
            eyes.swapWinkSides = settings.swapWinkSides
            eyes.lock.dwell = settings.pointerDwell
            eyes.lock.slack = settings.pointerLockSlack
            updateEyeTracking()
            updateMotionStream()
            pointerEnabledChanged()
            updateIcon()
        }
    }

    // MARK: - Gestures

    func handle(_ s: MotionSample) {
        // Live readings only while a window shows them, at ~30 fps.
        let onboarding = onboardingWindow?.isVisible == true
        // Only the setup's "give it a try" step holds gestures back; on any other step HeadPilot works normally.
        let tryingGestures = onboarding && live.onboardingStep == LiveState.tryItStep
        let settingsOpen = settingsWindow?.isVisible == true
        let showingLive = tryingGestures || (settingsOpen && nav.section == .test)
        let showingSpeeds = settingsOpen && nav.section == .general
        if showingSpeeds {
            // Hold each peak briefly, then let it fall, so a quick gesture stays readable on the scale.
            peakTurn = max(abs(s.yawRate), peakTurn * 0.96)
            peakNod = max(abs(s.pitchRate), abs(s.rollRate), peakNod * 0.96)
        }
        if (showingLive || showingSpeeds), s.time - lastUIUpdate > 1.0 / 30 {
            if showingLive { live.sample = s }
            if showingSpeeds { live.peakTurnRate = peakTurn; live.peakNodRate = peakNod }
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
        if tryingGestures {
            switch g {
            case .flickLeft, .flickRight:
                live.reportTestGesture(String(format: L(g == .flickLeft ? "Flick left · %.0f°" : "Flick right · %.0f°"),
                                              detector.lastFlickAngle * 180 / .pi))
            case .nod: live.reportTestGesture(L("Nod"))
            case .tiltLeft, .tiltRight: live.reportTestGesture(L("Tilt"))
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
            text = "\(arrow) \(what ?? L("nothing there"))"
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

    @objc func toggleRecording() {
        if recorder.isRecording {
            recorder.end()
            eyes.stopRecording()
            live.recording = false
            hud.show(String(format: L("Recording saved (%d samples)"), recorder.sampleCount))
            DebugLog.log("recording saved  samples=\(recorder.sampleCount)")
        } else {
            recorder.begin()
            if eyes.isRunning { eyes.startRecording() }
            live.recording = true
            hud.show("● Recording motion")
            DebugLog.log("recording started")
        }
        updateMotionStream()
    }

    func togglePointer() {
        settings.pointerEnabled.toggle()
    }

    /// Runs whenever settings change: reacts to the pointer being switched on or off from
    /// anywhere (menu, hotkey, Live Monitor toggle).
    func pointerEnabledChanged() {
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

    @objc func recalibrate() {
        if settings.pointerStyle != .lookToPoint { settings.pointerStyle = .lookToPoint }
        if !settings.pointerEnabled {
            settings.pointerEnabled = true     // turning it on starts calibration
        } else {
            startCalibration()
        }
    }

    func startCalibration() {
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

    func releaseCalibrationKeys() {
        calibrationKeys.forEach(hotKeys.unregister)
        calibrationKeys.removeAll()
    }

    func finishCalibration(from: TimeInterval, to: TimeInterval) {
        releaseCalibrationKeys()
        let screen = calibration.screenCGFrame
        calibration.close()
        pointer.calibrate(screen: screen, from: from, to: to)
        pointer.reset()
        pointerEnabledAt = ProcessInfo.processInfo.systemUptime
        DebugLog.log("calibrated  neutral=\(String(describing: pointer.absolute.neutral)) screen=\(screen)")
        hud.show("Calibrated · head pointer on")
    }

    func realMouseUsed() {
        guard settings.pointerEnabled, settings.stopPointerOnMouse, !calibration.isShowing else { return }
        // Grace period: you may have just used the mouse to switch the pointer on.
        guard ProcessInfo.processInfo.systemUptime - pointerEnabledAt > 1.5 else { return }
        settings.pointerEnabled = false
        DispatchQueue.main.async { self.hud.show("Head pointer off · mouse in use") }
    }

    /// Motion only streams while something uses it: not while paused, unless a window shows live readings.
    func updateMotionStream() {
        let windowNeedsIt = onboardingWindow?.isVisible == true || settingsWindow?.isVisible == true || recorder.isRecording
        if settings.paused && !windowNeedsIt {
            motion.stop()
        } else {
            motion.start()
        }
    }

    /// The camera only runs while eye click is on and HeadPilot isn't paused.
    func updateEyeTracking() {
        if settings.eyeClickEnabled && !settings.paused { eyes.start() } else { eyes.stop() }
    }

    func togglePause() {
        settings.paused.toggle()
        detector.reset()
        pointer.reset()   // also clears the lock ring
        hud.show(settings.paused ? "HeadPilot paused" : "HeadPilot on")
    }

    // MARK: - Permissions

    func updatePermissions() {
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

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            DebugLog.log("launch at login failed: \(error)")
            hud.show("Couldn't change Open at login")
        }
        live.launchAtLogin = SMAppService.mainApp.status == .enabled
    }



}