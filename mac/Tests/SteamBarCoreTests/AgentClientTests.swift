import Foundation
import Testing
@testable import SteamBarCore

private let statusJSON = """
    {"online":true,"hostname":"GAMING-PC","macAddress":"AA:BB:CC:DD:EE:FF","steamRunning":true,"runningAppId":1145350}
    """

struct AgentClientTests {
    @Test func rejectsBadHosts() {
        let http = FakeHTTPClient { _ in (200, Data()) }
        #expect(AgentClient(host: "", port: 47830, token: "t", http: http) == nil)
        #expect(AgentClient(host: "  ", port: 47830, token: "t", http: http) == nil)
        #expect(AgentClient(host: "bad host", port: 47830, token: "t", http: http) == nil)
        #expect(AgentClient(host: "http://pc", port: 47830, token: "t", http: http) == nil)
    }

    @Test func buildsBaseURLFromNameOrIP() throws {
        let http = FakeHTTPClient { _ in (200, Data()) }
        #expect(try #require(AgentClient(host: "gaming-pc.local", port: 47830, token: "t", http: http))
            .baseURL.absoluteString == "http://gaming-pc.local:47830")
        #expect(try #require(AgentClient(host: " 192.168.1.20 ", port: 5000, token: "t", http: http))
            .baseURL.absoluteString == "http://192.168.1.20:5000")
    }

    @Test func statusSendsTokenAndDecodes() async throws {
        let http = FakeHTTPClient { _ in (200, Data(statusJSON.utf8)) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "secret", http: http))

        let status = try await client.status()

        #expect(status == AgentStatus(
            online: true, hostname: "GAMING-PC", macAddress: "AA:BB:CC:DD:EE:FF",
            steamRunning: true, runningAppID: 1145350))
        let request = try #require(http.requests.first)
        #expect(request.url?.absoluteString == "http://pc:47830/status")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
    }

    @Test func statusWithoutRunningGame() async throws {
        let json = #"{"online":true,"hostname":"PC","macAddress":"AA:BB:CC:DD:EE:FF","steamRunning":false}"#
        let http = FakeHTTPClient { _ in (200, Data(json.utf8)) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "t", http: http))
        #expect(try await client.status().runningAppID == nil)
    }

    @Test func gamesMapsLastPlayed() async throws {
        let json = #"[{"appId":1,"name":"A","lastPlayed":1763380000,"installed":true},{"appId":2,"name":"B","lastPlayed":0,"installed":true}]"#
        let http = FakeHTTPClient { _ in (200, Data(json.utf8)) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "t", http: http))

        let games = try await client.games()

        #expect(games == [
            Game(appID: 1, name: "A", lastPlayed: Date(timeIntervalSince1970: 1763380000), iconURL: nil,
                 install: InstallState(installed: true)),
            Game(appID: 2, name: "B", lastPlayed: nil, iconURL: nil, install: InstallState(installed: true)),
        ])
        #expect(http.requests.first?.url?.path == "/games")
    }

    @Test func launchPostsAppID() async throws {
        let http = FakeHTTPClient { _ in (202, Data()) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "t", http: http))

        try await client.launch(appID: 1145350)

        let request = try #require(http.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/launch")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Int]
        #expect(body == ["appId": 1145350])
    }

    @Test func iconFetchesBytes() async throws {
        let http = FakeHTTPClient { _ in (200, Data([1, 2, 3])) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "t", http: http))
        #expect(try await client.icon(appID: 42) == Data([1, 2, 3]))
        #expect(http.requests.first?.url?.path == "/games/42/icon")
    }

    @Test func unauthorizedThrows() async throws {
        let http = FakeHTTPClient { _ in (401, Data()) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "wrong", http: http))
        await #expect(throws: SteamBarError.httpStatus(401)) { try await client.status() }
    }

    @Test func gamesDecodeInstallState() async throws {
        let json = #"""
            [{"appId":1,"name":"A","lastPlayed":0,"installed":true,"sizeOnDisk":1024,"updatePending":true},
             {"appId":2,"name":"B","lastPlayed":0,"installed":false,"updatePending":false},
             {"appId":3,"name":"C","lastPlayed":0}]
            """#
        let client = try #require(AgentClient(
            host: "pc", port: 47830, token: "t", http: FakeHTTPClient { _ in (200, Data(json.utf8)) }))

        let games = try await client.games()

        #expect(games.map(\.install) == [
            InstallState(installed: true, sizeOnDisk: 1024, updatePending: true),
            InstallState(installed: false),
            InstallState(installed: true), // older agent: listed means installed
        ])
    }

    @Test func installPostsAppID() async throws {
        let http = FakeHTTPClient { _ in (202, Data()) }
        let client = try #require(AgentClient(host: "pc", port: 47830, token: "t", http: http))

        try await client.install(appID: 1086940)

        let request = try #require(http.requests.first)
        #expect(request.url?.absoluteString == "http://pc:47830/install")
        #expect(request.httpMethod == "POST")
        #expect(request.httpBody == Data(#"{"appId":1086940}"#.utf8))
    }

    @Test func installOnOldAgentThrows404() async throws {
        let client = try #require(AgentClient(
            host: "pc", port: 47830, token: "t", http: FakeHTTPClient { _ in (404, Data()) }))
        await #expect(throws: SteamBarError.httpStatus(404)) { try await client.install(appID: 1) }
    }
}
