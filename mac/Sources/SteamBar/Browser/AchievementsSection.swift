import AppKit
import SteamBarCore
import SwiftUI

/// "23 of 50", a progress bar and every achievement; nothing when the game has none.
struct AchievementsSection: View {
    let model: AppModel
    let appID: Int
    let result: Result<AchievementSummary?, any Error>?

    var body: some View {
        switch result {
        case .success(nil):
            EmptyView()
        default:
            GroupBox("Achievements") {
                LazyVStack(alignment: .leading, spacing: 10) {
                    switch result {
                    case .success(let summary?):
                        Text("\(summary.unlockedCount) of \(summary.achievements.count)")
                        ProgressView(value: Double(summary.unlockedCount), total: Double(summary.achievements.count))
                        ForEach(summary.achievements) { achievement in
                            AchievementRow(model: model, appID: appID, achievement: achievement)
                        }
                    case .failure(let error):
                        Text(GameFormat.achievementsError(error)).foregroundStyle(.secondary)
                    default:
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
        }
    }
}

private struct AchievementRow: View {
    let model: AppModel
    let appID: Int
    let achievement: Achievement
    @State private var icon: Data?

    /// Locked hidden achievements keep their secret.
    private var isSecret: Bool { achievement.hidden && !achievement.isUnlocked }

    var body: some View {
        HStack(alignment: .top) {
            Group {
                if let icon, let image = NSImage(data: icon) {
                    Image(nsImage: image).resizable()
                } else {
                    Image(systemName: "trophy").foregroundStyle(.secondary)
                }
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(isSecret ? "Hidden achievement" : achievement.name)
                if !isSecret, let description = achievement.description {
                    Text(description).font(.caption).foregroundStyle(.secondary)
                }
                let detail = GameFormat.achievementDetail(achievement)
                if !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .task(id: achievement.id) {
            if let url = achievement.isUnlocked ? achievement.iconURL : achievement.lockedIconURL {
                icon = await model.achievementIcon(url, appID: appID)
            }
        }
    }
}
