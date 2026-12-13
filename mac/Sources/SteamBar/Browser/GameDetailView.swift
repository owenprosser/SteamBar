import AppKit
import SteamBarCore
import SwiftUI

/// The selected game: artwork, Play / Install on PC, stats, achievements and store info.
/// Every section keeps its final size while loading, so nothing shifts as details arrive.
struct GameDetailView: View {
    let model: AppModel
    let game: Game
    @State private var details: GameDetails?
    @AppStorage(DefaultsKey.artworkStyle) private var artworkStyle = ArtworkStyle.default
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsStore = false
    @Environment(\.openURL) private var openURL

    init(model: AppModel, game: Game) {
        self.model = model
        self.game = game
        // A game shown before this session appears at once, without the skeleton.
        _details = State(initialValue: model.cachedDetails(for: game))
    }

    var body: some View {
        ZStack {
            gameDetails
            if showsStore {
                // Slides in from the trailing edge and leaves the same way.
                StoreWebView(url: storeURL, onSwipeBack: closeStore)
                    .background(.background)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                .zIndex(1)
            }
        }
        .focusedSceneValue(\.storePageBack, showsStore ? closeStore : nil)
        .toolbar {
            if showsStore {
                ToolbarItem(placement: .navigation) {
                    Button(action: closeStore) {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    // Escape here; ⌘[ is Go › Back in the menu bar.
                    .keyboardShortcut(.cancelAction)
                    .help("Back to \(game.name) (⌘[)")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        openURL(storeURL)
                    } label: {
                        Label("Open in Browser", systemImage: "safari")
                    }
                    .help("Open in Browser")
                }
            }
        }
    }

    private var storeURL: URL { SteamStore.storePageURL(appID: game.appID) }

    /// Slides the store page back out to the trailing edge it came from.
    private func closeStore() {
        withAnimation(pageAnimation) { showsStore = false }
    }

    /// Critically damped, no bounce: the page arrives because of a click, not a flick.
    private var pageAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)
    }

    private var gameDetails: some View {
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
        // Reloads when the artwork style changes in Settings, too.
        .task(id: "\(game.appID)/\(artworkStyle.rawValue)") {
            // Debounce so arrowing through the list doesn't fire a load per row.
            try? await Task.sleep(for: .milliseconds(250))
            // A game shown before is already on screen; this brings it up to date, then keeps
            // checking for new unlocks while the page is open, as they come in during play.
            while !Task.isCancelled {
                let loaded = await model.details(for: game)
                guard !Task.isCancelled else { return }
                withAnimation(details == nil && !reduceMotion ? .easeOut(duration: 0.2) : nil) {
                    details = loaded
                }
                try? await Task.sleep(for: Self.recheckInterval)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            artwork
            Text(game.name).textStyle(.title)
            HStack {
                Group {
                    if game.install?.installed == false {
                        Button("Install on PC") { Task { await model.install(game) } }
                    } else {
                        Button("Play") { Task { await model.launch(game) } }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isBusy || !model.isPCConfigured)
                Button("Store Page") {
                    withAnimation(pageAnimation) { showsStore = true }
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            if model.isPCConfigured {
                Text(model.status).textStyle(.detail)
            } else {
                HStack {
                    Text("Set up your PC to play from here.").textStyle(.detail)
                    SettingsLink { Text("Open Settings") }
                }
            }
        }
    }

    /// Fixed frame in the chosen artwork's shape: a grey fill until the artwork arrives, a symbol if
    /// the game has none.
    private var artwork: some View {
        Rectangle()
            .fill(.quaternary)
            .aspectRatio(artworkStyle.aspectRatio, contentMode: .fit)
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
            .clipShape(.rect(cornerRadius: 10, style: .continuous))
    }

    /// Includes the byte count so refreshed artwork after the cache expires isn't masked by the old image.
    private var artworkKey: String {
        "artwork-\(game.appID)-\(details?.artworkStyle.rawValue ?? "")-\(details?.artwork?.count ?? 0)"
    }

    /// One row of evenly spaced columns with no heading, like the strip under an app's header in the
    /// Mac App Store: a small label, the value, and the unit or detail underneath, all in greys.
    private var stats: some View {
        HStack(alignment: .top, spacing: 0) {
            stat("Total playtime", GameFormat.playtimeStat(minutes: game.playtimeTotal))
            stat("Last two weeks", GameFormat.playtimeStat(minutes: game.playtimeRecent))
            stat("Last played", GameFormat.lastPlayedStat(game.lastPlayed))
            stat("On the PC", GameFormat.installStat(game.install))
        }
    }

    private func stat(_ label: String, _ text: StatText) -> some View {
        VStack(spacing: 4) {
            Text(label).textStyle(.statLabel)
            Text(text.value)
                .textStyle(.statValue)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            // Always three lines, so the columns line up.
            Text(text.detail.isEmpty ? " " : text.detail).textStyle(.statDetail)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var about: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                switch details?.store {
                case nil:
                    storeContent(Self.placeholderStore)
                        .redacted(reason: .placeholder)
                case .success(let store?):
                    storeContent(store)
                case .success(nil):
                    Text("No store page for this game.").textStyle(.detail)
                case .failure:
                    Text("Couldn't load store info.").textStyle(.detail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        } label: {
            Text("About").textStyle(.sectionTitle)
        }
    }

    @ViewBuilder private func storeContent(_ store: StoreDetails) -> some View {
        if !store.shortDescription.isEmpty {
            Text(store.shortDescription).textStyle(.body)
        }
        // Two columns of label-over-value, like the Information section in the Mac App Store.
        let fields = [
            ("Developer", store.developers.joined(separator: ", ")),
            ("Publisher", store.publishers.joined(separator: ", ")),
            ("Released", store.releaseDate ?? ""),
            ("Genres", store.genres.joined(separator: ", ")),
        ].filter { !$0.1.isEmpty }
        LazyVGrid(
            columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)],
            alignment: .leading, spacing: 20
        ) {
            ForEach(fields, id: \.0) { label, value in
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).textStyle(.infoLabel)
                    Text(value).textStyle(.body)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 8)
    }

    /// Matches how long unlocks are cached, so each recheck asks Steam once.
    private static let recheckInterval: Duration = .seconds(GameDetailsLoader.playerMaxAge)

    /// Shape of a typical store entry, drawn redacted while the real one loads.
    private static let placeholderStore = StoreDetails(
        shortDescription: "A short description of the game from its Steam store page, usually a sentence or two long.",
        developers: ["Developer"], publishers: ["Publisher"], releaseDate: "1 Jan, 2025",
        genres: ["Action", "Adventure"])
}
