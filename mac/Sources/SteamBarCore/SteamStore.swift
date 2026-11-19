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

    /// The game's library hero banner (1920 × 620), or nil if it has none. Asks the keyless
    /// `IStoreBrowseService/GetItems` for the current file name: newer games keep their art under a
    /// hashed folder, and the URL carries a timestamp that changes when the art does.
    public func heroURL(appID: Int) async throws -> URL? {
        let input = #"{"ids":[{"appid":\#(appID)}],"context":{"language":"english","country_code":"US"},"#
            + #""data_request":{"include_assets":true}}"#
        var components = URLComponents(string: "https://api.steampowered.com/IStoreBrowseService/GetItems/v1/")!
        components.queryItems = [URLQueryItem(name: "input_json", value: input)]
        let (data, response) = try await http.send(URLRequest(url: components.url!, timeoutInterval: 15))
        guard response.statusCode == 200 else { throw SteamBarError.httpStatus(response.statusCode) }
        let assets = try JSONDecoder().decode(StoreItemsResponse.self, from: data).response.store_items?.first?.assets
        guard let format = assets?.asset_url_format, let hero = assets?.library_hero else { return nil }
        return URL(string: "https://shared.akamai.steamstatic.com/store_item_assets/"
            + format.replacingOccurrences(of: "${FILENAME}", with: hero))
    }

    public static func storePageURL(appID: Int) -> URL {
        URL(string: "https://store.steampowered.com/app/\(appID)")!
    }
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
