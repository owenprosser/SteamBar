import Foundation
import Testing
@testable import SteamBarCore

struct GameFormatTests {
    @Test func playtime() {
        #expect(GameFormat.playtime(minutes: nil) == nil)
        #expect(GameFormat.playtime(minutes: 0) == "Never played")
        #expect(GameFormat.playtime(minutes: 45) == "45 min")
        #expect(GameFormat.playtime(minutes: 744) == "12.4 h")
    }

    @Test func recentPlaytime() {
        #expect(GameFormat.recentPlaytime(minutes: nil) == nil)
        #expect(GameFormat.recentPlaytime(minutes: 0) == "None")
        #expect(GameFormat.recentPlaytime(minutes: 45) == "45 min")
        #expect(GameFormat.recentPlaytime(minutes: 744) == "12.4 h")
    }

    @Test func subtitle() {
        var game = Game(appID: 1, name: "A", lastPlayed: nil, iconURL: nil, playtimeTotal: 744)
        #expect(GameFormat.subtitle(for: game) == "12.4 h")
        game.install = InstallState(installed: true)
        #expect(GameFormat.subtitle(for: game) == "Installed · 12.4 h")
        game.install = .notInstalled
        game.playtimeTotal = nil
        #expect(GameFormat.subtitle(for: game) == "Not installed")
    }

    @Test func installState() {
        #expect(GameFormat.installState(nil) == "Unknown")
        #expect(GameFormat.installState(.notInstalled) == "Not installed")
        #expect(GameFormat.installState(InstallState(installed: true)) == "Installed")
        let size = ByteCountFormatter.string(fromByteCount: 12_884_901_888, countStyle: .file)
        #expect(GameFormat.installState(InstallState(installed: true, sizeOnDisk: 12_884_901_888, updatePending: true))
            == "Installed · \(size) · Update pending")
    }

    @Test func achievementDetail() {
        var achievement = Achievement(
            id: "A", name: "A", description: nil, hidden: false, unlockedAt: nil, iconURL: nil,
            lockedIconURL: nil, globalPercent: 4.25)
        #expect(GameFormat.achievementDetail(achievement) == "4.2 % of players")
        achievement.unlockedAt = Date(timeIntervalSince1970: 1763000000)
        let date = Date(timeIntervalSince1970: 1763000000).formatted(date: .abbreviated, time: .omitted)
        #expect(GameFormat.achievementDetail(achievement) == "Unlocked \(date) · 4.2 % of players")
        achievement.unlockedAt = Date(timeIntervalSince1970: 0) // unlocked before Steam recorded times
        achievement.globalPercent = nil
        #expect(GameFormat.achievementDetail(achievement) == "Unlocked")
    }

    @Test func achievementsError() {
        #expect(GameFormat.achievementsError(SteamBarError.privateProfile)
            == "Achievements are private — set Game details to Public in your Steam privacy settings.")
        #expect(GameFormat.achievementsError(SteamBarError.notConfigured("Steam API key or SteamID"))
            == "Add your Steam API key in Settings to see achievements.")
        #expect(GameFormat.achievementsError(URLError(.timedOut)) == "Couldn't load achievements.")
    }

    @Test func lastPlayed() {
        #expect(GameFormat.lastPlayed(nil) == "Never")
        let date = Date(timeIntervalSince1970: 1763000000)
        #expect(GameFormat.lastPlayed(date) == date.formatted(date: .abbreviated, time: .omitted))
    }

    @Test func installSummaryAndDetail() {
        #expect(GameFormat.installSummary(nil) == "Unknown")
        #expect(GameFormat.installSummary(.notInstalled) == "Not installed")
        #expect(GameFormat.installSummary(InstallState(installed: true)) == "Installed")
        #expect(GameFormat.installDetail(nil) == nil)
        #expect(GameFormat.installDetail(.notInstalled) == nil)
        #expect(GameFormat.installDetail(InstallState(installed: true)) == nil)
        let size = ByteCountFormatter.string(fromByteCount: 1024, countStyle: .file)
        #expect(GameFormat.installDetail(InstallState(installed: true, sizeOnDisk: 1024, updatePending: true))
            == "\(size) · Update pending")
    }
}
