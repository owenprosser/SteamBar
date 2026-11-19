import AppKit
import SteamBarCore
import SwiftUI

/// The menu bar menu: recent games, status, desk and app actions.
struct MenuContent: View {
    let model: AppModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.menuGames.isEmpty {
            Button("No games — check Settings") {}
                .disabled(true)
        }
        ForEach(model.menuGames) { game in
            Button {
                Task { await model.launch(game) }
            } label: {
                if let image = menuIcon(model.icons[game.appID]) {
                    Label { Text(game.name) } icon: { Image(nsImage: image) }
                } else {
                    Label(game.name, systemImage: "gamecontroller")
                }
            }
            // Menus show only the title unless the label style asks for the icon.
            .labelStyle(.titleAndIcon)
            .disabled(model.isBusy)
        }

        Divider()
        Text(model.status)
        Button("Switch Desk to PC") {
            Task { await model.switchDeskToPC() }
        }
        .disabled(model.isBusy)
        Button("Refresh") {
            Task { await model.refresh() }
        }
        .keyboardShortcut("r")

        Divider()
        Button("Browse Games") {
            NSApp.activate()
            openWindow(id: "browser")
        }
        .keyboardShortcut("b")
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Quit SteamBar") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Icon bytes scaled to menu size.
    private func menuIcon(_ data: Data?) -> NSImage? {
        guard let data, let image = NSImage(data: data) else { return nil }
        image.size = NSSize(width: 16, height: 16)
        return image
    }
}
