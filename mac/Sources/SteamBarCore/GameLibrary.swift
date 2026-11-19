import Foundation

public enum GameMerger {
    public static let menuLimit = 10

    /// Every game from the Web API (or, when it didn't answer, `previous`) and the agent. The agent
    /// wins for names and install state; when it didn't answer, install states carry over from `previous`.
    /// Agent-only games never played (Steam tools) are left out.
    public static func library(agent: [Game]?, web: [Game]?, previous: [Game]) -> [Game] {
        var byID = Dictionary((web ?? previous).map { ($0.appID, $0) }, uniquingKeysWith: { first, _ in first })
        if let agent {
            for id in byID.keys { byID[id]?.install = .notInstalled }
            for agentGame in agent {
                guard var merged = byID[agentGame.appID] else {
                    if agentGame.lastPlayed != nil { byID[agentGame.appID] = agentGame }
                    continue
                }
                merged.name = agentGame.name
                merged.lastPlayed = [merged.lastPlayed, agentGame.lastPlayed].compactMap { $0 }.max()
                merged.iconURL = agentGame.iconURL ?? merged.iconURL
                merged.install = agentGame.install
                byID[agentGame.appID] = merged
            }
        } else {
            let previousByID = Dictionary(previous.map { ($0.appID, $0) }, uniquingKeysWith: { first, _ in first })
            for id in byID.keys { byID[id]?.install = previousByID[id]?.install }
        }
        return byID.values.sorted(by: mostRecentFirst)
    }

    /// The menu's list: played games only, most recent first.
    public static func recent(from library: [Game], limit: Int = menuLimit) -> [Game] {
        Array(library.filter { $0.lastPlayed != nil }.sorted(by: mostRecentFirst).prefix(limit))
    }

    /// Played before never played, newer first; ties and never-played games by name.
    public static func mostRecentFirst(_ lhs: Game, _ rhs: Game) -> Bool {
        switch (lhs.lastPlayed, rhs.lastPlayed) {
        case let (left?, right?) where left != right: left > right
        case (.some, nil): true
        case (nil, .some): false
        default: lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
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
