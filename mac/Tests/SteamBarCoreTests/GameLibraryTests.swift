import Foundation
import Testing
@testable import SteamBarCore

private func game(_ id: Int, _ name: String, played: TimeInterval?, icon: String? = nil) -> Game {
    Game(appID: id, name: name, lastPlayed: played.map(Date.init(timeIntervalSince1970:)),
         iconURL: icon.flatMap(URL.init(string:)))
}

struct GameMergerTests {
    @Test func webOnlySortsFiltersAndCaps() {
        let web = (1...12).map { game($0, "G\($0)", played: TimeInterval($0 * 100)) } + [game(99, "Never", played: nil)]
        let merged = GameMerger.merge(agent: nil, web: web)
        #expect(merged.count == 10)
        #expect(merged.first?.appID == 12)
        #expect(merged.last?.appID == 3)
        #expect(!merged.contains { $0.appID == 99 })
    }

    @Test func agentWinsNameKeepsWebIconTakesLatestPlay() {
        let web = [game(1, "Web Name", played: 500, icon: "https://cdn/1.jpg"), game(2, "Only Web", played: 100)]
        let agent = [game(1, "Agent Name", played: 300), game(3, "Only Agent", played: 200)]

        let merged = GameMerger.merge(agent: agent, web: web)

        #expect(merged == [
            game(1, "Agent Name", played: 500, icon: "https://cdn/1.jpg"),
            game(3, "Only Agent", played: 200),
            game(2, "Only Web", played: 100),
        ])
    }

    @Test func tiesSortByName() {
        let merged = GameMerger.merge(agent: [game(1, "B", played: 1), game(2, "A", played: 1)], web: nil)
        #expect(merged.map(\.name) == ["A", "B"])
    }

    @Test func nothingGivesNothing() {
        #expect(GameMerger.merge(agent: nil, web: nil).isEmpty)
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
