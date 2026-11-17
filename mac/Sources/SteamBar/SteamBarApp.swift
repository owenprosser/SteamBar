import SteamBarCore
import SwiftUI

@main
struct SteamBarApp: App {
    @State private var model: AppModel
    private let refreshScheduler: RefreshScheduler

    init() {
        let model = AppModel(environment: .live())
        _model = State(initialValue: model)
        Task { await model.refresh() }
        refreshScheduler = RefreshScheduler(model: model)
        refreshScheduler.start()
    }

    var body: some Scene {
        MenuBarExtra("SteamBar", systemImage: "gamecontroller.fill") {
            MenuContent(model: model)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(model: model)
        }
    }
}
