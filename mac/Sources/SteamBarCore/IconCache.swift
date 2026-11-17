import Foundation

/// Game icon bytes, kept on disk so icons still show while the PC is off.
public actor IconCache {
    private let directory: URL
    private let http: any HTTPClient

    public init(directory: URL, http: any HTTPClient) {
        self.directory = directory
        self.http = http
    }

    /// Cached bytes, else the Steam CDN icon, else the agent's icon; nil if none is reachable.
    public func iconData(for game: Game, agent: (any AgentAPI)?) async -> Data? {
        let file = directory.appending(path: "\(game.appID).img")
        if let cached = try? Data(contentsOf: file) { return cached }

        var data: Data?
        if let url = game.iconURL, let result = try? await http.send(URLRequest(url: url, timeoutInterval: 10)),
           result.1.statusCode == 200 {
            data = result.0
        } else if let agent {
            data = try? await agent.icon(appID: game.appID)
        }
        guard let data else { return nil }

        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        return data
    }
}
