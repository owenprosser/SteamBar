import Foundation

/// Steam Web API: the user's owned games with last-played times and icons.
public struct SteamWebAPI: Sendable {
    private let http: any HTTPClient
    private let apiKey: String
    private let steamID: String

    public init(http: any HTTPClient, apiKey: String, steamID: String) {
        self.http = http
        self.apiKey = apiKey
        self.steamID = steamID
    }

    /// All owned games. Empty if the profile's game details are private to this key.
    public func ownedGames() async throws -> [Game] {
        let (data, status) = try await get("IPlayerService/GetOwnedGames/v1/", [
            "key": apiKey, "steamid": steamID, "include_appinfo": "1", "include_played_free_games": "1",
            "format": "json",
        ])
        guard status == 200 else { throw SteamBarError.httpStatus(status) }
        return try JSONDecoder().decode(OwnedGamesResponse.self, from: data).response.games?.map(\.game) ?? []
    }

    /// Unlock time by API name for each unlocked achievement; nil when the game has no stats.
    /// Throws `privateProfile` when the profile's game details aren't public.
    public func playerAchievements(appID: Int) async throws -> [String: Date]? {
        let (data, status) = try await get("ISteamUserStats/GetPlayerAchievements/v1/", [
            "key": apiKey, "steamid": steamID, "appid": String(appID), "l": "english",
        ])
        // Steam explains failures in the body, with a 4xx status.
        let stats = try? JSONDecoder().decode(PlayerStatsResponse.self, from: data).playerstats
        if let stats, stats.success == false {
            let error = stats.error ?? ""
            if error.localizedCaseInsensitiveContains("not public") { throw SteamBarError.privateProfile }
            if error.localizedCaseInsensitiveContains("no stats") { return nil }
        }
        guard status == 200, let stats else { throw SteamBarError.httpStatus(status) }
        guard let entries = stats.achievements, !entries.isEmpty else { return nil }
        return Dictionary(
            entries.filter { $0.achieved == 1 }
                .map { ($0.apiname, Date(timeIntervalSince1970: TimeInterval($0.unlocktime ?? 0))) },
            uniquingKeysWith: { first, _ in first })
    }

    /// The game's achievements as Steam lists them; empty if it has none.
    public func achievementSchema(appID: Int) async throws -> [AchievementSchemaEntry] {
        let (data, status) = try await get("ISteamUserStats/GetSchemaForGame/v2/", [
            "key": apiKey, "appid": String(appID), "l": "english",
        ])
        guard status == 200 else { throw SteamBarError.httpStatus(status) }
        return try JSONDecoder().decode(SchemaResponse.self, from: data).game.availableGameStats?.achievements?
            .map(\.entry) ?? []
    }

    /// Percent of players with each achievement, by API name.
    public func globalAchievementPercentages(appID: Int) async throws -> [String: Double] {
        let (data, status) = try await get("ISteamUserStats/GetGlobalAchievementPercentagesForApp/v2/", [
            "gameid": String(appID),
        ])
        guard status == 200 else { throw SteamBarError.httpStatus(status) }
        let entries = try JSONDecoder().decode(PercentagesResponse.self, from: data).achievementpercentages
            .achievements ?? []
        return Dictionary(entries.map { ($0.name, $0.percent) }, uniquingKeysWith: { first, _ in first })
    }

    private func get(_ path: String, _ query: KeyValuePairs<String, String>) async throws -> (Data, Int) {
        var components = URLComponents(string: "https://api.steampowered.com/" + path)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await http.send(URLRequest(url: components.url!))
        return (data, response.statusCode)
    }
}

private struct OwnedGamesResponse: Decodable {
    struct Body: Decodable {
        let games: [Entry]?
    }

    struct Entry: Decodable {
        let appid: Int
        let name: String
        let img_icon_url: String?
        let rtime_last_played: Int?
        let playtime_forever: Int?
        let playtime_2weeks: Int?

        var game: Game {
            let iconURL = img_icon_url.flatMap { hash in
                hash.isEmpty ? nil : URL(string:
                    "https://media.steampowered.com/steamcommunity/public/images/apps/\(appid)/\(hash).jpg")
            }
            let lastPlayed = rtime_last_played.flatMap { $0 > 0 ? Date(timeIntervalSince1970: TimeInterval($0)) : nil }
            // Steam omits playtime_2weeks when it is zero.
            return Game(appID: appid, name: name, lastPlayed: lastPlayed, iconURL: iconURL,
                        playtimeTotal: playtime_forever,
                        playtimeRecent: playtime_2weeks ?? (playtime_forever == nil ? nil : 0))
        }
    }

    let response: Body
}

private struct PlayerStatsResponse: Decodable {
    struct Stats: Decodable {
        let success: Bool?
        let error: String?
        let achievements: [Entry]?
    }

    struct Entry: Decodable {
        let apiname: String
        let achieved: Int
        let unlocktime: Int?
    }

    let playerstats: Stats
}

private struct SchemaResponse: Decodable {
    struct Game: Decodable {
        let availableGameStats: Stats?
    }

    struct Stats: Decodable {
        let achievements: [Entry]?
    }

    struct Entry: Decodable {
        let name: String
        let displayName: String
        let hidden: Int?
        let description: String?
        let icon: URL?
        let icongray: URL?

        var entry: AchievementSchemaEntry {
            AchievementSchemaEntry(
                apiName: name, displayName: displayName, description: description, hidden: hidden == 1,
                icon: icon, iconGray: icongray)
        }
    }

    let game: Game
}

private struct PercentagesResponse: Decodable {
    struct Body: Decodable {
        let achievements: [Entry]?
    }

    struct Entry: Decodable {
        let name: String
        let percent: Double

        enum CodingKeys: String, CodingKey { case name, percent }

        // v2 sends the percentage as a string, v1 as a number.
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            if let number = try? container.decode(Double.self, forKey: .percent) {
                percent = number
            } else {
                percent = Double(try container.decode(String.self, forKey: .percent)) ?? 0
            }
        }
    }

    let achievementpercentages: Body
}
