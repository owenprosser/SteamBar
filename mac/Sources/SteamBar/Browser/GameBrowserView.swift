import AppKit
import SteamBarCore
import SwiftUI

/// The Games window: the library on the left, the selected game on the right.
struct GameBrowserView: View {
    let model: AppModel
    @State private var browser = BrowserModel()

    var body: some View {
        @Bindable var browser = browser
        let games = browser.visibleGames(in: model.games)
        NavigationSplitView {
            List(games, selection: $browser.selection) { game in
                GameListRow(game: game, icon: model.icons[game.appID])
                    .task { await model.loadIcon(for: game) }
            }
            .overlay {
                if model.games.isEmpty {
                    ContentUnavailableView("No games — check Settings", systemImage: "gamecontroller")
                } else if games.isEmpty {
                    ContentUnavailableView("No Matches", systemImage: "magnifyingglass")
                }
            }
            .searchable(text: $browser.searchText, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 220, ideal: 280)
            .toolbar {
                ToolbarItem {
                    // One filter button, as in Mail, so the sidebar toolbar has room and nothing overflows.
                    Menu {
                        Picker("Show", selection: $browser.filter) {
                            ForEach(BrowserModel.Filter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.inline)
                        Picker("Sort By", selection: $browser.sort) {
                            ForEach(BrowserModel.Sort.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label("Filter and Sort", systemImage: browser.filter == .all
                            ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .help("Show and sort games")
                }
            }
        } detail: {
            if let game = model.games.first(where: { $0.appID == browser.selection }) {
                GameDetailView(model: model, game: game)
                    .id(game.appID)
            } else {
                ContentUnavailableView("Select a Game", systemImage: "gamecontroller")
            }
        }
        .frame(minWidth: 760, minHeight: 480)
        .onAppear {
            // A menu bar app has no Dock icon; show one while this window is open so it can be found.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
            if browser.selection == nil { browser.selection = games.first?.appID }
        }
        .onChange(of: games.first?.appID) { _, first in
            if browser.selection == nil { browser.selection = first }
        }
        .onDisappear { NSApp.setActivationPolicy(.accessory) }
    }
}
