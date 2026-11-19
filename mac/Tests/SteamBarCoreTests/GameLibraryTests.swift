import Foundation
import Testing
@testable import SteamBarCore

private func game(_ id: Int, _ name: String, played: TimeInterval?, icon: String? = nil) -> Game {
    Game(appID: id, name: name, lastPlayed: played.map(Date.init(timeIntervalSince1970:)),
         iconURL: icon.flatMap(URL.init(string:)))
}

private let installed = InstallState(installed: true)

struct GameMergerTests {
    @Test func recentSortsFiltersAndCaps() {
        let library = (1...12).map { game($0, "G\($0)", played: TimeInterval($0 * 100)) } + [game(99, "Never", played: nil)]
        let recent = GameMerger.recent(from: library)
        #expect(recent.count == 10)
        #expect(recent.first?.appID == 12)
        #expect(recent.last?.appID == 3)
        #expect(!recent.contains { $0.appID == 99 })
    }

    @Test func agentWinsNameAndInstallKeepsWebIconTakesLatestPlay() {
        let web = [game(1, "Web Name", played: 500, icon: "https://cdn/1.jpg"), game(2, "Only Web", played: 100)]
        var agentGame = game(1, "Agent Name", played: 300)
        agentGame.install = installed
        var agentOnly = game(3, "Only Agent", played: 200)
        agentOnly.install = installed

        let library = GameMerger.library(agent: [agentGame, agentOnly], web: web, previous: [])

        var expected1 = game(1, "Agent Name", played: 500, icon: "https://cdn/1.jpg")
        expected1.install = installed
        var expected2 = game(2, "Only Web", played: 100)
        expected2.install = .notInstalled
        #expect(library == [expected1, agentOnly, expected2])
    }

    @Test func dropsAgentOnlyGamesNeverPlayed() {
        let tool = game(228980, "Steamworks Common Redistributables", played: nil)
        #expect(GameMerger.library(agent: [tool], web: [], previous: []).isEmpty)
    }

    @Test func keepsNeverPlayedWebGamesLastByName() {
        let web = [game(1, "Zed", played: nil), game(2, "Alpha", played: nil), game(3, "Played", played: 10)]
        #expect(GameMerger.library(agent: nil, web: web, previous: []).map(\.name) == ["Played", "Alpha", "Zed"])
    }

    @Test func offlineAgentKeepsPreviousInstallState() {
        var previous = game(1, "A", played: 10)
        previous.install = InstallState(installed: true, sizeOnDisk: 5)

        let library = GameMerger.library(agent: nil, web: [game(1, "A", played: 20)], previous: [previous])

        #expect(library.first?.install == InstallState(installed: true, sizeOnDisk: 5))
        #expect(library.first?.lastPlayed == Date(timeIntervalSince1970: 20))
    }

    @Test func missingWebListFallsBackToPrevious() {
        let previous = [game(1, "Owned", played: nil)]
        #expect(GameMerger.library(agent: [], web: nil, previous: previous).map(\.appID) == [1])
    }

    @Test func tiesSortByName() {
        let library = GameMerger.library(agent: nil, web: [game(1, "B", played: 1), game(2, "A", played: 1)], previous: [])
        #expect(library.map(\.name) == ["A", "B"])
    }

    @Test func nothingGivesNothing() {
        #expect(GameMerger.library(agent: nil, web: nil, previous: []).isEmpty)
    }
}

struct GameCacheTests {
    @Test func roundTrips() throws {
        let cache = GameCache(fileURL: makeTemporaryDirectory().appending(path: "games.json"))
        let games = [game(1, "A", played: 100, icon: "https://cdn/1.jpg")]
        try cache.save(games)
        #expect(cache.load() == games)
    }

    @Test func decodesCacheWrittenBeforePlaytimeAndInstallState() throws {
        let file = makeTemporaryDirectory().appending(path: "games.json")
        try Data(#"[{"appID":1,"name":"A","lastPlayed":700000000}]"#.utf8).write(to: file)

        let games = GameCache(fileURL: file).load()

        #expect(games == [Game(appID: 1, name: "A", lastPlayed: Date(timeIntervalSinceReferenceDate: 700000000),
                               iconURL: nil)])
    }

    @Test func missingFileLoadsEmpty() {
        #expect(GameCache(fileURL: makeTemporaryDirectory().appending(path: "none.json")).load().isEmpty)
    }

    @Test func createsParentDirectory() throws {
        let cache = GameCache(fileURL: makeTemporaryDirectory().appending(path: "nested/games.json"))
        try cache.save([game(1, "A", played: 1)])
        #expect(cache.load().count == 1)
    }
}
