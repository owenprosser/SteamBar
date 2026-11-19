import Foundation
import Testing
@testable import SteamBarCore

private let library = [
    Game(appID: 1, name: "Hades II", lastPlayed: Date(timeIntervalSince1970: 300), iconURL: nil,
         playtimeTotal: 600, install: InstallState(installed: true)),
    Game(appID: 2, name: "Pokémon Shuffle", lastPlayed: Date(timeIntervalSince1970: 100), iconURL: nil,
         playtimeTotal: 30, install: .notInstalled),
    Game(appID: 3, name: "Balatro", lastPlayed: nil, iconURL: nil, playtimeTotal: 0, install: nil),
    Game(appID: 4, name: "Dota 2", lastPlayed: Date(timeIntervalSince1970: 200), iconURL: nil,
         playtimeTotal: 600, install: InstallState(installed: true)),
]

@MainActor
struct BrowserModelTests {
    @Test func defaultsToAllMostRecentFirst() {
        #expect(BrowserModel().visibleGames(in: library).map(\.appID) == [1, 4, 2, 3])
    }

    @Test func searchIgnoresCaseAndDiacritics() {
        let model = BrowserModel()
        model.searchText = "  pokemon "
        #expect(model.visibleGames(in: library).map(\.appID) == [2])
    }

    @Test func installedFilterNeedsKnownInstall() {
        let model = BrowserModel()
        model.filter = .installed
        #expect(model.visibleGames(in: library).map(\.appID) == [1, 4])
    }

    @Test func sortsByNameAndPlaytime() {
        let model = BrowserModel()
        model.sort = .name
        #expect(model.visibleGames(in: library).map(\.name) == ["Balatro", "Dota 2", "Hades II", "Pokémon Shuffle"])
        model.sort = .playtime
        #expect(model.visibleGames(in: library).map(\.appID) == [4, 1, 2, 3]) // 600 tie → by name
    }
}
