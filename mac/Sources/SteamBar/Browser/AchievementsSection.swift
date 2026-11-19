import AppKit
import SteamBarCore
import SwiftUI

/// "23 of 50", a progress bar and the most recent achievements, expanding to all of them;
/// nothing when the game has none.
struct AchievementsSection: View {
    let model: AppModel
    let appID: Int
    let result: Result<AchievementSummary?, any Error>?
    @State private var showsAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch result {
        case .success(nil):
            EmptyView()
        case .success(let summary?):
            content(summary)
        case .failure(let error):
            GroupBox("Achievements") {
                Text(GameFormat.achievementsError(error))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
            }
        case nil:
            content(Self.placeholder)
                .redacted(reason: .placeholder)
                .disabled(true)
        }
    }

    private func content(_ summary: AchievementSummary) -> some View {
        let shown = showsAll ? summary.achievements : summary.preview
        return GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                ProgressView(value: Double(summary.unlockedCount), total: Double(summary.achievements.count))
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(shown) { achievement in
                        AchievementRow(model: model, appID: appID, achievement: achievement)
                    }
                }
                if summary.achievements.count > summary.preview.count {
                    Button(showsAll ? "Show Fewer" : "Show All \(summary.achievements.count) Achievements") {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                            showsAll.toggle()
                        }
                    }
                    .buttonStyle(.link)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        } label: {
            HStack {
                Text("Achievements")
                Spacer()
                Text("\(summary.unlockedCount) of \(summary.achievements.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    /// Five rows shaped like real ones, drawn redacted while achievements load.
    private static let placeholder = AchievementSummary(achievements: (1...5).map { index in
        Achievement(
            id: "placeholder-\(index)", name: "Achievement name", description: "What it takes to unlock this one",
            hidden: false, unlockedAt: Date(timeIntervalSince1970: TimeInterval(index)), iconURL: nil,
            lockedIconURL: nil, globalPercent: 10)
    })
}

private struct AchievementRow: View {
    let model: AppModel
    let appID: Int
    let achievement: Achievement
    @State private var icon: NSImage?

    init(model: AppModel, appID: Int, achievement: Achievement) {
        self.model = model
        self.appID = appID
        self.achievement = achievement
        _icon = State(initialValue: Self.iconURL(for: achievement).flatMap { ImageCache.cached($0.absoluteString) })
    }

    /// Locked hidden achievements keep their secret.
    private var isSecret: Bool { achievement.hidden && !achievement.isUnlocked }

    var body: some View {
        HStack(alignment: .top) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable()
                } else {
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary)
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
            guard icon == nil, let url = Self.iconURL(for: achievement) else { return }
            let data = await model.achievementIcon(url, appID: appID)
            icon = ImageCache.image(data, key: url.absoluteString)
        }
    }

    private static func iconURL(for achievement: Achievement) -> URL? {
        achievement.isUnlocked ? achievement.iconURL : achievement.lockedIconURL
    }
}
