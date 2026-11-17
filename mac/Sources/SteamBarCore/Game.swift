import Foundation

/// A Steam game as shown in the menu.
public struct Game: Codable, Sendable, Hashable, Identifiable {
    public let appID: Int
    public var name: String
    /// nil if never played.
    public var lastPlayed: Date?
    /// Steam CDN icon; nil when only the agent can provide one.
    public var iconURL: URL?

    public var id: Int { appID }

    public init(appID: Int, name: String, lastPlayed: Date?, iconURL: URL?) {
        self.appID = appID
        self.name = name
        self.lastPlayed = lastPlayed
        self.iconURL = iconURL
    }
}
