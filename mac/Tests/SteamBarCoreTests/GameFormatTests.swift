import Foundation
import Testing
@testable import SteamBarCore

struct GameFormatTests {
    @Test func achievementDetail() {
        var achievement = Achievement(
            id: "A", name: "A", description: nil, hidden: false, unlockedAt: nil, iconURL: nil,
            lockedIconURL: nil, globalPercent: 4.24)
        // The system's percent format, e.g. "4.2%" in English (no space before the sign).
        let rarity = 0.0424.formatted(.percent.precision(.fractionLength(1))) + " of players"
        #expect(GameFormat.achievementDetail(achievement) == rarity)
        achievement.unlockedAt = Date(timeIntervalSince1970: 1763000000)
        let date = Date(timeIntervalSince1970: 1763000000).formatted(date: .abbreviated, time: .omitted)
        #expect(GameFormat.achievementDetail(achievement) == "Unlocked \(date) · \(rarity)")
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

    @Test func playtimeStatPutsTheUnitUnderTheNumber() {
        #expect(GameFormat.playtimeStat(minutes: nil) == StatText(value: "—", detail: ""))
        #expect(GameFormat.playtimeStat(minutes: 0) == StatText(value: "0", detail: "Hours"))
        #expect(GameFormat.playtimeStat(minutes: 1) == StatText(value: "1", detail: "Minute"))
        #expect(GameFormat.playtimeStat(minutes: 45) == StatText(value: "45", detail: "Minutes"))
        #expect(GameFormat.playtimeStat(minutes: 1068) == StatText(value: "17.8", detail: "Hours"))
    }

    @Test func lastPlayedStatSplitsDayAndYear() {
        #expect(GameFormat.lastPlayedStat(nil) == StatText(value: "Never", detail: ""))
        let date = Date(timeIntervalSince1970: 1763510400)
        #expect(GameFormat.lastPlayedStat(date) == StatText(
            value: date.formatted(.dateTime.day().month(.abbreviated)), detail: date.formatted(.dateTime.year())))
    }

    @Test func installStat() {
        #expect(GameFormat.installStat(nil) == StatText(value: "Unknown", detail: ""))
        #expect(GameFormat.installStat(.notInstalled) == StatText(value: "Not Installed", detail: ""))
        let size = ByteCountFormatter.string(fromByteCount: 1024, countStyle: .file)
        #expect(GameFormat.installStat(InstallState(installed: true, sizeOnDisk: 1024))
            == StatText(value: "Installed", detail: size))
        #expect(GameFormat.installStat(InstallState(installed: true, sizeOnDisk: 1024, updatePending: true))
            == StatText(value: "Installed", detail: "Update Pending"))
    }
}
