import AppKit
import os

let log = Logger(subsystem: "local.tuck.app", category: "tuck")

struct RunningManaged {
    let app: NSRunningApplication
    let entry: ManagedApp
    let isTucked: Bool
    var showsInDock: Bool { app.activationPolicy == .regular }
}

/// Launches whitelisted apps without a Dock icon, hides them, and brings them back.
final class AppManager: ObservableObject {
    static let shared = AppManager()
    let interceptor = ClickInterceptor()
    var onChange: (() -> Void)?

    @Published private(set) var trusted = AXIsProcessTrusted()
    @Published private(set) var status: [String: String] = [:]   // bundle ID -> note shown in Settings

    private var tucked: Set<pid_t> = []
    private var launching: Set<String> = []
    private var hasHelpers: Set<String> = []
    private var lastAutoRelaunch: [String: Date] = [:]
    private var observers: [NSObjectProtocol] = []
    private var trustTimer: Timer?

    func start() {
        interceptor.onRedButton = { [weak self] pid in self?.tuck(pid) }
        let center = NSWorkspace.shared.notificationCenter
        func on(_ name: Notification.Name, _ body: @escaping (NSRunningApplication) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { note in
                if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { body(app) }
            })
        }
        on(NSWorkspace.didLaunchApplicationNotification) { [weak self] in self?.launched($0) }
        on(NSWorkspace.didTerminateApplicationNotification) { [weak self] in
            self?.tucked.remove($0.processIdentifier); self?.refresh()
        }
        on(NSWorkspace.didActivateApplicationNotification) { [weak self] in
            if self?.tucked.remove($0.processIdentifier) != nil { self?.refresh() }
        }
        if !trusted { requestTrust() }
        SmartCloseSync.shared.schedule()
        trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.checkTrust() }
        checkTrust()
        refresh()
    }

    // MARK: Permission

    func requestTrust() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    /// Opens the Accessibility list and shows Tuck in Finder, ready to drag in if macOS hasn't listed it.
    func openTrustSettings() {
        requestTrust()
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func checkTrust() {
        let now = AXIsProcessTrusted()
        if now != trusted { trusted = now; onChange?() }
        if now && !interceptor.isRunning {
            let ok = interceptor.start()
            log.notice("click interceptor started: \(ok)")
        }
        interceptor.keepFirst()
    }

    // MARK: State

    private func managedApps() -> [(NSRunningApplication, ManagedApp)] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard !app.isTerminated, let entry = Store.shared.entry(for: app.bundleIdentifier) else { return nil }
            return (app, entry)
        }
    }

    func running() -> [RunningManaged] {
        let all = managedApps().map { app, entry in
            // macOS doesn't report isHidden for apps without a Dock icon, so ask the app itself.
            let hidden = trusted ? AX.bool(AX.app(app.processIdentifier), kAXHiddenAttribute) : nil
            return RunningManaged(app: app, entry: entry,
                                  isTucked: hidden == true || app.isHidden || tucked.contains(app.processIdentifier))
        }
        // Some apps (AnyDesk, for one) run invisible helpers under the same bundle ID. List the copy with the windows.
        return Dictionary(grouping: all, by: \.entry.bundleID).values.flatMap { copies -> [RunningManaged] in
            guard trusted, copies.count > 1 else { return copies }
            hasHelpers.insert(copies[0].entry.bundleID)
            let real = copies.filter { $0.showsInDock || $0.isTucked || hasWindows($0.app) }
            return real.isEmpty ? [copies[0]] : real
        }.sorted { $0.entry.name.localizedCaseInsensitiveCompare($1.entry.name) == .orderedAscending }
    }

    private func hasWindows(_ app: NSRunningApplication) -> Bool { !AX.windows(AX.app(app.processIdentifier)).isEmpty }

    func refresh() {
        interceptor.setManaged(Set(managedApps().map { $0.0.processIdentifier }))
        onChange?()
    }

    // MARK: Hide and restore

    func tuck(_ pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        let ax = AX.app(pid)
        let fullScreen = AX.windows(ax).filter { AX.bool($0, "AXFullScreen") == true }
        fullScreen.forEach { AX.set($0, "AXFullScreen", false) }
        // Leaving full screen is animated; hiding during the animation is ignored.
        DispatchQueue.main.asyncAfter(deadline: .now() + (fullScreen.isEmpty ? 0 : 1.2)) {
            self.tucked.insert(pid)
            AX.set(ax, kAXHiddenAttribute, true)
            self.refresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                guard self.tucked.contains(pid) else { return }
                if AX.bool(ax, kAXHiddenAttribute) == true || app.isHidden { log.notice("tucked \(pid)"); return }
                if app.hide() { log.notice("tucked \(pid) with hide()"); return }
                log.notice("app \(pid) ignored hide; minimizing its windows")
                AX.windows(ax).forEach { AX.set($0, kAXMinimizedAttribute, true) }
            }
        }
    }

    func restore(_ item: RunningManaged) {
        let app = item.app, pid = app.processIdentifier, ax = AX.app(pid)
        log.notice("restoring \(pid) from the menu")
        let wasMinimized = tucked.remove(pid) != nil && AX.bool(ax, kAXHiddenAttribute) != true
        AX.set(ax, kAXHiddenAttribute, false)
        app.unhide()
        if wasMinimized { AX.windows(ax).forEach { AX.set($0, kAXMinimizedAttribute, false) } }
        NSApp.yieldActivation(to: app)
        app.activate()
        AX.set(ax, kAXFrontmostAttribute, true)
        refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // Nothing to show: ask for a new window, as a Dock click would, keeping the current Dock state.
            if !app.isTerminated && AX.windows(ax).isEmpty {
                self.open(item.entry, withoutDockIcon: !item.showsInDock) { _ in }
            }
        }
    }

    /// Asks every copy of the app to quit, including helpers that would otherwise keep running unseen.
    func quit(_ item: RunningManaged) {
        Self.liveInstances(of: item.entry.bundleID).forEach { $0.terminate() }
    }

    /// Ends the whole app at once, background parts included. Unsaved changes are lost, as with the Force Quit window.
    func forceQuit(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard pid > 0 else { return }
        let pids = Set(Self.processes(running: app.executableURL)).union([pid])
        log.notice("force quitting \(pid) and \(pids.count - 1) helpers")
        pids.forEach { kill($0, SIGKILL) }
    }

    /// Processes started from exactly this executable. Background services don't show up as NSRunningApplications.
    static func processes(running executable: URL?) -> [pid_t] {
        // realpath, because URL's own symlink resolving drops "/private" and wouldn't match proc_pidpath.
        guard let executable, let real = realpath(executable.path, nil) else { return [] }
        defer { free(real) }
        let path = String(cString: real)
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(Int(max(0, count))).filter { pid in
            var buffer = [CChar](repeating: 0, count: 4096)
            return pid > 0 && pid != getpid() && proc_pidpath(pid, &buffer, 4096) > 0 && String(cString: buffer) == path
        }
    }

    // MARK: Launching without a Dock icon

    private static let noDockOption: String? = {
        let path = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices"
        guard let handle = dlopen(path, RTLD_NOW), let symbol = dlsym(handle, "_kLSOpenOptionUIElementLaunchKey") else { return nil }
        return symbol.assumingMemoryBound(to: CFString.self).pointee as String
    }()

    /// Uses a private LaunchServices option. The app's files are never modified.
    /// If a macOS update removes it, apps simply launch normally.
    private func open(_ entry: ManagedApp, withoutDockIcon: Bool, activate: Bool = true, newInstance: Bool = false,
                      done: @escaping (NSRunningApplication?) -> Void) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID)
            ?? (FileManager.default.fileExists(atPath: entry.path) ? URL(fileURLWithPath: entry.path) : nil) else { return done(nil) }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = activate
        config.createsNewApplicationInstance = newInstance
        let selector = NSSelectorFromString("_setAdditionalLSOpenOptions:")
        if withoutDockIcon, let key = Self.noDockOption, config.responds(to: selector) {
            config.perform(selector, with: [key: true] as NSDictionary)
        }
        NSWorkspace.shared.openApplication(at: url, configuration: config) { app, error in
            if let error { log.error("open \(entry.bundleID) failed: \(error.localizedDescription)") }
            DispatchQueue.main.async { done(app) }
        }
    }

    private func launched(_ app: NSRunningApplication) {
        refresh()
        // Helpers can start as normal apps and drop their Dock icon a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.removeDockIconIfNeeded(app) }
    }

    private func removeDockIconIfNeeded(_ app: NSRunningApplication) {
        guard Self.isAlive(app.processIdentifier) else { return }
        guard let id = app.bundleIdentifier, let entry = Store.shared.entry(for: id),
              !launching.contains(id), app.activationPolicy == .regular,
              !Self.hasTarget(app.processIdentifier) else { return }
        // Opening an app that's hidden should bring it back, not leave a second copy running.
        if let hidden = running().first(where: { $0.entry.bundleID == id && $0.isTucked && $0.app.processIdentifier != app.processIdentifier }) {
            log.notice("closing second copy \(app.processIdentifier); restoring \(hidden.app.processIdentifier)")
            app.terminate()
            return restore(hidden)
        }
        guard entry.hideFromDock, Store.shared.autoRelaunch, !Store.shared.keepsDockIcon(id),
              // Never loop, whatever the app does.
              Date().timeIntervalSince(lastAutoRelaunch[id] ?? .distantPast) > 10 else { return }
        lastAutoRelaunch[id] = Date()
        relaunchWithoutDockIcon(app, entry)
    }

    /// Asks the app to quit normally (it can still prompt to save), then starts it again without a Dock icon.
    func relaunchWithoutDockIcon(_ app: NSRunningApplication, _ entry: ManagedApp) {
        guard launching.insert(entry.bundleID).inserted else { return }
        status[entry.bundleID] = "Relaunching…"
        quitAndReopen(app, entry, retries: 1)
    }

    private func quitAndReopen(_ app: NSRunningApplication, _ entry: ManagedApp, retries: Int) {
        let id = entry.bundleID
        // Helpers already running under this ID may outlive the window, and don't mean the app was reopened.
        let helpers = Set(Self.liveInstances(of: id).map(\.processIdentifier))
        app.terminate()
        waitForExit(app.processIdentifier, until: Date() + 60) { exited in
            guard exited else { return self.finishRelaunch(id, "Didn't quit, so it still has its Dock icon.") }
            // Someone may have opened it from the Dock in the meantime. That copy has an icon, so it needs the same treatment.
            if let other = Self.liveInstances(of: id).first(where: { !helpers.contains($0.processIdentifier) }) {
                guard other.activationPolicy == .regular else { return self.finishRelaunch(id, nil) }
                guard retries > 0 else { return self.finishRelaunch(id, "It was reopened with its Dock icon. Try again from Tuck's menu.") }
                return self.quitAndReopen(other, entry, retries: retries - 1)
            }
            // The old copy is gone, so ask for a new one: macOS can still list the old one as running for a while.
            self.open(entry, withoutDockIcon: true, newInstance: true) { newApp in
                guard let newApp else { return self.finishRelaunch(id, "Couldn't reopen this app.") }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    let hasIcon = newApp.activationPolicy == .regular
                    log.notice("relaunched \(id, privacy: .public), Dock icon: \(hasIcon)")
                    if Self.isAlive(newApp.processIdentifier) { Store.shared.recordRelaunch(id, iconReturned: hasIcon) }
                    self.finishRelaunch(id, hasIcon ? "This app put its Dock icon back. Only its windows will hide." : nil)
                }
            }
        }
    }

    private func finishRelaunch(_ id: String, _ note: String?) {
        launching.remove(id)
        status[id] = note
        refresh()
    }

    private static func isAlive(_ pid: pid_t) -> Bool { pid > 0 && (kill(pid, 0) == 0 || errno == EPERM) }

    private static func liveInstances(of id: String) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { isAlive($0.processIdentifier) }
    }

    /// Checks the process itself. NSRunningApplication.isTerminated can lag many seconds when an app leaves helpers running.
    private func waitForExit(_ pid: pid_t, until deadline: Date, _ done: @escaping (Bool) -> Void) {
        if !Self.isAlive(pid) { return done(true) }
        if Date() > deadline { return done(false) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.waitForExit(pid, until: deadline, done) }
    }

    /// Whether a process was started with a file, address or several options, such as a remote session.
    /// Restarting it would lose that, so Tuck leaves it alone.
    static func hasTarget(_ pid: pid_t) -> Bool {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return false }
        var data = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &data, &size, nil, 0) == 0, size > 4 else { return false }
        let argc = Int(data.withUnsafeBytes { $0.load(as: Int32.self) })
        // Layout: argc, executable path, zero padding, then argc zero-terminated arguments.
        var index = 4
        while index < size, data[index] != 0 { index += 1 }
        while index < size, data[index] == 0 { index += 1 }
        let args = data[index..<size].split(separator: 0, maxSplits: argc, omittingEmptySubsequences: false)
            .prefix(argc).dropFirst().map { String(decoding: $0, as: UTF8.self) }
            .filter { !$0.isEmpty && !$0.hasPrefix("-psn") }
        return args.count > 1 || args.contains { !$0.hasPrefix("-") }
    }

    // MARK: Quitting Tuck

    /// Gives apps their windows and Dock icons back so nothing is left running out of reach.
    func releaseAll(_ done: @escaping () -> Void) {
        let items = running().filter { item in
            let agent = item.app.bundleURL.flatMap { Bundle(url: $0) }?.object(forInfoDictionaryKey: "LSUIElement")
            // A helper on its own has nothing to show; opening it would pop up a window.
            if !item.isTucked && hasHelpers.contains(item.entry.bundleID) && !hasWindows(item.app) { return false }
            let isNaturalAgent = (agent as? Bool) == true || (agent as? String) == "1"
            return item.isTucked || (!item.showsInDock && !isNaturalAgent)
        }
        let group = DispatchGroup()
        for item in items where !item.app.isTerminated {
            let ax = AX.app(item.app.processIdentifier)
            if item.isTucked {
                AX.set(ax, kAXHiddenAttribute, false)
                item.app.unhide()
                AX.windows(ax).forEach { AX.set($0, kAXMinimizedAttribute, false) }
            }
            group.enter()
            // A normal open of a running app makes macOS restore its Dock icon.
            open(item.entry, withoutDockIcon: false, activate: false) { _ in group.leave() }
        }
        var finished = false
        let finish = { if !finished { finished = true; done() } }
        group.notify(queue: .main, execute: finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: finish)
    }
}
