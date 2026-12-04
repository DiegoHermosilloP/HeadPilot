import AppKit
import SwiftUI

/// The Settings and setup windows.
extension AppDelegate {

    func makeWindow(title: String, content: some View, size: NSSize, resizable: Bool) -> NSWindow {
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
        // Re-check whether motion still needs to stream once the window is gone (e.g. while paused).
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            DispatchQueue.main.async { self?.updateMotionStream() }
        }
        return w
    }

    func openSettings(_ section: SettingsSection) {
        nav.section = section
        if settingsWindow == nil {
            let available = (NSScreen.main?.visibleFrame.height ?? 800) - 60
            settingsWindow = makeWindow(title: "HeadPilot Settings",
                                        content: SettingsView(settings: settings, live: live, nav: nav),
                                        size: NSSize(width: 900, height: min(680, available)), resizable: true)
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
        updateMotionStream()
    }

    func showOnboarding() {
        live.testGesture = nil
        live.onboardingStep = 0
        if onboardingWindow == nil {
            onboardingWindow = makeWindow(title: "Welcome to HeadPilot",
                                          content: OnboardingView(settings: settings, live: live),
                                          size: NSSize(width: 840, height: 620), resizable: false)
        }
        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        updateMotionStream()
    }

    func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "onboardingDone")
        onboardingWindow?.close()
        onboardingWindow = nil
        hud.show("HeadPilot is ready")
        updateMotionStream()
    }
}
