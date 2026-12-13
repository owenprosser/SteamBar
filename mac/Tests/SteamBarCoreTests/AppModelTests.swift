import DeskHardware
import Foundation
import Testing
@testable import SteamBarCore

private let steamJSON = """
    {"response":{"games":[{"appid":1145350,"name":"Hades II","img_icon_url":"abc","rtime_last_played":1763380000}]}}
    """
private let statusJSON = """
    {"online":true,"hostname":"GAMING-PC","macAddress":"AA:BB:CC:DD:EE:FF","steamRunning":true,"runningAppId":1145350}
    """
private let agentGamesJSON = #"[{"appId":1145350,"name":"Hades II","lastPlayed":1763390000,"installed":true}]"#

/// Answers both the Steam Web API and the agent; the CDN icon 404s.
private let fullHTTP = FakeHTTPClient { request in
    switch (request.url?.host, request.url?.path) {
    case ("api.steampowered.com", _): (200, Data(steamJSON.utf8))
    case (_, "/status"): (200, Data(statusJSON.utf8))
    case (_, "/games"): (200, Data(agentGamesJSON.utf8))
    case (_, "/launch"): (202, Data())
    case (_, "/install"): (202, Data())
    case (_, "/games/1145350/icon"): (200, Data([0x01]))
    default: (404, Data())
    }
}

@MainActor
private struct Fixture {
    let defaults = makeDefaults()
    let secrets = InMemorySecretStore()
    let cache = GameCache(fileURL: makeTemporaryDirectory().appending(path: "games.json"))
    let display = FakeDisplay()
    let hosts = FakeHosts()
    let notifications = Locked<[String]>([])

    func model(
        http: any HTTPClient = fullHTTP, sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in }
    ) -> AppModel {
        let notifications = notifications
        return AppModel(environment: AppEnvironment(
            defaults: defaults, secrets: secrets, http: http, gameCache: cache,
            iconCache: IconCache(directory: makeTemporaryDirectory(), http: http),
            waker: FakeWaker(), display: display, hosts: hosts,
            sleep: sleep,
            notify: { message in notifications.withValue { $0.append(message) } },
            detailsDirectory: makeTemporaryDirectory()))
    }

    func configureSteam() throws {
        defaults.set("7656", forKey: DefaultsKey.steamID)
        try secrets.set("KEY", for: SecretAccount.steamAPIKey.rawValue)
    }

    func configureAgent() throws {
        defaults.set("pc", forKey: DefaultsKey.agentHost)
        try secrets.set("token", for: SecretAccount.agentToken.rawValue)
    }
}

@MainActor
struct AppModelTests {
    @Test func libraryHoldsEveryGameMenuShowsRecentTen() async throws {
        let fixture = Fixture()
        try fixture.configureSteam()
        let entries = (1...12).map { #"{"appid":\#($0),"name":"G\#($0)","img_icon_url":"i\#($0)","rtime_last_played":\#($0 * 100)}"# }
            + [#"{"appid":99,"name":"Never","img_icon_url":"n","rtime_last_played":0}"#]
        let json = #"{"response":{"games":["# + entries.joined(separator: ",") + "]}}"
        let http = FakeHTTPClient { request in
            request.url?.host == "api.steampowered.com" ? (200, Data(json.utf8)) : (200, Data([0x01]))
        }
        let model = fixture.model(http: http)

        await model.refresh()

        #expect(model.games.count == 13)
        #expect(model.menuGames.count == 10)
        #expect(model.icons.count == 10) // only the menu's icons load during refresh

        await model.loadIcon(for: model.games.last!)
        #expect(model.icons[99] == Data([0x01]))
    }

    @Test func refreshFromSteamOnly() async throws {
        let fixture = Fixture()
        try fixture.configureSteam()
        let model = fixture.model()

        await model.refresh()

        #expect(model.games.map(\.name) == ["Hades II"])
        #expect(model.status == "PC: Not set up")
        #expect(fixture.cache.load() == model.games)
        #expect(model.icons.isEmpty) // CDN 404, no agent
    }

    @Test func refreshFromAgentAddsIconsAndStatus() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()
        let model = fixture.model()

        await model.refresh()

        #expect(model.status == "PC: Online (GAMING-PC)")
        #expect(model.games.first?.lastPlayed == Date(timeIntervalSince1970: 1763390000))
        #expect(model.icons[1145350] == Data([0x01]))
    }

    @Test func keepsCachedGamesWhenNothingAnswers() async throws {
        let fixture = Fixture()
        let cached = [Game(appID: 1, name: "Cached", lastPlayed: Date(timeIntervalSince1970: 1), iconURL: nil)]
        try fixture.cache.save(cached)
        try fixture.configureAgent()
        let model = fixture.model(http: FakeHTTPClient { _ in throw URLError(.cannotConnectToHost) })

        #expect(model.games == cached)
        await model.refresh()

        #expect(model.games == cached)
        #expect(model.status == "PC: Offline")
    }

    @Test func nonNetworkStatusFailureShowsError() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()
        let http = FakeHTTPClient { _ in (200, Data("not json".utf8)) }
        let model = fixture.model(http: http)

        await model.refresh()

        #expect(model.status.hasPrefix("PC: Error ("))
    }

