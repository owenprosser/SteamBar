import Foundation
import Testing
@testable import SteamBarCore

/// Answers every endpoint the loader uses; counts requests by path.
private func steamHTTP(failing: Bool = false) -> FakeHTTPClient {
    FakeHTTPClient { request in
        if failing { throw URLError(.notConnectedToInternet) }
        switch request.url?.path ?? "" {
        case let path where path.contains("GetPlayerAchievements"): return (200, Data(playerAchievementsJSON.utf8))
        case let path where path.contains("GetGameAchievements"): return (200, Data(gameAchievementsJSON.utf8))
        case "/api/appdetails": return (200, Data(appDetailsJSON.utf8))
        case let path where path.contains("GetItems"): return (200, Data(storeItemsJSON.utf8))
        case let path where path.hasSuffix("header_2x.jpg"): return (200, Data([0x0A]))
        case let path where path.hasSuffix("library_hero.jpg"): return (200, Data([0x0D]))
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
        #expect(details.artwork == Data([0x0A]))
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

    @Test func playerProgressExpiresAfterTwoMinutes() async throws {
        let directory = makeTemporaryDirectory()
        let http = steamHTTP()
        _ = await GameDetailsLoader(directory: directory, http: http).details(appID: 1145350, steam: steamAPI(http))
        let before = http.requests.count

        let later = GameDetailsLoader(directory: directory, http: http, now: { Date().addingTimeInterval(180) })
        _ = await later.details(appID: 1145350, steam: steamAPI(http))

        let refetched = http.requests[before...].compactMap { $0.url?.path }
        #expect(refetched == ["/ISteamUserStats/GetPlayerAchievements/v1"])
    }

    @Test func artworkLookupExpiresAfterADayStaticDataAfterAWeek() async throws {
        let directory = makeTemporaryDirectory()
        let http = steamHTTP()
        _ = await GameDetailsLoader(directory: directory, http: http).details(appID: 1145350, steam: steamAPI(http))
        let before = http.requests.count

        let tomorrow = GameDetailsLoader(directory: directory, http: http, now: { Date().addingTimeInterval(90_000) })
        _ = await tomorrow.details(appID: 1145350, steam: steamAPI(http))

        // The artwork lookup is daily too; the image itself isn't fetched again while its URL is unchanged.
        let refetched = http.requests[before...].compactMap { $0.url?.path }
        #expect(refetched == ["/ISteamUserStats/GetPlayerAchievements/v1", "/IStoreBrowseService/GetItems/v1"])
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
        #expect(!http.requests.contains { $0.url?.path.contains("ISteamUserStats") == true })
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

    @Test func achievementIconIsCached() async {
        let http = steamHTTP()
        let loader = GameDetailsLoader(directory: makeTemporaryDirectory(), http: http)
        let url = URL(string: "https://cdn/first.jpg")!

        #expect(await loader.achievementIcon(url, appID: 1) == Data([0x0B]))
        #expect(await loader.achievementIcon(url, appID: 1) == Data([0x0B]))
        #expect(http.requests.count == 1)
    }

    @Test func changedArtworkReplacesTheOldImage() async throws {
        let directory = makeTemporaryDirectory()
        let version = Locked("1792778493")
        let http = FakeHTTPClient { request in
            switch request.url?.path ?? "" {
            case let path where path.contains("GetItems"):
                return (200, Data(storeItemsJSON.replacingOccurrences(of: "1792778493", with: version.current).utf8))
            case let path where path.hasSuffix("header_2x.jpg"):
                return (200, Data(version.current.utf8))
            default: return (404, Data())
            }
        }
        _ = await GameDetailsLoader(directory: directory, http: http).details(appID: 3159330, steam: nil)

        version.withValue { $0 = "1800000000" }
        let tomorrow = GameDetailsLoader(directory: directory, http: http, now: { Date().addingTimeInterval(90_000) })
        let details = await tomorrow.details(appID: 3159330, steam: nil)

        #expect(details.artwork == Data("1800000000".utf8))
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.appending(path: "3159330").path)
        #expect(files.filter { $0.hasPrefix("artwork-") }.count == 1)
    }

    @Test func noHeaderMeansNoArtwork() async {
        let http = FakeHTTPClient { request in
            request.url?.path.contains("GetItems") == true
                ? (200, Data(#"{"response":{"store_items":[{"appid":1,"assets":{}}]}}"#.utf8))
                : (200, Data([0x0C]))
        }
        let details = await GameDetailsLoader(directory: makeTemporaryDirectory(), http: http).details(appID: 1, steam: nil)
        #expect(details.artwork == nil)
    }

    @Test func libraryStyleLoadsTheHeroAndKeepsBothImages() async throws {
        let directory = makeTemporaryDirectory()
        let http = steamHTTP()
        let loader = GameDetailsLoader(directory: directory, http: http)

        let header = await loader.details(appID: 3159330, steam: nil)
        let library = await loader.details(appID: 3159330, steam: nil, artworkStyle: .library)

        #expect(header.artwork == Data([0x0A]))
        #expect(library.artwork == Data([0x0D]))
        #expect(library.artworkStyle == .library)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.appending(path: "3159330").path)
        #expect(files.filter { $0.hasPrefix("artwork-") }.count == 2)
        // One store lookup serves both styles.
        #expect(http.requests.filter { $0.url?.path.contains("GetItems") == true }.count == 1)
    }

    @Test func cacheOverItsLimitDropsLeastRecentlyUsedGames() async throws {
        let directory = makeTemporaryDirectory()
        let http = steamHTTP()
        let clock = Locked(Date())
        func load(_ appID: Int, limit: Int) async {
            clock.withValue { $0 += 60 }
            _ = await GameDetailsLoader(directory: directory, http: http, now: { clock.current }, sizeLimit: limit)
                .details(appID: appID, steam: steamAPI(http))
        }
        await load(1, limit: .max)
        let oneGame = try directorySize(directory.appending(path: "1"))
        let limit = oneGame * 5 / 2 // room for two games, not three

        await load(2, limit: limit)
        await load(3, limit: limit)   // over the limit: 1 is the least recently used
        #expect(try gamesCached(in: directory) == [2, 3])

        await load(2, limit: limit)   // 2 is now more recent than 3
        await load(4, limit: limit)
        #expect(try gamesCached(in: directory) == [2, 4])
    }
}

private func directorySize(_ url: URL) throws -> Int {
    let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
    return try (files?.allObjects as? [URL] ?? []).reduce(0) { total, file in
        total + (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
    }
}

private func gamesCached(in directory: URL) throws -> [Int] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path).compactMap(Int.init).sorted()
}
