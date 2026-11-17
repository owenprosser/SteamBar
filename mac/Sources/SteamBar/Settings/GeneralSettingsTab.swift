import SwiftUI

struct GeneralSettingsTab: View {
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
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin.refresh() }
    }
}
