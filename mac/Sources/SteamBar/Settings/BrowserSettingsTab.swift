import SteamBarCore
import SwiftUI

/// The game browser's artwork style. Like System Settings › Appearance, the choice is made by
/// clicking a preview: each style is shown for an example game, chosen in a search field below.
struct BrowserSettingsTab: View {
    let model: AppModel
    @AppStorage(DefaultsKey.artworkStyle) private var style = ArtworkStyle.default
    @State private var example: Game?
    /// Keyed by game and style, so a tile never shows (or caches) another game's image while the
    /// newly chosen game's images are still loading.
    @State private var previews: [PreviewKey: Data] = [:]
    @State private var loading = false

    var body: some View {
        Form {
            Section("Game Artwork") {
                // The setting first; the tiles never move while you search.
                if let example {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(ArtworkStyle.allCases) { preview($0, of: example) }
                    }
                }
                LabeledContent("Preview with") {
                    GameSearchField(model: model, selection: example) { example = $0 }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { if example == nil { example = model.games.first } }
        .task(id: example?.appID) {
            guard let example else { return }
            loading = true
            for style in ArtworkStyle.allCases {
                previews[PreviewKey(appID: example.appID, style: style)] = await model.artwork(for: example, style: style)
            }
            loading = false
        }
    }

    /// One style's image for the example game, in that style's shape; outlined when it's the chosen one.
    private func preview(_ option: ArtworkStyle, of game: Game) -> some View {
        Button {
            style = option
        } label: {
            VStack(spacing: 6) {
                Rectangle()
                    .fill(.quaternary)
                    .aspectRatio(option.aspectRatio, contentMode: .fit)
                    .overlay {
                        if let image = ImageCache.image(
                            previews[PreviewKey(appID: game.appID, style: option)],
                            key: "preview-\(game.appID)-\(option.rawValue)") {
                            Image(nsImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else if loading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "gamecontroller").foregroundStyle(.tertiary)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 6, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(style == option ? Color.accentColor : .clear, lineWidth: 2)
                    }
                Text(option.title).font(.caption)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.title) for \(game.name)")
        .accessibilityAddTraits(style == option ? .isSelected : [])
    }
}

private struct PreviewKey: Hashable {
    let appID: Int
    let style: ArtworkStyle
}
