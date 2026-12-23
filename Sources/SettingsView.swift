import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var manager = AppManager.shared
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            if !manager.trusted {
                Section {
                    LabeledContent {
                        Button("Open Settings…") { manager.openTrustSettings() }
                    } label: {
                        Label("Tuck needs Accessibility access", systemImage: "exclamationmark.triangle.fill")
                        Text("Without it, Tuck can't tell when you click a red button. If Tuck isn't in the list, drag it in from Finder.")
                    }
                }
            }
            Section {
                if store.apps.isEmpty { Text("No apps yet. Add one to get started.").foregroundStyle(.secondary) }
                ForEach($store.apps) { $app in AppRow(app: $app) }
                Menu("Add App") {
                    ForEach(candidates, id: \.processIdentifier) { running in
                        Button(running.localizedName ?? "App") { if let url = running.bundleURL { add(url) } }
                    }
                    Divider()
                    Button("Choose from Applications…", action: choose)
                }.fixedSize()
            } header: { Text("Whitelisted apps") } footer: {
                Text("Clicking the red button hides these apps and keeps them running. Hold Option while clicking to really close the window. While an app has no Dock icon, it also has no menu bar at the top of the screen and isn't in Command-Tab. SmartClose ignores every app in this list.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle(isOn: $store.autoRelaunch) {
                    Text("Remove the Dock icon when apps open normally")
                    Text("macOS only allows this at launch, so Tuck quits and reopens the app right after you open it. If you opened it with a file or link, you'll need to open that again.")
                }
                Toggle("Open Tuck at login", isOn: Binding(get: { opensAtLogin }, set: setLogin))
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 540)
    }

    private var candidates: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && Store.canManage($0.bundleIdentifier) && store.entry(for: $0.bundleIdentifier) == nil
        }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }

    private func add(_ url: URL) {
        guard let entry = store.add(url: url) else { return }
        manager.refresh()
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: entry.bundleID)
            .first(where: { $0.activationPolicy == .regular }) { confirmRelaunch(running, entry) }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach(add) }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// Never quits an app that was already open without asking first.
func confirmRelaunch(_ app: NSRunningApplication, _ entry: ManagedApp) {
    let alert = NSAlert()
    alert.messageText = "Relaunch \(entry.name) now?"
    alert.informativeText = "Its Dock icon can only be removed when it starts. Tuck will ask \(entry.name) to quit, then open it again. Save your work first."
    alert.addButton(withTitle: "Relaunch")
    alert.addButton(withTitle: "Later")
    NSApp.activate()
    if alert.runModal() == .alertFirstButtonReturn { AppManager.shared.relaunchWithoutDockIcon(app, entry) }
}

struct AppRow: View {
    @Binding var app: ManagedApp
    @ObservedObject var manager = AppManager.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                if let note { Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer()
            Toggle("No Dock icon", isOn: $app.hideFromDock).toggleStyle(.checkbox)
            Button {
                let id = app.bundleID
                DispatchQueue.main.async { Store.shared.apps.removeAll { $0.bundleID == id }; manager.refresh() }
            } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).help("Remove from whitelist").accessibilityLabel("Remove \(app.name)")
        }
    }

    private var note: String? {
        if let status = manager.status[app.bundleID] { return status }
        if app.hideFromDock && Store.isPinnedInDock(app.bundleID) {
            return "Pinned to the Dock. Right-click its icon, then Options > Remove from Dock."
        }
        if app.hideFromDock && Store.shared.keepsDockIcon(app.bundleID) {
            return "This app always puts its Dock icon back. Only its windows will hide."
        }
        return nil
    }
}
