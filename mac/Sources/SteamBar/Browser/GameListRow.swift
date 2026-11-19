import AppKit
import SteamBarCore
import SwiftUI

/// One game in the browser's sidebar: a stock sidebar label, icon and name on one line, with the
/// icon sized to the user's sidebar icon size (System Settings › Appearance).
struct GameListRow: View {
    let game: Game
    let icon: Data?
    @Environment(\.sidebarRowSize) private var rowSize

    var body: some View {
        Label {
            Text(game.name)
        } icon: {
            if let icon, let image = NSImage(data: icon) {
                Image(nsImage: image)
                    .resizable()
                    .iconFrame(iconSize)
            } else {
                Image(systemName: "gamecontroller")
            }
        }
    }

    private var iconSize: CGFloat {
        switch rowSize {
        case .small: 16
        case .large: 24
        default: 20
        }
    }
}
