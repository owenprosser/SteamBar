import Foundation
import Testing
@testable import SteamBarCore

let playerAchievementsJSON = """
    {"playerstats":{"steamID":"7656","gameName":"Hades II","achievements":[
      {"apiname":"FIRST","achieved":1,"unlocktime":1763000000},
      {"apiname":"SECOND","achieved":1,"unlocktime":1763100000},
      {"apiname":"RARE","achieved":0,"unlocktime":0},
      {"apiname":"SECRET","achieved":0,"unlocktime":0}
    ],"success":true}}
    """
/// `IPlayerService/GetGameAchievements`, trimmed. Unlike `GetSchemaForGame`, it describes hidden
/// achievements too, and carries each one's global unlock percentage (as a string).
let gameAchievementsJSON = """
    {"response":{"achievements":[
      {"internal_name":"FIRST","localized_name":"First Steps","localized_desc":"Start a run","hidden":false,"icon":"first.jpg","icon_gray":"first_gray.jpg","player_percent_unlocked":"90.5"},
      {"internal_name":"SECOND","localized_name":"Again","localized_desc":"Start two runs","hidden":false,"icon":"second.jpg","icon_gray":"second_gray.jpg","player_percent_unlocked":"70.1"},
      {"internal_name":"RARE","localized_name":"Rare One","localized_desc":"Win","hidden":false,"icon":"rare.jpg","icon_gray":"rare_gray.jpg","player_percent_unlocked":"1.2"},
      {"internal_name":"SECRET","localized_name":"Secret","localized_desc":"Find the secret","hidden":true,"icon":"secret.jpg","icon_gray":"secret_gray.jpg","player_percent_unlocked":"0.4"}
    ]}}
    """

private func api(_ handler: @escaping @Sendable (URLRequest) throws -> (Int, Data)) -> (SteamWebAPI, FakeHTTPClient) {
    let http = FakeHTTPClient(handler: handler)
    return (SteamWebAPI(http: http, apiKey: "KEY", steamID: "7656"), http)
}

struct AchievementsAPITests {
    @Test func playerAchievementsMapsUnlockedOnly() async throws {
        let (steam, http) = api { _ in (200, Data(playerAchievementsJSON.utf8)) }

        let unlocked = try await steam.playerAchievements(appID: 1145350)

        #expect(unlocked == ["FIRST": Date(timeIntervalSince1970: 1763000000),
                             "SECOND": Date(timeIntervalSince1970: 1763100000)])
        let url = try #require(http.requests.first?.url)
        #expect(url.path == "/ISteamUserStats/GetPlayerAchievements/v1")
        let query = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(query == ["key": "KEY", "steamid": "7656", "appid": "1145350", "l": "english"])
    }

    @Test func privateProfileThrows() async {
        let (steam, _) = api { _ in
            (403, Data(#"{"playerstats":{"error":"Profile is not public","success":false}}"#.utf8))
        }
        await #expect(throws: SteamBarError.privateProfile) { try await steam.playerAchievements(appID: 1) }
    }

    @Test func gameWithoutStatsIsNil() async throws {
        let (steam, _) = api { _ in
            (400, Data(#"{"playerstats":{"error":"Requested app has no stats","success":false}}"#.utf8))
        }
        #expect(try await steam.playerAchievements(appID: 1) == nil)
    }

    @Test func otherFailuresThrowStatus() async {
        let (steam, _) = api { _ in (500, Data()) }
        await #expect(throws: SteamBarError.httpStatus(500)) { try await steam.playerAchievements(appID: 1) }
    }
}

struct AchievementSummaryTests {
    private func schema() async throws -> [AchievementSchemaEntry] {
        try await SteamStore(http: FakeHTTPClient { _ in (200, Data(gameAchievementsJSON.utf8)) })
            .gameAchievements(appID: 1)
    }

    @Test func buildsInDisplayOrder() async throws {
        let unlocked = ["FIRST": Date(timeIntervalSince1970: 100), "SECOND": Date(timeIntervalSince1970: 200)]
        let summary = try #require(AchievementSummary.build(schema: try await schema(), unlocked: unlocked))

        #expect(summary.achievements.map(\.id) == ["SECOND", "FIRST", "RARE", "SECRET"])
        #expect(summary.unlockedCount == 2)
        #expect(summary.achievements[2].globalPercent == 1.2)
        #expect(summary.achievements[3].hidden)
        #expect(!summary.achievements[3].isUnlocked)
    }

    @Test func lockedSortMostCommonFirst() async throws {
        let summary = try #require(AchievementSummary.build(schema: try await schema(), unlocked: [:]))
        #expect(summary.achievements.map(\.id) == ["FIRST", "SECOND", "RARE", "SECRET"])
    }

    @Test func hiddenDescriptionsShowOnlyOnceUnlocked() async throws {
        let locked = try #require(AchievementSummary.build(schema: try await schema(), unlocked: [:]))
        #expect(locked.achievements.first { $0.id == "SECRET" }?.description == nil)

        let unlocked = try #require(AchievementSummary.build(
            schema: try await schema(), unlocked: ["SECRET": Date(timeIntervalSince1970: 100)]))
        #expect(unlocked.achievements.first { $0.id == "SECRET" }?.description == "Find the secret")
    }

    @Test func splitsUnlockedAndLockedKeepingOrder() {
        let achievements = (1...4).map { index in
            Achievement(
                id: "A\(index)", name: "A\(index)", description: nil, hidden: false,
                unlockedAt: index <= 2 ? Date(timeIntervalSince1970: TimeInterval(index)) : nil,
                iconURL: nil, lockedIconURL: nil, globalPercent: Double(index))
        }
        let summary = AchievementSummary(achievements: achievements)

        #expect(summary.unlocked.map(\.id) == ["A2", "A1"])
        #expect(summary.locked.map(\.id) == ["A4", "A3"]) // most commonly earned first
    }

    @Test func noStatsOrEmptySchemaIsNil() async throws {
        #expect(AchievementSummary.build(schema: try await schema(), unlocked: nil) == nil)
        #expect(AchievementSummary.build(schema: [], unlocked: [:]) == nil)
    }
}
