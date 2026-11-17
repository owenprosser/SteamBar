import Foundation

public enum GameMerger {
    public static let menuLimit = 10

    /// Combines the agent's list (installed games, authoritative names) with the Web API's
    /// (works while the PC is off, has icon URLs) into the menu's recently-played list.
    public static func merge(agent: [Game]?, web: [Game]?, limit: Int = menuLimit) -> [Game] {
        var byID = Dictionary((web ?? []).map { ($0.appID, $0) }, uniquingKeysWith: { first, _ in first })
        for agentGame in agent ?? [] {
            guard var merged = byID[agentGame.appID] else {
                byID[agentGame.appID] = agentGame
                continue
            }
            merged.name = agentGame.name
            merged.lastPlayed = [merged.lastPlayed, agentGame.lastPlayed].compactMap { $0 }.max()
            merged.iconURL = agentGame.iconURL ?? merged.iconURL
            byID[agentGame.appID] = merged
        }
        return byID.values
            .filter { $0.lastPlayed != nil }
            .sorted { lhs, rhs in
                lhs.lastPlayed == rhs.lastPlayed ? lhs.name < rhs.name : lhs.lastPlayed! > rhs.lastPlayed!
            }
            .prefix(limit)
            .map { $0 }
    }
}

/// Last merged list on disk, so the menu has games while the PC and network are unavailable.
public struct GameCache: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() -> [Game] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([Game].self, from: data)) ?? []
    }

    public func save(_ games: [Game]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(games).write(to: fileURL, options: .atomic)
    }
}

public enum CacheLocation {
    /// `~/Library/Caches/SteamBar`
    public static var directory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "SteamBar")
    }
}
