import Foundation

/// What the PC agent last reported about a game's installation.
public struct InstallState: Codable, Sendable, Hashable {
    public var installed: Bool
    /// Bytes; nil when the agent didn't report it.
    public var sizeOnDisk: Int64?
    public var updatePending: Bool

    public static let notInstalled = InstallState(installed: false)

    public init(installed: Bool, sizeOnDisk: Int64? = nil, updatePending: Bool = false) {
        self.installed = installed
        self.sizeOnDisk = sizeOnDisk
        self.updatePending = updatePending
    }
}

/// A Steam game as shown in the menu and the browser.
public struct Game: Codable, Sendable, Hashable, Identifiable {
    public let appID: Int
    public var name: String
    /// nil if never played.
    public var lastPlayed: Date?
    /// Steam CDN icon; nil when only the agent can provide one.
    public var iconURL: URL?
    /// Minutes, from the Steam Web API; nil when only the agent knows the game.
    public var playtimeTotal: Int?
    public var playtimeRecent: Int?
    /// nil when the PC has never reported this game.
    public var install: InstallState?

    public var id: Int { appID }

    public init(
        appID: Int, name: String, lastPlayed: Date?, iconURL: URL?,
        playtimeTotal: Int? = nil, playtimeRecent: Int? = nil, install: InstallState? = nil
    ) {
        self.appID = appID
        self.name = name
        self.lastPlayed = lastPlayed
        self.iconURL = iconURL
        self.playtimeTotal = playtimeTotal
        self.playtimeRecent = playtimeRecent
        self.install = install
    }
}
