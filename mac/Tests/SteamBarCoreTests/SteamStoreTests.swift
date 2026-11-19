import Foundation
import Testing
@testable import SteamBarCore

let appDetailsJSON = """
    {"1145350":{"success":true,"data":{"type":"game","name":"Hades II",
      "short_description":"Battle beyond the Underworld.",
      "developers":["Supergiant Games"],"publishers":["Supergiant Games"],
      "release_date":{"coming_soon":false,"date":"25 Sep, 2025"},
      "genres":[{"id":"1","description":"Action"},{"id":"25","description":"Adventure"}]}}}
    """

struct SteamStoreTests {
    @Test func mapsDetails() async throws {
        let http = FakeHTTPClient { _ in (200, Data(appDetailsJSON.utf8)) }

        let details = try await SteamStore(http: http).appDetails(appID: 1145350)

        #expect(details == StoreDetails(
            shortDescription: "Battle beyond the Underworld.", developers: ["Supergiant Games"],
            publishers: ["Supergiant Games"], releaseDate: "25 Sep, 2025", genres: ["Action", "Adventure"]))
        let url = try #require(http.requests.first?.url)
        #expect(url.host == "store.steampowered.com")
        #expect(url.path == "/api/appdetails")
        #expect(url.query == "appids=1145350&l=english")
    }

    @Test func noStorePageIsNil() async throws {
        let http = FakeHTTPClient { _ in (200, Data(#"{"10":{"success":false}}"#.utf8)) }
        #expect(try await SteamStore(http: http).appDetails(appID: 10) == nil)
    }

    @Test func rateLimitThrows() async {
        let http = FakeHTTPClient { _ in (429, Data()) }
        await #expect(throws: SteamBarError.httpStatus(429)) { try await SteamStore(http: http).appDetails(appID: 1) }
    }

    @Test func artworkAndStoreURLs() {
        #expect(SteamStore.artworkURLs(appID: 570).map(\.absoluteString) == [
            "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/570/library_hero.jpg",
            "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/570/header.jpg",
        ])
        #expect(SteamStore.storePageURL(appID: 570).absoluteString == "https://store.steampowered.com/app/570")
    }
}