    @Test func concurrentRefreshDoesNotDoubleFetch() async throws {
        let fixture = Fixture()
        try fixture.configureSteam()
        let http = FakeHTTPClient { _ in (200, Data(steamJSON.utf8)) }
        let model = fixture.model(http: http)

        async let first: Void = model.refresh()
        async let second: Void = model.refresh()
        _ = await (first, second)

        #expect(http.requests.filter { $0.url?.host == "api.steampowered.com" }.count == 1)
    }

    @Test func refreshDuringLaunchLeavesLaunchStatusAlone() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()
        try fixture.configureSteam()
        let statusCalls = Locked(0)
        let http = FakeHTTPClient { request in
            switch (request.url?.host, request.url?.path) {
            case ("api.steampowered.com", _): return (200, Data(steamJSON.utf8))
            case (_, "/status"):
                // 1: initial check, 2: first poll (game not running yet), 3+: game running.
                let call = statusCalls.withValue { $0 += 1; return $0 }
                let running = call >= 3 ? "1145350" : "null"
                return (200, Data(statusJSON.replacingOccurrences(of: "1145350", with: running).utf8))
            default: return (202, Data())
            }
        }
        let box = Locked<AppModel?>(nil)
        let model = fixture.model(http: http, sleep: { _ in await box.current?.refresh() })
        box.withValue { $0 = model }

        await model.launch(Game(appID: 1145350, name: "Hades II", lastPlayed: nil, iconURL: nil))

