import AppKit
import SteamBarCore
import SwiftUI

struct PCSettingsTab: View {
    let model: AppModel
    @AppStorage(DefaultsKey.agentHost) private var host = ""
    @AppStorage(DefaultsKey.agentPort) private var port = AppSettings.defaultPort
    @AppStorage(DefaultsKey.macAddress) private var macAddress = ""
    @State private var token = ""
    @State private var editingMAC = false
    @State private var confirmingNewToken = false
    @State private var connecting = false
    @State private var connectionResult: String?

    var body: some View {
        Form {
            Section("Agent") {
                TextField("Host", text: $host, prompt: Text("192.168.1.20 or gaming-pc.local"))
                TextField("Port", value: $port, format: .number.grouping(.never))
            }

            Section {
                LabeledContent("Token") {
                    Text(token.isEmpty ? "Not generated" : token)
                        .font(.body.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                HStack {
                    Button("Generate") {
                        if token.isEmpty { generateToken() } else { confirmingNewToken = true }
                    }
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(token, forType: .string)
                    }
                    .disabled(token.isEmpty)
                }
            } header: {
                Text("Agent token")
            } footer: {
                Text("Paste this token into the SteamBar agent's config on the PC.")
            }

            Section {
                HStack {
                    Button("Copy Config") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(agentConfig, forType: .string)
                    }
                    Button("Save Config…", action: saveAgentConfig)
                }
                .disabled(token.isEmpty)
            } header: {
                Text("Agent config")
            } footer: {
                Text("The complete config.json for the PC agent, with this token and your Display and Devices settings. On the PC: tray › Open Config, replace its contents with this, save, then tray › Reload Config.")
            }

            Section {
                if editingMAC {
                    TextField("MAC address", text: $macAddress, prompt: Text("AA:BB:CC:DD:EE:FF"))
                } else {
                    LabeledContent("MAC address", value: macAddress.isEmpty ? "Not detected" : macAddress)
                }
                Toggle("Edit manually", isOn: $editingMAC)
            } header: {
                Text("Wake-on-LAN")
            } footer: {
                Text("Detected when you connect while the PC is on.")
            }

            Section {
                HStack {
                    Button("Connect") {
                        Task {
                            connecting = true
                            connectionResult = await model.connect()
                            connecting = false
                        }
                    }
                    .disabled(host.isEmpty || token.isEmpty || connecting)
                    if connecting { ProgressView().controlSize(.small) }
                    if let connectionResult { Text(connectionResult).foregroundStyle(.secondary) }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { token = model.secret(.agentToken) }
        .confirmationDialog("Replace the agent token?", isPresented: $confirmingNewToken) {
            Button("Replace Token", role: .destructive) { generateToken() }
        } message: {
            Text("The PC agent will reject SteamBar until you paste the new token into its config.")
        }
    }

    private var agentConfig: String {
        AgentConfigFile.json(settings: .load(from: .standard), token: token)
    }

    private func saveAgentConfig() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "config.json"
        panel.allowedContentTypes = [.json]
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(agentConfig.utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    private func generateToken() {
        token = AgentToken.generate()
        model.setSecret(token, for: .agentToken)
    }
}
