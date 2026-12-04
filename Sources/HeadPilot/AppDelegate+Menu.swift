import AppKit
import HeadPilotCore

/// The menu bar icon, its menu, and the (hidden) main menu that provides standard shortcuts.
extension AppDelegate {

    func updateIcon() {
        guard let button = statusItem?.button else { return }
        button.image = MenuBarIcon.make(paused: settings.paused)
        button.appearsDisabled = settings.paused || motion.status != .connected || !live.accessibilityTrusted
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: L(settings.paused ? "HeadPilot is paused" : live.status), action: nil, keyEquivalent: "")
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

    func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: L(title), action: action, keyEquivalent: key)
        i.target = action == #selector(NSApplication.terminate(_:)) ? NSApp : self
        return i
    }

    func toggle(_ title: String, _ on: Bool, _ action: Selector, key: String = "",
                        modifiers: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let i = NSMenuItem(title: L(title), action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = modifiers
        i.target = self
        i.state = on ? .on : .off
        return i
    }

    @objc func togglePauseAction() { togglePause() }
    @objc func togglePointerAction() { togglePointer() }
    @objc func toggleSwitching() { settings.switchingEnabled.toggle() }
    @objc func toggleClicking() { settings.clickingEnabled.toggle() }

    @objc func openGeneralSettings() { openSettings(.general) }
    @objc func openTestSettings() { openSettings(.test) }

    /// A menu-bar-only app has no visible menu, but its main menu still provides the standard
    /// shortcuts (⌘W, ⌘Q, ⌘, and text editing) while one of its windows is focused.
    func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(), appMenu = NSMenu(title: "HeadPilot")
        appMenu.addItem(item("Settings…", #selector(openGeneralSettings), key: ","))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Quit HeadPilot", #selector(NSApplication.terminate(_:)), key: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let fileItem = NSMenuItem(), fileMenu = NSMenu(title: "File")
        fileMenu.addItem(NSMenuItem(title: L("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        fileItem.submenu = fileMenu
        main.addItem(fileItem)

        let editItem = NSMenuItem(), editMenu = NSMenu(title: "Edit")
        for (title, action, key) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                                     ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(NSMenuItem(title: L(title), action: action, keyEquivalent: key))
        }
        editItem.submenu = editMenu
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

}
