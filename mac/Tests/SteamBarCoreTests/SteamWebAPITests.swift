import Foundation
import Testing
@testable import SteamBarCore

private let ownedGamesJSON = """
    {"response":{"game_count":3,"games":[
      {"appid":1145350,"name":"Hades II","playtime_forever":600,"playtime_2weeks":120,"img_icon_url":"abc123","rtime_last_played":1763380000},
      {"appid":2379780,"name":"Balatro","playtime_forever":30,"img_icon_url":"","rtime_last_played":1763000000},
      {"appid":10,"name":"Counter-Strike","playtime_forever":0,"img_icon_url":"def456","rtime_last_played":0}
    ]}}
    """

struct SteamWebAPITests {
    @Test func requestsOwnedGamesWithAppInfo() async throws {
        let http = FakeHTTPClient { _ in (200, Data(ownedGamesJSON.utf8)) }
        _ = try await SteamWebAPI(http: http, apiKey: "KEY", steamID: "7656").ownedGames()

        let url = try #require(http.requests.first?.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.host == "api.steampowered.com")
        #expect(components.path == "/IPlayerService/GetOwnedGames/v1/")
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(query["key"] == "KEY")
        #expect(query["steamid"] == "7656")
        #expect(query["include_appinfo"] == "1")
        #expect(query["include_played_free_games"] == "1")
    }

    @Test func mapsGames() async throws {
        let http = FakeHTTPClient { _ in (200, Data(ownedGamesJSON.utf8)) }
        let games = try await SteamWebAPI(http: http, apiKey: "KEY", steamID: "7656").ownedGames()

        #expect(games.count == 3)
        #expect(games[0] == Game(
            appID: 1145350, name: "Hades II",
            lastPlayed: Date(timeIntervalSince1970: 1763380000),
            iconURL: URL(string: "https://media.steampowered.com/steamcommunity/public/images/apps/1145350/abc123.jpg"),
            playtimeTotal: 600, playtimeRecent: 120))
        #expect(games[1].playtimeRecent == 0) // Steam omits playtime_2weeks when zero
        #expect(games[1].iconURL == nil)   // empty icon hash
        #expect(games[2].lastPlayed == nil) // never played
    }

    @Test func privateProfileReturnsNoGames() async throws {
        let http = FakeHTTPClient { _ in (200, Data(#"{"response":{}}"#.utf8)) }
        #expect(try await SteamWebAPI(http: http, apiKey: "KEY", steamID: "7656").ownedGames().isEmpty)
    }

    @Test func httpErrorThrows() async {
        let http = FakeHTTPClient { _ in (403, Data()) }
        await #expect(throws: SteamBarError.httpStatus(403)) {
            try await SteamWebAPI(http: http, apiKey: "BAD", steamID: "7656").ownedGames()
        }
    }
}
