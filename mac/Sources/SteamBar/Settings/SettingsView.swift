import SteamBarCore
import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        TabView {
            PCSettingsTab(model: model)
                .tabItem { Label("PC", systemImage: "desktopcomputer") }
            SteamSettingsTab(model: model)
                .tabItem { Label("Steam", systemImage: "gamecontroller") }
            DisplaySettingsTab()
                .tabItem { Label("Display", systemImage: "display") }
            DevicesSettingsTab()
                .tabItem { Label("Devices", systemImage: "keyboard") }
            BrowserSettingsTab(model: model)
                .tabItem { Label("Browser", systemImage: "photo") }
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .frame(width: 480, height: 420)
    }
}
