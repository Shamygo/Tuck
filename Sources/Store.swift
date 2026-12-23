import AppKit

struct ManagedApp: Codable, Identifiable, Equatable {
    var bundleID: String
    var name: String
    var path: String
    /// Launch without a Dock icon. When off, the red button only hides the windows.
    var hideFromDock = true
    var id: String { bundleID }
}

/// The whitelist and preferences, saved in UserDefaults.
final class Store: ObservableObject {
    static let shared = Store()
    private let defaults = UserDefaults.standard

    @Published var apps: [ManagedApp] = [] { didSet { save(); forgetDockIcons(); if apps.map(\.bundleID) != oldValue.map(\.bundleID) { SmartCloseSync.shared.schedule() } } }
    @Published var autoRelaunch: Bool { didSet { defaults.set(autoRelaunch, forKey: "autoRelaunch") } }

    /// How many times in a row each app put its Dock icon back after Tuck removed it.
    private(set) var iconReturns: [String: Int] = [:] { didSet { defaults.set(iconReturns, forKey: "iconReturns") } }

    private init() {
        iconReturns = defaults.dictionary(forKey: "iconReturns") as? [String: Int] ?? [:]
        defaults.register(defaults: ["autoRelaunch": true])
        autoRelaunch = defaults.bool(forKey: "autoRelaunch")
        if let data = defaults.data(forKey: "apps"),
           let saved = try? JSONDecoder().decode([ManagedApp].self, from: data) { apps = saved }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(apps) { defaults.set(data, forKey: "apps") }
    }

    /// Some apps, such as Gemini, always turn their icon back on, so restarting them achieves nothing.
    /// It takes two in a row, because opening an app from the Dock while it starts also brings the icon back.
    func keepsDockIcon(_ bundleID: String) -> Bool { iconReturns[bundleID, default: 0] >= 2 }

    func recordRelaunch(_ bundleID: String, iconReturned: Bool) {
        iconReturns[bundleID] = iconReturned ? iconReturns[bundleID, default: 0] + 1 : nil
    }

    /// Turning "No Dock icon" off and on again, or re-adding the app, lets Tuck try once more.
    private func forgetDockIcons() {
        let wanted = Set(apps.filter(\.hideFromDock).map(\.bundleID))
        if iconReturns.keys.contains(where: { !wanted.contains($0) }) { iconReturns = iconReturns.filter { wanted.contains($0.key) } }
    }

    func entry(for bundleID: String?) -> ManagedApp? { apps.first { $0.bundleID == bundleID } }

    /// Finder can't run without its Dock icon, and Tuck can't manage itself.
    static func canManage(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return bundleID != "com.apple.finder" && bundleID != "com.apple.dock" && bundleID != Bundle.main.bundleIdentifier
    }

    @discardableResult func add(url: URL) -> ManagedApp? {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
              Self.canManage(id), entry(for: id) == nil else { return nil }
        let app = ManagedApp(bundleID: id, name: FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: ""), path: url.path)
        apps.append(app)
        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return app
    }

    /// Apps the user has pinned keep their Dock icon even when they aren't running.
    static func isPinnedInDock(_ bundleID: String) -> Bool {
        let tiles = UserDefaults(suiteName: "com.apple.dock")?.array(forKey: "persistent-apps") as? [[String: Any]] ?? []
        return tiles.contains { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String == bundleID }
    }
}
