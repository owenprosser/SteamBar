import Foundation
import Testing
@testable import SteamBarCore

private let cdnGame = Game(appID: 7, name: "A", lastPlayed: nil, iconURL: URL(string: "https://cdn.example/7.jpg"))
private let agentOnlyGame = Game(appID: 8, name: "B", lastPlayed: nil, iconURL: nil)

struct IconCacheTests {
    @Test func downloadsOnceThenServesFromDisk() async {
        let http = FakeHTTPClient { _ in (200, Data([0xAB])) }
        let cache = IconCache(directory: makeTemporaryDirectory(), http: http)

        #expect(await cache.iconData(for: cdnGame, agent: nil) == Data([0xAB]))
        #expect(await cache.iconData(for: cdnGame, agent: nil) == Data([0xAB]))
        #expect(http.requests.count == 1)
    }

    @Test func survivesNewInstance() async {
        let directory = makeTemporaryDirectory()
        let http = FakeHTTPClient { _ in (200, Data([0xAB])) }
        _ = await IconCache(directory: directory, http: http).iconData(for: cdnGame, agent: nil)

        let offline = FakeHTTPClient { _ in throw URLError(.notConnectedToInternet) }
        #expect(await IconCache(directory: directory, http: offline).iconData(for: cdnGame, agent: nil) == Data([0xAB]))
    }

    @Test func fallsBackToAgent() async throws {
        let agentHTTP = FakeHTTPClient { _ in (200, Data([0xCD])) }
        let agent = try #require(AgentClient(host: "pc", port: 47830, token: "t", http: agentHTTP))
        let cache = IconCache(directory: makeTemporaryDirectory(), http: FakeHTTPClient { _ in (404, Data()) })

        #expect(await cache.iconData(for: agentOnlyGame, agent: agent) == Data([0xCD]))
        #expect(agentHTTP.requests.first?.url?.path == "/games/8/icon")
    }

    @Test func cdnFailureTriesAgent() async throws {
        let agent = try #require(AgentClient(
            host: "pc", port: 47830, token: "t", http: FakeHTTPClient { _ in (200, Data([0xCD])) }))
        let cache = IconCache(directory: makeTemporaryDirectory(), http: FakeHTTPClient { _ in (404, Data()) })
        #expect(await cache.iconData(for: cdnGame, agent: agent) == Data([0xCD]))
    }

    @Test func nothingAvailableReturnsNil() async {
        let cache = IconCache(directory: makeTemporaryDirectory(), http: FakeHTTPClient { _ in (404, Data()) })
        #expect(await cache.iconData(for: agentOnlyGame, agent: nil) == nil)
    }
}
