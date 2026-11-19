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
        var components = URLComponents(string: "https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/")!
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "steamid", value: steamID),
            URLQueryItem(name: "include_appinfo", value: "1"),
            URLQueryItem(name: "include_played_free_games", value: "1"),
            URLQueryItem(name: "format", value: "json"),
        ]
        let (data, response) = try await http.send(URLRequest(url: components.url!))
        guard response.statusCode == 200 else { throw SteamBarError.httpStatus(response.statusCode) }
        return try JSONDecoder().decode(OwnedGamesResponse.self, from: data).response.games?.map(\.game) ?? []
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
