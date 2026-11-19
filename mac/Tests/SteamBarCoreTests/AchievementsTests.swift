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
let schemaJSON = """
    {"game":{"gameName":"Hades II","availableGameStats":{"achievements":[
      {"name":"FIRST","displayName":"First Steps","hidden":0,"description":"Start a run","icon":"https://cdn/first.jpg","icongray":"https://cdn/first_gray.jpg"},
      {"name":"SECOND","displayName":"Again","hidden":0,"description":"Start two runs","icon":"https://cdn/second.jpg","icongray":"https://cdn/second_gray.jpg"},
      {"name":"RARE","displayName":"Rare One","hidden":0,"description":"Win","icon":"https://cdn/rare.jpg","icongray":"https://cdn/rare_gray.jpg"},
      {"name":"SECRET","displayName":"Secret","hidden":1,"icon":"https://cdn/secret.jpg","icongray":"https://cdn/secret_gray.jpg"}
    ]}}}
    """
let percentagesJSON = """
    {"achievementpercentages":{"achievements":[
      {"name":"FIRST","percent":"90.5"},{"name":"SECOND","percent":70.1},{"name":"RARE","percent":"1.2"}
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

    @Test func schemaMapsEntries() async throws {
        let (steam, http) = api { _ in (200, Data(schemaJSON.utf8)) }

        let schema = try await steam.achievementSchema(appID: 1145350)

        #expect(schema.count == 4)
        #expect(schema[3] == AchievementSchemaEntry(
            apiName: "SECRET", displayName: "Secret", description: nil, hidden: true,
            icon: URL(string: "https://cdn/secret.jpg"), iconGray: URL(string: "https://cdn/secret_gray.jpg")))
        #expect(http.requests.first?.url?.path == "/ISteamUserStats/GetSchemaForGame/v2")
    }

    @Test func schemaWithoutAchievementsIsEmpty() async throws {
        let (steam, _) = api { _ in (200, Data(#"{"game":{}}"#.utf8)) }
        #expect(try await steam.achievementSchema(appID: 1).isEmpty)
    }

    @Test func percentagesAcceptStringsAndNumbers() async throws {
        let (steam, http) = api { _ in (200, Data(percentagesJSON.utf8)) }

        let percentages = try await steam.globalAchievementPercentages(appID: 1145350)

        #expect(percentages == ["FIRST": 90.5, "SECOND": 70.1, "RARE": 1.2])
        let url = try #require(http.requests.first?.url)
        #expect(url.path == "/ISteamUserStats/GetGlobalAchievementPercentagesForApp/v2")
        #expect(url.query?.contains("gameid=1145350") == true)
    }
}

struct AchievementSummaryTests {
    private func schema() async throws -> [AchievementSchemaEntry] {
        try await SteamWebAPI(http: FakeHTTPClient { _ in (200, Data(schemaJSON.utf8)) }, apiKey: "K", steamID: "S")
            .achievementSchema(appID: 1)
    }

    @Test func buildsInDisplayOrder() async throws {
        let unlocked = ["FIRST": Date(timeIntervalSince1970: 100), "SECOND": Date(timeIntervalSince1970: 200)]
        let summary = try #require(AchievementSummary.build(
            schema: try await schema(), unlocked: unlocked, percentages: ["FIRST": 90, "SECOND": 70, "RARE": 1.2]))

        #expect(summary.achievements.map(\.id) == ["SECOND", "FIRST", "RARE", "SECRET"])
        #expect(summary.unlockedCount == 2)
        #expect(summary.achievements[2].globalPercent == 1.2)
        #expect(summary.achievements[3].hidden)
        #expect(!summary.achievements[3].isUnlocked)
    }

    @Test func lockedSortMostCommonFirst() async throws {
        let summary = try #require(AchievementSummary.build(
            schema: try await schema(), unlocked: [:], percentages: ["FIRST": 1, "SECOND": 50, "RARE": 10]))
        #expect(summary.achievements.map(\.id) == ["SECOND", "RARE", "FIRST", "SECRET"])
    }

    @Test func previewIsTheFirstFiveInDisplayOrder() {
        let achievements = (1...8).map { index in
            Achievement(
                id: "A\(index)", name: "A\(index)", description: nil, hidden: false,
                unlockedAt: index <= 6 ? Date(timeIntervalSince1970: TimeInterval(index)) : nil,
                iconURL: nil, lockedIconURL: nil, globalPercent: nil)
        }
        let summary = AchievementSummary(achievements: achievements)

        #expect(summary.preview.map(\.id) == ["A6", "A5", "A4", "A3", "A2"])
        #expect(AchievementSummary(achievements: Array(achievements.prefix(3))).preview.count == 3)
    }

    @Test func noStatsOrEmptySchemaIsNil() async throws {
        #expect(AchievementSummary.build(schema: try await schema(), unlocked: nil, percentages: [:]) == nil)
        #expect(AchievementSummary.build(schema: [], unlocked: [:], percentages: [:]) == nil)
    }
}
