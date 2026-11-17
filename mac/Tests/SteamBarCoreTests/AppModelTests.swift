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

    func model(http: any HTTPClient = fullHTTP) -> AppModel {
        let notifications = notifications
        return AppModel(environment: AppEnvironment(
            defaults: defaults, secrets: secrets, http: http, gameCache: cache,
            iconCache: IconCache(directory: makeTemporaryDirectory(), http: http),
            waker: FakeWaker(), display: display, hosts: hosts,
            sleep: { _ in },
            notify: { message in notifications.withValue { $0.append(message) } }))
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

    @Test func connectStoresMACAddress() async throws {
        let fixture = Fixture()
        try fixture.configureAgent()

        let message = await fixture.model().connect()

        #expect(message == "Connected to GAMING-PC")
        #expect(fixture.defaults.string(forKey: DefaultsKey.macAddress) == "AA:BB:CC:DD:EE:FF")
    }

    @Test func connectNeedsHostAndToken() async {
        #expect(await Fixture().model().connect() == "Enter the PC host and generate a token first.")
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
    }

    @Test func testSteamReportsCount() async throws {
        let fixture = Fixture()
        try fixture.configureSteam()
        #expect(await fixture.model().testSteam() == "Found 1 games.")
    }
}
