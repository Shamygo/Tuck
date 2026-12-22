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

    @Published var apps: [ManagedApp] = [] { didSet { save(); if apps.map(\.bundleID) != oldValue.map(\.bundleID) { SmartCloseSync.shared.schedule() } } }
    @Published var autoRelaunch: Bool { didSet { defaults.set(autoRelaunch, forKey: "autoRelaunch") } }

    private init() {
        defaults.register(defaults: ["autoRelaunch": true])
        autoRelaunch = defaults.bool(forKey: "autoRelaunch")
        if let data = defaults.data(forKey: "apps"),
           let saved = try? JSONDecoder().decode([ManagedApp].self, from: data) { apps = saved }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(apps) { defaults.set(data, forKey: "apps") }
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
