import Foundation
import Observation

/// Search, filter, sort and selection for the game browser's list.
@MainActor
@Observable
public final class BrowserModel {
    public enum Filter: String, CaseIterable, Identifiable, Sendable {
        case all = "All", installed = "Installed"
        public var id: Self { self }
    }

    public enum Sort: String, CaseIterable, Identifiable, Sendable {
        case recent = "Recently Played", name = "Name", playtime = "Playtime"
        public var id: Self { self }
    }

    public var searchText = ""
    public var filter = Filter.all
    public var sort = Sort.recent
    public var selection: Int?

    public init() {}

    public func visibleGames(in library: [Game]) -> [Game] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let sort = sort
        return library
            .filter { query.isEmpty || $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            .filter { filter == .all || $0.install?.installed == true }
            .sorted { Self.inOrder($0, $1, by: sort) }
    }

    private nonisolated static func inOrder(_ lhs: Game, _ rhs: Game, by sort: Sort) -> Bool {
        let byName = lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        switch sort {
        case .recent:
            return GameMerger.mostRecentFirst(lhs, rhs)
        case .name:
            return byName
        case .playtime:
            let left = lhs.playtimeTotal ?? 0, right = rhs.playtimeTotal ?? 0
            return left != right ? left > right : byName
        }
    }
}
