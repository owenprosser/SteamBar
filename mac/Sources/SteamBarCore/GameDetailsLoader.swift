import Foundation

/// Everything the browser's detail pane shows beyond the library entry. Each section loads and fails
/// on its own; `.success(nil)` means the game has no achievements or no store page.
public struct GameDetails: Sendable {
    public var achievements: Result<AchievementSummary?, any Error>
    public var store: Result<StoreDetails?, any Error>
    /// Hero or header artwork; nil if neither loads.
    public var artwork: Data?
}

/// Loads a game's details on demand and keeps them in `directory/<appID>/`, so a game shows again
/// without requests (and while offline) once it has been viewed.
public actor GameDetailsLoader {
    public static let playerMaxAge: TimeInterval = 86_400
    public static let staticMaxAge: TimeInterval = 604_800

    private let directory: URL
    private let http: any HTTPClient
    private let now: @Sendable () -> Date
    private var inFlight: [Int: Task<GameDetails, Never>] = [:]

    public init(directory: URL, http: any HTTPClient, now: @escaping @Sendable () -> Date = Date.init) {
        self.directory = directory
        self.http = http
        self.now = now
    }

    /// `steam` is nil when no API key or SteamID is set.
    public func details(appID: Int, steam: SteamWebAPI?) async -> GameDetails {
        if let loading = inFlight[appID] { return await loading.value }
        let task = Task { await load(appID: appID, steam: steam) }
        inFlight[appID] = task
        let details = await task.value
        inFlight[appID] = nil
        return details
    }

    public func achievementIcon(_ url: URL, appID: Int) async -> Data? {
        await image(from: [url], cachedAs: "\(appID)/icons/\(url.lastPathComponent)")
    }

    private func load(appID: Int, steam: SteamWebAPI?) async -> GameDetails {
        let achievements = await loadAchievements(appID: appID, steam: steam)
        let store: Result<StoreDetails?, any Error>
        do {
            store = .success(try await cached("store.json", appID: appID, maxAge: Self.staticMaxAge) {
                StoreCache(details: try await SteamStore(http: http).appDetails(appID: appID))
            }.details)
        } catch {
            store = .failure(error)
        }
        let artwork = await image(from: SteamStore.artworkURLs(appID: appID), cachedAs: "\(appID)/artwork.img")
        return GameDetails(achievements: achievements, store: store, artwork: artwork)
    }

    private func loadAchievements(appID: Int, steam: SteamWebAPI?) async -> Result<AchievementSummary?, any Error> {
        guard let steam else { return .failure(SteamBarError.notConfigured("Steam API key or SteamID")) }
        do {
            let unlocked = try await cached("player.json", appID: appID, maxAge: Self.playerMaxAge) {
                PlayerCache(unlocked: try await steam.playerAchievements(appID: appID))
            }.unlocked
            guard unlocked != nil else { return .success(nil) }
            let schema = try await cached("schema.json", appID: appID, maxAge: Self.staticMaxAge) {
                try await steam.achievementSchema(appID: appID)
            }
            // Rarity is optional decoration: without it the section still shows.
            let percentages = (try? await cached("percentages.json", appID: appID, maxAge: Self.staticMaxAge) {
                try await steam.globalAchievementPercentages(appID: appID)
            }) ?? [:]
            return .success(AchievementSummary.build(schema: schema, unlocked: unlocked, percentages: percentages))
        } catch {
            return .failure(error)
        }
    }

    /// The cached value if younger than `maxAge`, else a fresh one (cached); if fetching fails,
    /// an expired cached value; with none, the fetch error.
    private func cached<Value: Codable & Sendable>(
        _ name: String, appID: Int, maxAge: TimeInterval, fetch: () async throws -> Value
    ) async throws -> Value {
        let file = directory.appending(path: "\(appID)/\(name)")
        let stored = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
        if let stored, age(of: file) < maxAge { return stored }
        do {
            let value = try await fetch()
            if let data = try? JSONEncoder().encode(value) { write(data, to: file) }
            return value
        } catch {
            if let stored { return stored }
            throw error
        }
    }

    /// Bytes from the first URL answering 200, cached for `staticMaxAge`; an expired copy if none answers.
    private func image(from urls: [URL], cachedAs path: String) async -> Data? {
        let file = directory.appending(path: path)
        let stored = try? Data(contentsOf: file)
        if let stored, age(of: file) < Self.staticMaxAge { return stored }
        for url in urls {
            if let (data, response) = try? await http.send(URLRequest(url: url, timeoutInterval: 15)),
               response.statusCode == 200 {
                write(data, to: file)
                return data
            }
        }
        return stored
    }

    private func age(of file: URL) -> TimeInterval {
        guard let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return .infinity }
        return now().timeIntervalSince(modified)
    }

    private func write(_ data: Data, to file: URL) {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

/// Wrappers so "no stats" / "no store page" (nil) can be cached too.
private struct PlayerCache: Codable, Sendable {
    var unlocked: [String: Date]?
}

private struct StoreCache: Codable, Sendable {
    var details: StoreDetails?
}
