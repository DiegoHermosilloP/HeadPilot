#if DEBUG
import AppKit
import ApplicationServices

/// Developer tool (debug builds only): launched with HEADPILOT_SNAPSHOT=<folder>, HeadPilot renders
/// every Settings page and setup step to PNG, plus a text dump of what VoiceOver sees, then quits.
///
///     scripts/build-app.sh --debug
///     open -n --env HEADPILOT_SNAPSHOT=/tmp/shots build/HeadPilot.app
extension AppDelegate {

    static func firstScrollView(in view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        if let s = view as? NSScrollView { return s }
        for sub in view.subviews { if let s = firstScrollView(in: sub) { return s } }
        return nil
    }

    /// Walks a window the way VoiceOver does: through the system accessibility API, as a client.
    static func dumpAccessibility(windowTitle: String) -> [String] {
        func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
        }
        var lines: [String] = []
        func walk(_ el: AXUIElement, _ depth: Int) {
            guard depth < 40, lines.count < 2000 else { return }
            let role = attr(el, kAXRoleAttribute) as? String ?? "?"
            let texts = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
                .compactMap { attr(el, $0) as? String }.filter { !$0.isEmpty }
            var value = ""
            if let v = attr(el, kAXValueAttribute) { value = " = \(v)" }
            let boring = ["AXGroup", "AXScrollArea", "AXSplitGroup", "AXUnknown", "AXLayoutArea"]
            if !boring.contains(role) || !texts.isEmpty {
                lines.append(String(repeating: "  ", count: min(depth, 10)) + role + " " + texts.map { "\"\($0)\"" }.joined(separator: " ") + value)
            }
            for child in (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(child, depth + 1) }
        }
        let app = AXUIElementCreateApplication(getpid())
        for w in (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? [] where (attr(w, kAXTitleAttribute) as? String) == windowTitle {
            walk(w, 0)
        }
        return lines
    }


    func snapshotAll(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var jobs: [(String, () -> NSWindow?)] = SettingsSection.allCases.map { section in
            ("settings-\(section.rawValue)", { [unowned self] in self.openSettings(section); return self.settingsWindow })
        }
        // Lower half of each Settings page (scrolled down), since pages are taller than the window.
        jobs += SettingsSection.allCases.map { section in
            ("settings-\(section.rawValue)-lower", { [unowned self] in
                self.openSettings(section)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if let scroll = Self.firstScrollView(in: self.settingsWindow?.contentView) {
                        let docHeight = scroll.documentView?.frame.height ?? 0
                        let y = max(0, docHeight - scroll.contentView.bounds.height)
                        scroll.contentView.scroll(to: NSPoint(x: 0, y: scroll.documentView?.isFlipped == false ? 0 : y))
                        scroll.reflectScrolledClipView(scroll.contentView)
                    }
                }
                return self.settingsWindow
            })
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
        try? MenuBarIcon.make(paused: false).tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?
            .representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("menubar-icon.png"))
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
                // What VoiceOver sees: the window's accessibility tree as text. The query has to come
                // from another thread, because the main thread is the one answering it.
                let title = window?.title ?? ""
                // The accessibility dump is slow and opt-in: HEADPILOT_SNAPSHOT_AX=1.
                guard ProcessInfo.processInfo.environment["HEADPILOT_SNAPSHOT_AX"] == "1" else {
                    run(i + 1)
                    return
                }
                DispatchQueue.global().async {
                    _ = Self.dumpAccessibility(windowTitle: title)   // first pass wakes SwiftUI's tree up
                    Thread.sleep(forTimeInterval: 0.5)
                    let lines = Self.dumpAccessibility(windowTitle: title)
                    try? lines.joined(separator: "\n").write(to: dir.appendingPathComponent("\(name).ax.txt"),
                                                            atomically: true, encoding: .utf8)
                    DispatchQueue.main.async { run(i + 1) }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { run(0) }
    }
}
#endif
