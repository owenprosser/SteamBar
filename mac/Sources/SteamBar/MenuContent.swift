import AppKit
import SteamBarCore
import SwiftUI

/// The menu bar menu: recent games, status, desk and app actions.
struct MenuContent: View {
    let model: AppModel
    let updater: Updater
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let version = updater.pendingVersion {
            Button("Update to \(version)…") { updater.checkForUpdates() }
            Divider()
        }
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

        Divider()
        Button("Browse Games") {
            NSApp.activate()
            openWindow(id: "browser")
            // SwiftUI names the window "browser-AppWindow-<n>".
            Task { await bringToFront(windowIDPrefix: "browser") }
        }
        .keyboardShortcut("b")
        Button("Settings…") {
            NSApp.activate()
            openSettings()
            Task { await bringToFront(windowIDPrefix: "com_apple_SwiftUI_Settings_window") }
        }
        .keyboardShortcut(",")
        Button("Check for Updates…") { updater.checkForUpdates() }
        Button("Quit SteamBar") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// A menu bar app isn't always activated when it opens a window, so the window can appear behind
    /// other apps' windows. Waits briefly for it to be on screen, then orders it to the front.
    private func bringToFront(windowIDPrefix prefix: String) async {
        for _ in 0..<10 {
            if let window = NSApp.windows.first(where: {
                $0.isVisible && ($0.identifier?.rawValue.hasPrefix(prefix) ?? false)
            }) {
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Icon bytes scaled to menu size.
    private func menuIcon(_ data: Data?) -> NSImage? {
        guard let data, let image = NSImage(data: data) else { return nil }
        image.size = NSSize(width: 16, height: 16)
        return image
    }
}
