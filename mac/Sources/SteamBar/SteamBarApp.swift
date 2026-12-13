import SteamBarCore
import SwiftUI

@main
struct SteamBarApp: App {
    @State private var model: AppModel
    @State private var updater = Updater()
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
            MenuContent(model: model, updater: updater)
        }
        .menuBarExtraStyle(.menu)

        Window("Games", id: "browser") {
            GameBrowserView(model: model)
        }
        .defaultSize(width: 980, height: 640)
        .commands { GoCommands() }
        .openOnlyOnRequest()

        Settings {
            SettingsView(model: model, updater: updater)
        }
    }
}

private extension Scene {
    /// Keeps the Games window from opening at launch or being restored (macOS 15+).
    func openOnlyOnRequest() -> some Scene {
        if #available(macOS 15, *) {
            return self.defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled)
        } else {
            return self
        }
    }
}