        #expect(model.status == "Playing Hades II on PC")
        #expect(statusCalls.current == 3)
        #expect(http.requests.allSatisfy { $0.url?.host != "api.steampowered.com" })
    }

    @Test func connectStoresMACAddress() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()

        let message = await fixture.model().connect()

        #expect(message == "Connected to GAMING-PC")
        #expect(fixture.defaults.string(forKey: DefaultsKey.macAddress) == "AA:BB:CC:DD:EE:FF")
    }

    @Test func pcIsConfiguredOnceHostAndTokenAreSet() throws {
        let fixture = Fixture()
        #expect(!fixture.model().isPCConfigured)

        try fixture.configureAgent()

        #expect(fixture.model().isPCConfigured)
    }

    @Test func connectNeedsHostAndToken() async {
        #expect(await Fixture().model().connect() == "Enter the PC host and generate a token first.")
    }

    @Test func installStartsOnPCAndLeavesDeskAlone() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()
        let model = fixture.model()

        await model.install(Game(appID: 1086940, name: "Baldur's Gate 3", lastPlayed: nil, iconURL: nil))

        #expect(model.status == "Install started on PC — confirm in Steam on the PC.")
        #expect(fixture.display.inputs.current.isEmpty)
        #expect(fixture.notifications.current.isEmpty)
    }

    @Test func installOnOldAgentAsksForUpdate() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()
        let http = FakeHTTPClient { request in
            request.url?.path == "/status" ? (200, Data(statusJSON.utf8)) : (404, Data())
        }

        let model = fixture.model(http: http)
        await model.install(Game(appID: 1, name: "A", lastPlayed: nil, iconURL: nil))

        #expect(model.status == "Update the PC agent to install games.")
        #expect(fixture.notifications.current == [model.status])
    }

    @Test func launchSwitchesDeskToPC() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()
        let model = fixture.model()
        let game = Game(appID: 1145350, name: "Hades II", lastPlayed: nil, iconURL: nil)

        await model.launch(game)

        #expect(model.status == "Playing Hades II on PC")
        #expect(fixture.display.inputs.current == [UInt16(AppSettings.defaultPCInput)])
        #expect(fixture.hosts.switches.current == [DeviceTarget(productID: 0xB35B, channel: 2)])
        #expect(!model.isBusy)
    }

    @Test func launchWithoutSetupFailsAndNotifies() async {
        let fixture = Fixture()
        let model = fixture.model()

        await model.launch(Game(appID: 1, name: "A", lastPlayed: nil, iconURL: nil))

        #expect(model.status == "Launch failed: PC host or agent token is not set in Settings.")
        #expect(fixture.notifications.current == [model.status])
    }

    @Test func manualSwitchReportsResult() async {
        let fixture = Fixture()
        let model = fixture.model()

        await model.switchDeskToPC()

        #expect(model.status == "Desk switched to PC")
        #expect(fixture.display.inputs.current == [UInt16(AppSettings.defaultPCInput)])
        #expect(!model.isBusy)
    }

    @Test func manualSwitchRunsOffTheMainThread() async {
        let fixture = Fixture()

        await fixture.model().switchDeskToPC()

        #expect(fixture.display.ranOnMainThread.current == [false])
        #expect(fixture.hosts.ranOnMainThread.current == [false])
    }

    @Test func launchSwitchesDeskOffTheMainThread() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()

        await fixture.model().launch(Game(appID: 1145350, name: "Hades II", lastPlayed: nil, iconURL: nil))

        #expect(fixture.display.ranOnMainThread.current == [false])
        #expect(fixture.hosts.ranOnMainThread.current == [false])
    }

    @Test func keychainIsReadOnceAtLaunchNotOnEveryRefresh() async throws {
        let counting = CountingSecretStore([.steamAPIKey: "KEY", .agentToken: "token"])
        let defaults = makeDefaults()
        defaults.set("7656", forKey: DefaultsKey.steamID)
        defaults.set("pc", forKey: DefaultsKey.agentHost)
        let model = AppModel(environment: AppEnvironment(
            defaults: defaults, secrets: counting, http: fullHTTP,
            gameCache: GameCache(fileURL: makeTemporaryDirectory().appending(path: "games.json")),
            iconCache: IconCache(directory: makeTemporaryDirectory(), http: fullHTTP),
            waker: FakeWaker(), display: FakeDisplay(), hosts: FakeHosts(),
            sleep: { _ in }, notify: { _ in }))
        let readsAtLaunch = counting.reads.current

        await model.refresh()
        await model.refresh()
        _ = await model.testSteam()
        _ = await model.connect()

        #expect(readsAtLaunch == 2)
        #expect(counting.reads.current == readsAtLaunch)

        model.setSecret("NEW", for: .steamAPIKey)
        #expect(model.secret(.steamAPIKey) == "NEW")
        #expect(counting.reads.current == readsAtLaunch)
    }

    @Test func pastedSecretsAreTrimmedBeforeUse() async throws {
        let fixture = Fixture()
        fixture.defaults.set("7656", forKey: DefaultsKey.steamID)
        try fixture.secrets.set(" KEY\n", for: SecretAccount.steamAPIKey.rawValue)
        fixture.defaults.set("pc", forKey: DefaultsKey.agentHost)
        try fixture.secrets.set("token \n", for: SecretAccount.agentToken.rawValue)
        let http = FakeHTTPClient { request in
            switch (request.url?.host, request.url?.path) {
            case ("api.steampowered.com", _): (200, Data(steamJSON.utf8))
            case (_, "/status"): (200, Data(statusJSON.utf8))
            default: (404, Data())
            }
        }

        _ = await fixture.model(http: http).testSteam()

        let steamRequest = try #require(http.requests.first { $0.url?.host == "api.steampowered.com" })
        let query = URLComponents(url: try #require(steamRequest.url), resolvingAgainstBaseURL: false)?.queryItems
        #expect(query?.first { $0.name == "key" }?.value == "KEY")
        let statusRequest = try #require(http.requests.first { $0.url?.path == "/status" })
        #expect(statusRequest.value(forHTTPHeaderField: "Authorization") == "Bearer token")
    }

    @Test func testSteamReportsCount() async throws {
        let fixture = Fixture()
        try fixture.configureSteam()
        #expect(await fixture.model().testSteam() == "Found 1 game.")
    }

    @Test func loadedDetailsAreKeptForTheSession() async throws {
        let fixture = Fixture()
        try fixture.configureSteam()
        let http = FakeHTTPClient { request in
            switch request.url?.path ?? "" {
            case let path where path.contains("GetPlayerAchievements"):
                (400, Data(#"{"playerstats":{"error":"Requested app has no stats","success":false}}"#.utf8))
            case "/api/appdetails": (200, Data(appDetailsJSON.utf8))
            default: (404, Data())
            }
        }
        let model = fixture.model(http: http)
        let game = Game(appID: 1145350, name: "Hades II", lastPlayed: nil, iconURL: nil)
        #expect(model.cachedDetails(for: game) == nil)

        _ = await model.details(for: game)

        let cached = try #require(model.cachedDetails(for: game))
        #expect(try cached.store.get()?.developers == ["Supergiant Games"])
    }

    @Test func failedDetailsAreNotKept() async throws {
        let fixture = Fixture()
        let model = fixture.model(http: FakeHTTPClient { _ in throw URLError(.notConnectedToInternet) })
        let game = Game(appID: 1, name: "A", lastPlayed: nil, iconURL: nil)

        _ = await model.details(for: game)

        #expect(model.cachedDetails(for: game) == nil)
    }
}
