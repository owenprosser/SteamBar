import Foundation

/// One achievement: the game's schema entry with the player's unlock and its global rarity.
public struct Achievement: Codable, Sendable, Hashable, Identifiable {
    /// Steam's API name.
    public let id: String
    public var name: String
    public var description: String?
    public var hidden: Bool
    /// nil while locked.
    public var unlockedAt: Date?
    public var iconURL: URL?
    public var lockedIconURL: URL?
    /// Percent of all players who have it.
    public var globalPercent: Double?

    public var isUnlocked: Bool { unlockedAt != nil }

    public init(
        id: String, name: String, description: String?, hidden: Bool, unlockedAt: Date?,
        iconURL: URL?, lockedIconURL: URL?, globalPercent: Double?
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.hidden = hidden
        self.unlockedAt = unlockedAt
        self.iconURL = iconURL
        self.lockedIconURL = lockedIconURL
        self.globalPercent = globalPercent
    }
}

/// A game's achievements in display order.
public struct AchievementSummary: Codable, Sendable, Hashable {
    /// Unlocked first, newest first; then locked, most common first so the rarest come last.
    public let achievements: [Achievement]

    public var unlockedCount: Int { achievements.count(where: \.isUnlocked) }

    /// How many achievements the browser shows before "Show All": fills two columns of three or
    /// three columns of two.
    public static let previewCount = 6

    /// Newest first.
    public var unlocked: [Achievement] { achievements.filter(\.isUnlocked) }

    /// Most commonly earned first, so the closest to reach come first.
    public var locked: [Achievement] { achievements.filter { !$0.isUnlocked } }

    public init(achievements: [Achievement]) {
        self.achievements = achievements.sorted(by: Self.displayOrder)
    }

    /// nil when the game has no stats or no achievements. A hidden achievement's description is kept
    /// only once it's unlocked, so locked ones stay secret.
    public static func build(schema: [AchievementSchemaEntry], unlocked: [String: Date]?) -> AchievementSummary? {
        guard let unlocked, !schema.isEmpty else { return nil }
        return AchievementSummary(achievements: schema.map { entry in
            let unlockedAt = unlocked[entry.apiName]
            return Achievement(
                id: entry.apiName, name: entry.displayName,
                description: entry.hidden && unlockedAt == nil ? nil : entry.description, hidden: entry.hidden,
                unlockedAt: unlockedAt, iconURL: entry.icon, lockedIconURL: entry.iconGray,
                globalPercent: entry.globalPercent)
        })
    }

    private static func displayOrder(_ lhs: Achievement, _ rhs: Achievement) -> Bool {
        switch (lhs.unlockedAt, rhs.unlockedAt) {
        case let (left?, right?) where left != right: return left > right
        case (.some, nil): return true
        case (nil, .some): return false
        case (nil, nil):
            let left = lhs.globalPercent ?? -1, right = rhs.globalPercent ?? -1
            if left != right { return left > right }
            return lhs.name < rhs.name
        default: return lhs.name < rhs.name
        }
    }
}

/// One achievement as the game defines it, from `IPlayerService/GetGameAchievements`.
public struct AchievementSchemaEntry: Codable, Sendable, Hashable {
    public var apiName: String
    public var displayName: String
    public var description: String?
    public var hidden: Bool
    public var icon: URL?
    public var iconGray: URL?
    /// Percent of all players who have it.
    public var globalPercent: Double?

    public init(
        apiName: String, displayName: String, description: String?, hidden: Bool, icon: URL?, iconGray: URL?,
        globalPercent: Double?
    ) {
        self.apiName = apiName
        self.displayName = displayName
        self.description = description
        self.hidden = hidden
        self.icon = icon
        self.iconGray = iconGray
        self.globalPercent = globalPercent
    }
}
