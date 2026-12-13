import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var updater: Updater
    @State private var launchAtLogin = LaunchAtLogin()

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin.isOn },
                    set: { launchAtLogin.set($0) }))
            } footer: {
                if let footnote = launchAtLogin.footnote { Text(footnote) }
            }
            Section {
                Toggle("Check for updates automatically", isOn: $updater.automaticallyChecks)
                LabeledContent("Version", value: Updater.version == "0.0.0" ? "Development build" : Updater.version)
                Button("Check for Updates…") { updater.checkForUpdates() }
            } footer: {
                Text("Updates come from SteamBar's GitHub releases.")
            }
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin.refresh() }
    }
}
