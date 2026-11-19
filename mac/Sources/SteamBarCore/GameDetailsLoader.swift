import CryptoKit
import Foundation

/// Everything the browser's detail pane shows beyond the library entry. Each section loads and fails
/// on its own; `.success(nil)` means the game has no achievements or no store page.
public struct GameDetails: Sendable {
    public var achievements: Result<AchievementSummary?, any Error>
    public var store: Result<StoreDetails?, any Error>
    /// The library hero banner; nil if the game has none or it can't be loaded.
    public var artwork: Data?
}

/// Loads a game's details on demand and keeps them in `directory/<appID>/`, so a game shows again
/// without requests (and while offline) once it has been viewed. When the cache grows past
/// `sizeLimit`, the games viewed least recently are removed.
public actor GameDetailsLoader {
    /// Unlocks change as you play; Steam reports them within a minute or so.
    public static let playerMaxAge: TimeInterval = 120
    public static let staticMaxAge: TimeInterval = 604_800
    /// How often to ask Steam whether a game's artwork has changed.
    public static let artworkLookupMaxAge: TimeInterval = 86_400
    public static let defaultSizeLimit = 200 * 1024 * 1024

    private let directory: URL
    private let http: any HTTPClient
    private let now: @Sendable () -> Date
    private let sizeLimit: Int
    private var inFlight: [Int: Task<GameDetails, Never>] = [:]
    /// The size check walks every cached game, so it runs on the first load and then every 20th.
    private var loadsUntilSizeCheck = 0

    public init(
        directory: URL, http: any HTTPClient, now: @escaping @Sendable () -> Date = Date.init,
        sizeLimit: Int = defaultSizeLimit
    ) {
        self.directory = directory
        self.http = http
        self.now = now
        self.sizeLimit = sizeLimit
    }

    /// `steam` is nil when no API key or SteamID is set.
    public func details(appID: Int, steam: SteamWebAPI?) async -> GameDetails {
        if let loading = inFlight[appID] { return await loading.value }
        let task = Task { await load(appID: appID, steam: steam) }
        inFlight[appID] = task
        let details = await task.value
        inFlight[appID] = nil
        markUsed(appID)
        if loadsUntilSizeCheck == 0 {
            removeLeastRecentlyUsed(keeping: appID)
            loadsUntilSizeCheck = 20
        }
        loadsUntilSizeCheck -= 1
        return details
    }

    public func achievementIcon(_ url: URL, appID: Int) async -> Data? {
        await image(at: url, cachedAs: "\(appID)/icons/\(url.lastPathComponent)", maxAge: Self.staticMaxAge)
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
        let artwork = await loadArtwork(appID: appID)
        return GameDetails(achievements: achievements, store: store, artwork: artwork)
    }

    /// The hero image, cached under a name derived from its URL. The URL changes when Steam updates
    /// the art, so a cached file never goes stale; the lookup is repeated daily to notice changes.
    private func loadArtwork(appID: Int) async -> Data? {
        let lookup = try? await cached("artwork.json", appID: appID, maxAge: Self.artworkLookupMaxAge) {
            ArtworkCache(url: try await SteamStore(http: http).heroURL(appID: appID))
        }
        guard let url = lookup?.url else { return nil }
        let name = "artwork-" + SHA256.hash(data: Data(url.absoluteString.utf8))
            .prefix(8).map { String(format: "%02x", $0) }.joined() + ".img"
        guard let data = await image(at: url, cachedAs: "\(appID)/\(name)", maxAge: .infinity) else { return nil }
        // Drop the previous version's file once the new one is in.
        let folder = directory.appending(path: String(appID))
        for old in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        where old.hasPrefix("artwork-") && old.hasSuffix(".img") && old != name {
            try? FileManager.default.removeItem(at: folder.appending(path: old))
        }
        return data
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

    /// The image's bytes, cached for `maxAge`; an expired copy if the download fails.
    private func image(at url: URL, cachedAs path: String, maxAge: TimeInterval) async -> Data? {
        let file = directory.appending(path: path)
        let stored = try? Data(contentsOf: file)
        if let stored, age(of: file) < maxAge { return stored }
        if let (data, response) = try? await http.send(URLRequest(url: url, timeoutInterval: 15)),
           response.statusCode == 200 {
            write(data, to: file)
            return data
        }
        return stored
    }

    /// Records the game as just viewed, in its folder's modification date.
    private func markUsed(_ appID: Int) {
        try? FileManager.default.setAttributes(
            [.modificationDate: now()], ofItemAtPath: directory.appending(path: String(appID)).path)
    }

    /// While the cache is over `sizeLimit`, removes the folders of the games viewed least recently,
    /// never the one just shown.
    private func removeLeastRecentlyUsed(keeping appID: Int) {
        let fileManager = FileManager.default
        guard let folders = try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let games = folders.map { folder in
            (folder: folder,
             used: (try? folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                ?? .distantPast,
             size: size(of: folder))
        }
        var total = games.reduce(0) { $0 + $1.size }
        for game in games.sorted(by: { $0.used < $1.used }) where total > sizeLimit {
            guard game.folder.lastPathComponent != String(appID) else { continue }
            try? fileManager.removeItem(at: game.folder)
            total -= game.size
        }
    }

    private func size(of folder: URL) -> Int {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        return (files?.allObjects as? [URL] ?? []).reduce(0) { total, file in
            total + ((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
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

/// Wrappers so "no stats" / "no store page" / "no artwork" (nil) can be cached too.
private struct PlayerCache: Codable, Sendable {
    var unlocked: [String: Date]?
}

private struct StoreCache: Codable, Sendable {
    var details: StoreDetails?
}

private struct ArtworkCache: Codable, Sendable {
    var url: URL?
}
