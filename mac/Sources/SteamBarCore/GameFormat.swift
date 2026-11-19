import Foundation

/// A stat's large value and the line under it ("17.8" over "Hours"), as in the Mac App Store.
public struct StatText: Equatable, Sendable {
    public let value: String
    public let detail: String

    public init(value: String, detail: String) {
        self.value = value
        self.detail = detail
    }
}

/// Text shown in the game browser.
public enum GameFormat {

    /// Playtime for the stats strip: the number, with its unit underneath.
    public static func playtimeStat(minutes: Int?) -> StatText {
        guard let minutes else { return StatText(value: "—", detail: "") }
        if minutes == 0 { return StatText(value: "0", detail: "Hours") }
        if minutes < 60 { return StatText(value: "\(minutes)", detail: minutes == 1 ? "Minute" : "Minutes") }
        return StatText(value: String(format: "%.1f", Double(minutes) / 60), detail: "Hours")
    }

    /// Day and month, with the year underneath.
    public static func lastPlayedStat(_ date: Date?) -> StatText {
        guard let date else { return StatText(value: "Never", detail: "") }
        return StatText(value: date.formatted(.dateTime.day().month(.abbreviated)), detail: date.formatted(.dateTime.year()))
    }

    /// Install state, with the size on disk underneath, or Update Pending when Steam has one queued.
    public static func installStat(_ install: InstallState?) -> StatText {
        guard let install else { return StatText(value: "Unknown", detail: "") }
        guard install.installed else { return StatText(value: "Not Installed", detail: "") }
        if install.updatePending { return StatText(value: "Installed", detail: "Update Pending") }
        let size = install.sizeOnDisk.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
        return StatText(value: "Installed", detail: size ?? "")
    }

    /// Unlock date (when Steam recorded one) and global rarity.
    public static func achievementDetail(_ achievement: Achievement) -> String {
        var parts: [String] = []
        if let unlocked = achievement.unlockedAt {
            parts.append(unlocked.timeIntervalSince1970 > 0
                ? "Unlocked \(unlocked.formatted(date: .abbreviated, time: .omitted))"
                : "Unlocked")
        }
        if let percent = achievement.globalPercent {
            parts.append((percent / 100).formatted(.percent.precision(.fractionLength(1))) + " of players")
        }
        return parts.joined(separator: " · ")
    }

    public static func achievementsError(_ error: any Error) -> String {
        switch error as? SteamBarError {
        case .privateProfile?: SteamBarError.privateProfile.localizedDescription
        case .notConfigured?: "Add your Steam API key in Settings to see achievements."
        default: "Couldn't load achievements."
        }
    }
}
