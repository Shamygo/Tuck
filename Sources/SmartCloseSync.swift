import AppKit

/// Keeps every app whitelisted in Tuck (and Tuck itself) on SmartClose's ignore list, so SmartClose leaves them alone.
/// SmartClose only reads its settings at launch, so it's restarted, but only when the list really changes.
final class SmartCloseSync {
    static let shared = SmartCloseSync()
    static let bundleID = "com.smartclose.app"
    private static let settingsKey = "SmartClose.Settings"
    private let defaults = UserDefaults.standard
    private var pending: DispatchWorkItem?
    private var busy = false

    struct Merge: Equatable { var ignored: [String]; var added: [String]; var changed: Bool }

    /// `added` is what Tuck put there earlier. Entries the user made in SmartClose are never removed.
    static func merge(ignored: [String], wanted: [String], added: [String]) -> Merge {
        let stale = Set(added).subtracting(wanted)
        let missing = wanted.filter { !ignored.contains($0) }
        return Merge(ignored: ignored.filter { !stale.contains($0) } + missing,
                     added: (Set(added).intersection(wanted).union(missing)).sorted(),
                     changed: !missing.isEmpty || ignored.contains { stale.contains($0) })
    }

    /// Waits a moment so adding several apps causes one restart.
    func schedule() {
        // Test builds that share this code must never touch the real SmartClose settings.
        guard Bundle.main.bundleIdentifier == "local.tuck.app" else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.sync() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func read() -> (settings: [String: Any], merge: Merge)? {
        CFPreferencesAppSynchronize(Self.bundleID as CFString)
        guard let data = CFPreferencesCopyAppValue(Self.settingsKey as CFString, Self.bundleID as CFString) as? Data,
              let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ignored = settings["ignoredBundleIDs"] as? [String] else { return nil }
        let wanted = [Bundle.main.bundleIdentifier ?? "local.tuck.app"] + Store.shared.apps.map(\.bundleID)
        return (settings, Self.merge(ignored: ignored, wanted: wanted, added: defaults.stringArray(forKey: "smartCloseAdded") ?? []))
    }

    private func sync() {
        guard !busy else { return schedule() }
        guard let current = read(), current.merge.changed else { return }
        busy = true
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first
        let url = running?.bundleURL
        running?.terminate()
        waitForExit(running, until: Date() + 5) { exited in
            // Writing while SmartClose runs would just be overwritten by it.
            guard exited else { self.busy = false; log.error("SmartClose didn't quit; ignore list not updated"); return }
            self.write()
            guard let url else { self.busy = false; return }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            // Start it the way login does; a normal launch opens SmartClose's settings window.
            let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                               targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                               transactionID: AETransactionID(kAnyTransactionID))
            event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
            config.appleEvent = event
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error { log.error("couldn't reopen SmartClose: \(error.localizedDescription)") }
                DispatchQueue.main.async { self.busy = false }
            }
        }
    }

    private func write() {
        // Read again: SmartClose may have saved something as it quit.
        guard let current = read() else { return }
        var settings = current.settings
        let merge = current.merge
        settings["ignoredBundleIDs"] = merge.ignored
        guard let data = try? JSONSerialization.data(withJSONObject: settings) else { return }
        CFPreferencesSetAppValue(Self.settingsKey as CFString, data as CFData, Self.bundleID as CFString)
        guard CFPreferencesAppSynchronize(Self.bundleID as CFString) else { log.error("couldn't save SmartClose's settings"); return }
        defaults.set(merge.added, forKey: "smartCloseAdded")
        log.notice("SmartClose now ignores \(merge.ignored.count) apps")
    }

    private func waitForExit(_ app: NSRunningApplication?, until deadline: Date, _ done: @escaping (Bool) -> Void) {
        guard let app, kill(app.processIdentifier, 0) == 0 else { return done(true) }
        if Date() > deadline { return done(false) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.waitForExit(app, until: deadline, done) }
    }
}
