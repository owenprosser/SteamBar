import DeskHardware
import Foundation
import Observation

/// Everything AppModel talks to, so tests can substitute fakes.
public struct AppEnvironment {
    public var defaults: UserDefaults
    public var secrets: any SecretStore
    public var http: any HTTPClient
    public var gameCache: GameCache
    public var iconCache: IconCache
    public var waker: any WakeSending
    public var display: any DisplaySwitching
    public var hosts: any HostSwitching
    public var sleep: @Sendable (Duration) async throws -> Void
    /// Shows a user notification (failures only).
    public var notify: @MainActor (String) -> Void
    /// Where the browser's detail pane caches achievements, store info and artwork.
    public var detailsDirectory: URL

    public init(
        defaults: UserDefaults, secrets: any SecretStore, http: any HTTPClient, gameCache: GameCache,
        iconCache: IconCache, waker: any WakeSending, display: any DisplaySwitching, hosts: any HostSwitching,
        sleep: @escaping @Sendable (Duration) async throws -> Void, notify: @escaping @MainActor (String) -> Void,
        detailsDirectory: URL = CacheLocation.directory.appending(path: "details")
    ) {
        self.defaults = defaults
        self.secrets = secrets
        self.http = http
        self.gameCache = gameCache
        self.iconCache = iconCache
        self.waker = waker
        self.display = display
        self.hosts = hosts
        self.sleep = sleep
        self.notify = notify
        self.detailsDirectory = detailsDirectory
    }
}

/// State behind the menu and the Settings window.
@MainActor
@Observable
public final class AppModel {
    /// Every game in the library, most recently played first.
    public private(set) var games: [Game]
    /// The menu's recently played games.
    public var menuGames: [Game] { GameMerger.recent(from: games) }

    /// Whether a PC host and agent token are set, so Play and Install on PC can reach the agent.
    public var isPCConfigured: Bool { agent(for: settings) != nil }
    public private(set) var icons: [Int: Data] = [:]
    public private(set) var status = "PC: Unknown"
    public private(set) var isBusy = false

    @ObservationIgnored private let environment: AppEnvironment
    @ObservationIgnored private let detailsLoader: GameDetailsLoader
    @ObservationIgnored private var loadedDetails: [Int: GameDetails] = [:]
    @ObservationIgnored private var isRefreshing = false
    /// Whether the last refresh reached the agent, so icon lookups only fall back to it while it's up.
    @ObservationIgnored private var agentIsOnline = false
    /// Secrets read once at launch. A Keychain read can block on an access prompt, which must
    /// not happen on every refresh or while the menu is open.
    @ObservationIgnored private var secrets: [SecretAccount: String]

    public init(environment: AppEnvironment) {
        self.environment = environment
        detailsLoader = GameDetailsLoader(directory: environment.detailsDirectory, http: environment.http)
        games = environment.gameCache.load()
        secrets = Dictionary(uniqueKeysWithValues: SecretAccount.allCases.map {
            ($0, environment.secrets.string(for: $0.rawValue) ?? "")
        })
    }

    public var settings: AppSettings { AppSettings.load(from: environment.defaults) }

    /// Trimmed, since pasted keys and tokens often carry a stray space or newline.
    public func secret(_ account: SecretAccount) -> String {
        (secrets[account] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func setSecret(_ value: String, for account: SecretAccount) {
        secrets[account] = value
        do {
            try environment.secrets.set(value, for: account.rawValue)
        } catch {
            status = "Couldn't save to Keychain: \(error.localizedDescription)"
        }
    }

    /// Reloads the game list from the agent and Steam, keeping the cached list if neither answers.
    /// Skipped while a launch or another refresh is running.
    public func refresh() async {
        guard !isBusy, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let settings = settings
        let agent = agent(for: settings)

        var agentGames: [Game]?
        var onlineAgent: AgentClient?
        if let agent {
            do {
                let pcStatus = try await agent.status()
                onlineAgent = agent
                status = "PC: Online (\(pcStatus.hostname))"
                agentGames = try? await agent.games()
            } catch is URLError {
                status = "PC: Offline"
            } catch {
                status = "PC: Error (\(error.localizedDescription))"
            }
        } else {
            status = "PC: Not set up"
        }
        let webGames = try? await steam(for: settings)?.ownedGames()

        if agentGames != nil || webGames != nil {
            games = GameMerger.library(agent: agentGames, web: webGames, previous: games)
            try? environment.gameCache.save(games)
        }
        agentIsOnline = onlineAgent != nil
        for game in menuGames {
            await loadIcon(for: game)
        }
    }

    /// Loads a game's icon into `icons` unless it's there already.
    public func loadIcon(for game: Game) async {
        guard icons[game.appID] == nil else { return }
        let agent = agentIsOnline ? agent(for: settings) : nil
        icons[game.appID] = await environment.iconCache.iconData(for: game, agent: agent)
    }

    public func launch(_ game: Game) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let settings = settings
        guard let agent = agent(for: settings) else {
            return fail("Launch failed: \(SteamBarError.notConfigured("PC host or agent token").localizedDescription)")
        }
        let controller = deskController(agent: agent, settings: settings)
        do {
            let failures = try await controller.launch(appID: game.appID, target: settings.target(for: .pc)) {
                @MainActor [weak self] phase in
                self?.status = phase.statusText(gameName: game.name)
            }
            report(failures, success: "Playing \(game.name) on PC")
        } catch {
            fail("Launch failed: \(error.localizedDescription)")
        }
    }

    /// Opens Steam's install dialog on the PC; the desk stays with the Mac.
    public func install(_ game: Game) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let settings = settings
        guard let agent = agent(for: settings) else {
            return fail("Install failed: \(SteamBarError.notConfigured("PC host or agent token").localizedDescription)")
        }
        do {
            try await deskController(agent: agent, settings: settings).install(appID: game.appID) {
                @MainActor [weak self] phase in
                self?.status = phase.statusText(gameName: game.name)
            }
            status = "Install started on PC — confirm in Steam on the PC."
        } catch SteamBarError.httpStatus(404) {
            fail("Update the PC agent to install games.")
        } catch {
            fail("Install failed: \(error.localizedDescription)")
        }
    }

