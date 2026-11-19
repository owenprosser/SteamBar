import AppKit
import SteamBarCore
import SwiftUI

/// The selected game: artwork, Play / Install on PC, stats, achievements and store info.
struct GameDetailView: View {
    let model: AppModel
    let game: Game
    @State private var details: GameDetails?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                GroupBox("Stats") {
                    VStack {
                        LabeledContent("Total playtime", value: GameFormat.playtime(minutes: game.playtimeTotal) ?? "—")
                        LabeledContent("Last two weeks", value: GameFormat.recentPlaytime(minutes: game.playtimeRecent) ?? "—")
                        LabeledContent("Last played", value: GameFormat.lastPlayed(game.lastPlayed))
                        LabeledContent("On the PC", value: GameFormat.installState(game.install))
                    }
                    .padding(4)
                }
                AchievementsSection(model: model, appID: game.appID, result: details?.achievements)
                about
            }
            .padding()
        }
        .navigationTitle(game.name)
        .task(id: game.appID) {
            details = nil
            // Debounce so arrowing through the list doesn't fire a load per row.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let loaded = await model.details(for: game)
            guard !Task.isCancelled else { return }
            details = loaded
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let artwork = details?.artwork, let image = NSImage(data: artwork) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
            }
            Text(game.name).font(.largeTitle)
            HStack {
                if game.install?.installed == false {
                    Button("Install on PC") { Task { await model.install(game) } }
                } else {
                    Button("Play") { Task { await model.launch(game) } }
                }
                Text(model.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(model.isBusy)
        }
    }

    @ViewBuilder private var about: some View {
        GroupBox("About") {
            VStack(alignment: .leading, spacing: 8) {
                switch details?.store {
                case nil:
                    ProgressView().frame(maxWidth: .infinity)
                case .success(let store?):
                    if !store.shortDescription.isEmpty { Text(store.shortDescription) }
                    if !store.developers.isEmpty {
                        LabeledContent("Developer", value: store.developers.joined(separator: ", "))
                    }
                    if !store.publishers.isEmpty {
                        LabeledContent("Publisher", value: store.publishers.joined(separator: ", "))
                    }
                    if let date = store.releaseDate { LabeledContent("Released", value: date) }
                    if !store.genres.isEmpty { LabeledContent("Genres", value: store.genres.joined(separator: ", ")) }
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
}
