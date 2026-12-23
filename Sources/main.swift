import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let manager = AppManager.shared
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        statusItem.button?.imagePosition = .imageLeading
        manager.onChange = { [weak self] in self?.updateIcon() }
        manager.start()
        updateIcon()
        if Store.shared.apps.isEmpty { showSettings() }
    }

    /// Opening Tuck again from Finder or Spotlight shows its settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { showSettings(); return false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let event = NSAppleEventManager.shared().currentAppleEvent
        // SmartClose quits apps when their last window closes, which would stop Tuck whenever Settings is closed.
        if let pid = event?.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value,
           NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.smartclose.app" {
            log.notice("ignored a quit request from SmartClose")
            return .terminateCancel
        }
        // During logout or restart, macOS closes everything itself.
        let reason = event?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))
        if reason != nil { return .terminateNow }
        manager.releaseAll { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    private func updateIcon() {
        let count = manager.running().filter(\.isTucked).count
        let symbol = !manager.trusted ? "exclamationmark.triangle" : count > 0 ? "tray.full.fill" : "tray"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Tuck, \(count) hidden")
        statusItem.button?.title = count > 0 ? " \(count)" : ""
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !manager.trusted {
            add(menu, "Allow Accessibility Access…", #selector(grant))
            menu.addItem(.separator())
        }
        let apps = manager.running()
        let hidden = apps.filter(\.isTucked)
        menu.addItem(.sectionHeader(title: "Hidden Apps"))
        if hidden.isEmpty {
            add(menu, "None", nil).isEnabled = false
        }
        hidden.forEach { addApp(menu, $0) }

        let open = apps.filter { !$0.isTucked }
        if !open.isEmpty {
            menu.addItem(.sectionHeader(title: "Open"))
            open.forEach { addApp(menu, $0) }
        }
        let inDock = apps.filter { $0.showsInDock && $0.entry.hideFromDock && !Store.shared.keepsDockIcon($0.entry.bundleID) }
        if !inDock.isEmpty {
            menu.addItem(.sectionHeader(title: "Still in Dock"))
            inDock.forEach {
                let item = add(menu, "Relaunch \($0.entry.name) Without Dock Icon…", #selector(relaunch(_:)))
                item.representedObject = $0
                item.image = icon($0)
            }
        }
        menu.addItem(.separator())
        let quittable = hidden + open
        if !quittable.isEmpty {
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            quittable.forEach {
                let item = add(submenu, $0.entry.name, #selector(forceQuit(_:)))
                item.representedObject = $0
                item.image = icon($0)
            }
            add(menu, "Force Quit", nil).submenu = submenu
        }
        add(menu, "Settings…", #selector(showSettings), ",")
        add(menu, "Quit Tuck", #selector(NSApplication.terminate(_:)), "q").target = NSApp
        updateIcon()
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "") -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func icon(_ app: RunningManaged) -> NSImage? {
        let image = app.app.icon?.copy() as? NSImage
        image?.size = NSSize(width: 18, height: 18)
        return image
    }

    /// Click to bring back; hold Option to quit instead.
    private func addApp(_ menu: NSMenu, _ app: RunningManaged) {
        let show = add(menu, app.entry.name, #selector(restore(_:)))
        let quit = add(menu, "Quit \(app.entry.name)", #selector(quitApp(_:)))
        quit.isAlternate = true
        quit.keyEquivalentModifierMask = .option
        show.keyEquivalentModifierMask = []
        for item in [show, quit] { item.representedObject = app; item.image = icon(app) }
    }

    @objc private func grant() { manager.openTrustSettings() }
    @objc private func restore(_ sender: NSMenuItem) { (sender.representedObject as? RunningManaged).map(manager.restore) }
    @objc private func quitApp(_ sender: NSMenuItem) { (sender.representedObject as? RunningManaged).map(manager.quit) }
    @objc private func forceQuit(_ sender: NSMenuItem) {
        if let item = sender.representedObject as? RunningManaged { manager.forceQuit(item.app) }
    }
    @objc private func relaunch(_ sender: NSMenuItem) {
        if let item = sender.representedObject as? RunningManaged { confirmRelaunch(item.app, item.entry) }
    }

    @objc func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "Tuck Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