    /// Menu › Switch Desk to PC: moves the display, keyboard and mouse to the PC without launching anything.
    public func switchDeskToPC() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let display = environment.display
        let hosts = environment.hosts
        let target = settings.target(for: .pc)
        let failures = await Task.detached {
            DeskController.switchDesk(display: display, hosts: hosts, to: target)
        }.value
        report(failures, success: "Desk switched to PC")
    }

    /// Settings › PC › Connect: checks the agent and stores its MAC address for Wake-on-LAN.
    public func connect() async -> String {
        guard let agent = agent(for: settings) else { return "Enter the PC host and generate a token first." }
        do {
            let pcStatus = try await agent.status()
            environment.defaults.set(pcStatus.macAddress, forKey: DefaultsKey.macAddress)
            await refresh()
            return "Connected to \(pcStatus.hostname)"
        } catch {
            return "Couldn't connect: \(error.localizedDescription)"
        }
    }

    /// Settings › Steam › Test.
    public func testSteam() async -> String {
        guard let steam = steam(for: settings) else { return "Enter an API key and SteamID64 first." }
        do {
            let owned = try await steam.ownedGames()
            await refresh()
            return "Found \(owned.count) \(owned.count == 1 ? "game" : "games")."
        } catch {
            return "Steam request failed: \(error.localizedDescription)"
        }
    }

    private func agent(for settings: AppSettings) -> AgentClient? {
        let token = secret(.agentToken)
        guard !token.isEmpty else { return nil }
        return AgentClient(host: settings.agentHost, port: settings.agentPort, token: token, http: environment.http)
    }

    private func steam(for settings: AppSettings) -> SteamWebAPI? {
        let key = secret(.steamAPIKey)
        let steamID = settings.steamID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !steamID.isEmpty else { return nil }
        return SteamWebAPI(http: environment.http, apiKey: key, steamID: steamID)
    }

    /// The browser's detail pane data for one game.
    public func details(for game: Game) async -> GameDetails {
        let settings = settings
        let details = await detailsLoader.details(
            appID: game.appID, steam: steam(for: settings), artworkStyle: settings.artworkStyle)
        // Keep only complete results, so a failed section is retried next time the game is selected.
        if case .success = details.achievements, case .success = details.store {
            loadedDetails[game.appID] = details
        }
        return details
    }

    /// Details already loaded this session, so a game shown before appears without a reload.
    public func cachedDetails(for game: Game) -> GameDetails? {
        loadedDetails[game.appID].flatMap { $0.artworkStyle == settings.artworkStyle ? $0 : nil }
    }

    /// One game's image in a given style, for Settings' artwork preview.
    public func artwork(for game: Game, style: ArtworkStyle) async -> Data? {
        await detailsLoader.artwork(appID: game.appID, style: style)
    }

    public func achievementIcon(_ url: URL, appID: Int) async -> Data? {
        await detailsLoader.achievementIcon(url, appID: appID)
    }

    private func report(_ failures: [DeskSwitchFailure], success: String) {
        if failures.isEmpty {
            status = success
        } else {
            fail("Desk switch incomplete — " + failures.map(\.message).joined(separator: "; "))
        }
    }

    private func deskController(agent: AgentClient, settings: AppSettings) -> DeskController {
        DeskController(
            agent: agent, waker: environment.waker, display: environment.display, hosts: environment.hosts,
            macAddress: MACAddress(settings.macAddress), sleep: environment.sleep)
    }

    private func fail(_ message: String) {
        status = message
        environment.notify(message)
    }
}
