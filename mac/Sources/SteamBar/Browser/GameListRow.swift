import AppKit
import SteamBarCore
import SwiftUI

/// One game in the browser's list: icon, name, install state and playtime.
struct GameListRow: View {
    let game: Game
    let icon: Data?

    var body: some View {
        HStack {
            Group {
                if let icon, let image = NSImage(data: icon) {
                    Image(nsImage: image).resizable()
                } else {
                    Image(systemName: "gamecontroller").foregroundStyle(.secondary)
                }
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading) {
                Text(game.name).lineLimit(1)
                Text(GameFormat.subtitle(for: game))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
