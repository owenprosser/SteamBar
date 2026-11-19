import Foundation

/// Text shown in the game browser.
public enum GameFormat {
    /// "45 min", "12.4 h", "Never played"; nil when unknown.
    public static func playtime(minutes: Int?) -> String? {
        guard let minutes else { return nil }
        if minutes == 0 { return "Never played" }
        if minutes < 60 { return "\(minutes) min" }
        return String(format: "%.1f h", Double(minutes) / 60)
    }

    /// The "last two weeks" figure: "None" for zero, nil when unknown.
    public static func recentPlaytime(minutes: Int?) -> String? {
        guard let minutes else { return nil }
        return minutes == 0 ? "None" : playtime(minutes: minutes)
    }

    /// The list row's second line, e.g. "Installed · 12.4 h".
    public static func subtitle(for game: Game) -> String {
        [game.install.map { $0.installed ? "Installed" : "Not installed" }, playtime(minutes: game.playtimeTotal)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    public static func installState(_ install: InstallState?) -> String {
        [installSummary(install), installDetail(install)].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Installed", "Not installed" or "Unknown".
    public static func installSummary(_ install: InstallState?) -> String {
        guard let install else { return "Unknown" }
        return install.installed ? "Installed" : "Not installed"
    }

    /// Size on disk and "Update pending" for an installed game; nil when there's nothing to add.
    public static func installDetail(_ install: InstallState?) -> String? {
        guard let install, install.installed else { return nil }
        var parts: [String] = []
        if let size = install.sizeOnDisk { parts.append(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
        if install.updatePending { parts.append("Update pending") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public static func lastPlayed(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .omitted) ?? "Never"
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
            parts.append(String(format: "%.1f %% of players", percent))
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
