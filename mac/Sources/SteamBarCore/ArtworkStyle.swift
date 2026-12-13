import Foundation

/// Which Steam image the game browser shows above a game.
public enum ArtworkStyle: String, CaseIterable, Identifiable, Sendable {
    /// The store header (920 × 430, or 460 × 215 where there's no larger one), title included.
    case header
    /// The library hero banner (1920 × 620), as at the top of a game's page in the Steam client.
    case library

    public static let `default` = ArtworkStyle.header

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .header: "Store header"
        case .library: "Library banner"
        }
    }

    /// Width over height of the image, so the frame keeps its shape while it loads.
    public var aspectRatio: Double {
        switch self {
        case .header: 920.0 / 430.0
        case .library: 1920.0 / 620.0
        }
    }
}

/// A game's artwork URLs from the store, one lookup for both styles.
public struct StoreArtwork: Codable, Sendable, Equatable {
    /// `header_2x`, else `header`.
    public var header: URL?
    /// `library_hero`.
    public var hero: URL?

    public init(header: URL?, hero: URL?) {
        self.header = header
        self.hero = hero
    }

    /// The style's image, else the other one, so a game with either shows something.
    public func url(for style: ArtworkStyle) -> URL? {
        switch style {
        case .header: header ?? hero
        case .library: hero ?? header
        }
    }
}
