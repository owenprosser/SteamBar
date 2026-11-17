import SteamBarCore
import SwiftUI

struct SteamSettingsTab: View {
    let model: AppModel
    @AppStorage(DefaultsKey.steamID) private var steamID = ""
    @Environment(\.openURL) private var openURL
    @State private var apiKey = ""
    @State private var testing = false
    @State private var testResult: String?

    var body: some View {
        Form {
            Section {
                SecureField("Web API key", text: $apiKey)
                    .onChange(of: apiKey) { _, newValue in model.setSecret(newValue, for: .steamAPIKey) }
                TextField("SteamID64", text: $steamID, prompt: Text("76561198…"))
                HStack {
                    Button("Get API Key…") { openURL(URL(string: "https://steamcommunity.com/dev/apikey")!) }
                    Button("Find My SteamID…") { openURL(URL(string: "https://store.steampowered.com/account/")!) }
                }
            } footer: {
                Text("For the API key, any domain name works (e.g. localhost). Your SteamID64 is shown on your Steam account page.")
            }

            Section {
                HStack {
                    Button("Test") {
                        Task {
                            testing = true
                            testResult = await model.testSteam()
                            testing = false
                        }
                    }
                    .disabled(apiKey.isEmpty || steamID.isEmpty || testing)
                    if testing { ProgressView().controlSize(.small) }
                    if let testResult { Text(testResult).foregroundStyle(.secondary) }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { apiKey = model.secret(.steamAPIKey) }
    }
}
