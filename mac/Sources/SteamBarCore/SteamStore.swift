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
/// and the CDN's artwork.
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

    /// Artwork for the detail header, best first: the wide library hero, then the store header.
    public static func artworkURLs(appID: Int) -> [URL] {
        ["library_hero.jpg", "header.jpg"].map {
            URL(string: "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/\(appID)/\($0)")!
        }
    }

    public static func storePageURL(appID: Int) -> URL {
        URL(string: "https://store.steampowered.com/app/\(appID)")!
    }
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
