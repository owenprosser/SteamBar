import Foundation

/// A game's Steam store page, as shown in the browser's About section.
public struct StoreDetails: Codable, Sendable, Hashable {
    public var shortDescription: String
    public var developers: [String]
    public var publishers: [String]
    /// Steam's own text, e.g. "25 Sep, 2025"; nil when not announced.
    public var releaseDate: String?
    public var genres: [String]

    public init(
        shortDescription: String, developers: [String], publishers: [String], releaseDate: String?, genres: [String]
    ) {
        self.shortDescription = shortDescription
        self.developers = developers
        self.publishers = publishers
        self.releaseDate = releaseDate
        self.genres = genres
    }
}

/// The Steam store's unofficial `appdetails` endpoint (no key; roughly 200 requests per 5 minutes)
/// and the game's artwork.
public struct SteamStore: Sendable {
    private let http: any HTTPClient

    public init(http: any HTTPClient) {
        self.http = http
    }

    /// nil when the store has no page for the app.
    public func appDetails(appID: Int) async throws -> StoreDetails? {
        let url = URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appID)&l=english")!
        let (data, response) = try await http.send(URLRequest(url: url, timeoutInterval: 15))
        guard response.statusCode == 200 else { throw SteamBarError.httpStatus(response.statusCode) }
        let entry = try JSONDecoder().decode([String: AppDetailsEntry].self, from: data)[String(appID)]
        guard let entry, entry.success, let data = entry.data else { return nil }
        return StoreDetails(
            shortDescription: data.short_description ?? "", developers: data.developers ?? [],
            publishers: data.publishers ?? [], releaseDate: data.release_date?.date.flatMap { $0.isEmpty ? nil : $0 },
            genres: data.genres?.map(\.description) ?? [])
    }

    /// The game's header and library hero URLs; both nil if it has neither. Asks the keyless
    /// `IStoreBrowseService/GetItems` for the current file names: newer games keep their art under a
    /// hashed folder, and the URLs carry a timestamp that changes when the art does.
    public func artwork(appID: Int) async throws -> StoreArtwork {
        let input = #"{"ids":[{"appid":\#(appID)}],"context":{"language":"english","country_code":"US"},"#
            + #""data_request":{"include_assets":true}}"#
        var components = URLComponents(string: "https://api.steampowered.com/IStoreBrowseService/GetItems/v1/")!
        components.queryItems = [URLQueryItem(name: "input_json", value: input)]
        let (data, response) = try await http.send(URLRequest(url: components.url!, timeoutInterval: 15))
        guard response.statusCode == 200 else { throw SteamBarError.httpStatus(response.statusCode) }
        let assets = try JSONDecoder().decode(StoreItemsResponse.self, from: data).response.store_items?.first?.assets
        guard let format = assets?.asset_url_format else { return StoreArtwork(header: nil, hero: nil) }
        func url(_ file: String?) -> URL? {
            file.flatMap {
                URL(string: "https://shared.akamai.steamstatic.com/store_item_assets/"
                    + format.replacingOccurrences(of: "${FILENAME}", with: $0))
            }
        }
        return StoreArtwork(header: url(assets?.header_2x ?? assets?.header), hero: url(assets?.library_hero))
    }

    /// Every achievement the game defines, with descriptions (hidden ones included) and global unlock
    /// percentages, in Steam's order; empty if it has none. Keyless, as used by Steam's own store.
    public func gameAchievements(appID: Int) async throws -> [AchievementSchemaEntry] {
        let url = URL(string: "https://api.steampowered.com/IPlayerService/GetGameAchievements/v1/?appid=\(appID)&language=english")!
        let (data, response) = try await http.send(URLRequest(url: url, timeoutInterval: 15))
        guard response.statusCode == 200 else { throw SteamBarError.httpStatus(response.statusCode) }
        let iconBase = "https://shared.akamai.steamstatic.com/community_assets/images/apps/\(appID)/"
        return try JSONDecoder().decode(GameAchievementsResponse.self, from: data).response.achievements?.map { entry in
            AchievementSchemaEntry(
                apiName: entry.internal_name, displayName: entry.localized_name,
                description: entry.localized_desc.flatMap { $0.isEmpty ? nil : $0 }, hidden: entry.hidden ?? false,
                icon: entry.icon.flatMap { URL(string: iconBase + $0) },
                iconGray: entry.icon_gray.flatMap { URL(string: iconBase + $0) },
                globalPercent: entry.player_percent_unlocked.flatMap(Double.init))
        } ?? []
    }

    public static func storePageURL(appID: Int) -> URL {
        URL(string: "https://store.steampowered.com/app/\(appID)")!
    }
}

private struct GameAchievementsResponse: Decodable {
    struct Body: Decodable {
        let achievements: [Entry]?
    }

    struct Entry: Decodable {
        let internal_name: String
        let localized_name: String
        let localized_desc: String?
        let hidden: Bool?
        let icon: String?
        let icon_gray: String?
        /// A string, e.g. "41.6".
        let player_percent_unlocked: String?
    }

    let response: Body
}

private struct StoreItemsResponse: Decodable {
    struct Body: Decodable {
        let store_items: [Item]?
    }

    struct Item: Decodable {
        let assets: Assets?
    }

    struct Assets: Decodable {
        let asset_url_format: String?
        let header: String?
        let header_2x: String?
        let library_hero: String?
    }

    let response: Body
}

private struct AppDetailsEntry: Decodable {
    struct Body: Decodable {
        struct ReleaseDate: Decodable {
            let date: String?
        }

        struct Genre: Decodable {
            let description: String
        }

        let short_description: String?
        let developers: [String]?
        let publishers: [String]?
        let release_date: ReleaseDate?
        let genres: [Genre]?
    }

    let success: Bool
    let data: Body?
}
