import AppKit
import SteamBarCore
import SwiftUI

/// The selected game: artwork, Play / Install on PC, stats, achievements and store info.
/// Every section keeps its final size while loading, so nothing shifts as details arrive.
struct GameDetailView: View {
    let model: AppModel
    let game: Game
    @State private var details: GameDetails?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel, game: Game) {
        self.model = model
        self.game = game
        // A game shown before this session appears at once, without the skeleton.
        _details = State(initialValue: model.cachedDetails(for: game))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                stats
                AchievementsSection(model: model, appID: game.appID, result: details?.achievements)
                about
            }
            .padding()
        }
        .navigationTitle(game.name)
        .task(id: game.appID) {
            guard details == nil else { return }
            // Debounce so arrowing through the list doesn't fire a load per row.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let loaded = await model.details(for: game)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                details = loaded
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            artwork
            Text(game.name).font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 6) {
                Group {
                    if game.install?.installed == false {
                        Button("Install on PC") { Task { await model.install(game) } }
                    } else {
                        Button("Play") { Task { await model.launch(game) } }
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.isBusy)
                Text(model.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Fixed 3:1 frame: a grey fill until the artwork arrives, a symbol if the game has none.
    private var artwork: some View {
        Rectangle()
            .fill(.quaternary)
            .aspectRatio(3, contentMode: .fit)
            .overlay {
                if let image = ImageCache.image(details?.artwork, key: artworkKey) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else if details != nil {
                    Image(systemName: "gamecontroller")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    /// Includes the byte count so refreshed artwork after the cache expires isn't masked by the old image.
    private var artworkKey: String {
        "artwork-\(game.appID)-\(details?.artwork?.count ?? 0)"
    }

    private var stats: some View {
        GroupBox("Stats") {
            HStack(alignment: .top, spacing: 24) {
                VStack {
                    LabeledContent("Total playtime", value: GameFormat.playtime(minutes: game.playtimeTotal) ?? "—")
                    LabeledContent("Last two weeks", value: GameFormat.recentPlaytime(minutes: game.playtimeRecent) ?? "—")
                    LabeledContent("Last played", value: GameFormat.lastPlayed(game.lastPlayed))
                }
                VStack {
                    LabeledContent("On the PC", value: GameFormat.installState(game.install))
                }
            }
            .padding(4)
        }
    }

    private var about: some View {
        GroupBox("About") {
            VStack(alignment: .leading, spacing: 8) {
                switch details?.store {
                case nil:
                    storeContent(Self.placeholderStore)
                        .redacted(reason: .placeholder)
                case .success(let store?):
                    storeContent(store)
                case .success(nil):
                    EmptyView()
                case .failure:
                    Text("Couldn't load store info.").foregroundStyle(.secondary)
                }
                Link("View in Steam Store", destination: SteamStore.storePageURL(appID: game.appID))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    @ViewBuilder private func storeContent(_ store: StoreDetails) -> some View {
        if !store.shortDescription.isEmpty { Text(store.shortDescription) }
        if !store.developers.isEmpty {
            LabeledContent("Developer", value: store.developers.joined(separator: ", "))
        }
        if !store.publishers.isEmpty {
            LabeledContent("Publisher", value: store.publishers.joined(separator: ", "))
        }
        if let date = store.releaseDate { LabeledContent("Released", value: date) }
        if !store.genres.isEmpty { LabeledContent("Genres", value: store.genres.joined(separator: ", ")) }
    }

    /// Shape of a typical store entry, drawn redacted while the real one loads.
    private static let placeholderStore = StoreDetails(
        shortDescription: "A short description of the game from its Steam store page, usually a sentence or two long.",
        developers: ["Developer"], publishers: ["Publisher"], releaseDate: "1 Jan, 2025",
        genres: ["Action", "Adventure"])
}
