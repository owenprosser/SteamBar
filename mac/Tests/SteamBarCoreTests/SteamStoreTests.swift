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

/// `IStoreBrowseService/GetItems` with assets, trimmed to what SteamBar reads.
let storeItemsJSON = """
    {"response":{"store_items":[{"appid":3159330,"assets":{
      "asset_url_format":"steam/apps/3159330/${FILENAME}?t=1792778493",
      "header":"header.jpg",
      "library_hero":"7e28d06f1f49bfdf57f0eca2f570f3a0b3fb09b0/library_hero.jpg",
      "library_hero_2x":"7e28d06f1f49bfdf57f0eca2f570f3a0b3fb09b0/library_hero_2x.jpg"}}]}}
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

    @Test func heroURLComesFromStoreItemAssets() async throws {
        let http = FakeHTTPClient { _ in (200, Data(storeItemsJSON.utf8)) }

        let url = try await SteamStore(http: http).heroURL(appID: 3159330)

        #expect(url?.absoluteString == "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/3159330/"
            + "7e28d06f1f49bfdf57f0eca2f570f3a0b3fb09b0/library_hero.jpg?t=1792778493")
        let request = try #require(http.requests.first?.url)
        #expect(request.host == "api.steampowered.com")
        #expect(request.path == "/IStoreBrowseService/GetItems/v1")
        let input = try #require(URLComponents(url: request, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "input_json" }?.value)
        #expect(input.contains(#""appid":3159330"#))
        #expect(input.contains(#""include_assets":true"#))
    }

    @Test func noHeroIsNil() async throws {
        let json = #"{"response":{"store_items":[{"appid":10,"assets":{"asset_url_format":"steam/apps/10/${FILENAME}"}}]}}"#
        let http = FakeHTTPClient { _ in (200, Data(json.utf8)) }
        #expect(try await SteamStore(http: http).heroURL(appID: 10) == nil)
    }

    @Test func storePageURL() {
        #expect(SteamStore.storePageURL(appID: 570).absoluteString == "https://store.steampowered.com/app/570")
    }
}
