import AppKit
import SwiftUI

@main
struct SteamBarApp: App {
    var body: some Scene {
        MenuBarExtra("SteamBar", systemImage: "gamecontroller.fill") {
            Button("Quit SteamBar") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)
    }
}
