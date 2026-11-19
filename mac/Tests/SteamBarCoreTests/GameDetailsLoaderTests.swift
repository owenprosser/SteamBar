import Foundation
import Testing
@testable import SteamBarCore

/// Answers every endpoint the loader uses; counts requests by path.
private func steamHTTP(failing: Bool = false) -> FakeHTTPClient {
    FakeHTTPClient { request in
        if failing { throw URLError(.notConnectedToInternet) }
        switch request.url?.path ?? "" {
        case let path where path.contains("GetPlayerAchievements"): return (200, Data(playerAchievementsJSON.utf8))
        case let path where path.contains("GetSchemaForGame"): return (200, Data(schemaJSON.utf8))
        case let path where path.contains("GetGlobalAchievementPercentages"): return (200, Data(percentagesJSON.utf8))
        case "/api/appdetails": return (200, Data(appDetailsJSON.utf8))
        case let path where path.hasSuffix("library_hero.jpg"): return (404, Data())
        case let path where path.hasSuffix("header.jpg"): return (200, Data([0x0A]))
        default: return (200, Data([0x0B]))
        }
    }
}

private func steamAPI(_ http: FakeHTTPClient) -> SteamWebAPI {
    SteamWebAPI(http: http, apiKey: "KEY", steamID: "7656")
}

struct GameDetailsLoaderTests {
    @Test func loadsEverySection() async throws {
        let http = steamHTTP()
        let loader = GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)

        let details = await loader.details(appID: 1145350, steam: steamAPI(http))

        let summary = try #require(try details.achievements.get())
        #expect(summary.unlockedCount == 2)
        #expect(summary.achievements.first { $0.id == "RARE" }?.globalPercent == 1.2)
        #expect(try details.store.get()?.developers == ["Supergiant Games"])
        #expect(details.artwork == Data([0x0A])) // hero 404, header used
    }

    @Test func freshCacheMakesNoRequests() async throws {
        let directory = makeTemporaryDirectory()
        let http = steamHTTP()
        _ = await GameDetailsLoader(directory: directory, http: http).details(appID: 1145350, steam: steamAPI(http))
        let first = http.requests.count

        let again = await GameDetailsLoader(directory: directory, http: http)
            .details(appID: 1145350, steam: steamAPI(http))

        #expect(http.requests.count == first)
        #expect(try again.achievements.get()?.unlockedCount == 2)
        #expect(again.artwork == Data([0x0A]))
    }

    @Test func playerProgressExpiresAfterADayStaticDataAfterAWeek() async throws {
        let directory = makeTemporaryDirectory()
        let http = steamHTTP()
        _ = await GameDetailsLoader(directory: directory, http: http).details(appID: 1145350, steam: steamAPI(http))
        let before = http.requests.count

        let tomorrow = GameDetailsLoader(directory: directory, http: http, now: { Date().addingTimeInterval(90_000) })
        _ = await tomorrow.details(appID: 1145350, steam: steamAPI(http))

        let refetched = http.requests[before...].compactMap { $0.url?.path }
        #expect(refetched == ["/ISteamUserStats/GetPlayerAchievements/v1"])
    }

    @Test func failedRefreshFallsBackToExpiredCopy() async throws {
        let directory = makeTemporaryDirectory()
        let online = steamHTTP()
        _ = await GameDetailsLoader(directory: directory, http: online).details(appID: 1145350, steam: steamAPI(online))

        let offline = steamHTTP(failing: true)
        let nextMonth = GameDetailsLoader(
            directory: directory, http: offline, now: { Date().addingTimeInterval(30 * 86_400) })
        let details = await nextMonth.details(appID: 1145350, steam: steamAPI(offline))

        #expect(try details.achievements.get()?.unlockedCount == 2)
        #expect(try details.store.get() != nil)
        #expect(details.artwork == Data([0x0A]))
    }

    @Test func offlineWithNoCacheFailsEachSection() async {
        let http = steamHTTP(failing: true)
        let details = await GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)
            .details(appID: 1, steam: steamAPI(http))

        #expect(throws: URLError.self) { try details.achievements.get() }
        #expect(throws: URLError.self) { try details.store.get() }
        #expect(details.artwork == nil)
    }

    @Test func noSteamKeyFailsOnlyAchievements() async throws {
        let http = steamHTTP()
        let details = await GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)
            .details(appID: 1145350, steam: nil)

        #expect(throws: SteamBarError.notConfigured("Steam API key or SteamID")) { try details.achievements.get() }
        #expect(try details.store.get() != nil)
        #expect(!http.requests.contains { $0.url?.host == "api.steampowered.com" })
    }

    @Test func privateProfileFailsAchievements() async {
        let http = FakeHTTPClient { request in
            request.url?.path.contains("GetPlayerAchievements") == true
                ? (403, Data(#"{"playerstats":{"error":"Profile is not public","success":false}}"#.utf8))
                : (404, Data())
        }
        let details = await GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)
            .details(appID: 1, steam: steamAPI(http))
        #expect(throws: SteamBarError.privateProfile) { try details.achievements.get() }
    }

    @Test func missingRarityStillShowsAchievements() async throws {
        let http = FakeHTTPClient { request in
            switch request.url?.path ?? "" {
            case let path where path.contains("GetPlayerAchievements"): (200, Data(playerAchievementsJSON.utf8))
            case let path where path.contains("GetSchemaForGame"): (200, Data(schemaJSON.utf8))
            default: (500, Data())
            }
        }
        let details = await GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)
            .details(appID: 1, steam: steamAPI(http))
        let summary = try #require(try details.achievements.get())
        #expect(summary.achievements.allSatisfy { $0.globalPercent == nil })
    }

    @Test func achievementIconIsCached() async {
        let http = steamHTTP()
        let loader = GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)
        let url = URL(string: "https://cdn/first.jpg")!

        #expect(await loader.achievementIcon(url, appID: 1) == Data([0x0B]))
        #expect(await loader.achievementIcon(url, appID: 1) == Data([0x0B]))
        #expect(http.requests.count == 1)
    }
}
