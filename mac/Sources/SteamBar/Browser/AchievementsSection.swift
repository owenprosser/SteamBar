import AppKit
import SteamBarCore
import SwiftUI

/// Progress, an Unlocked / Locked switch and the first few of that kind, expanding to all of them;
/// nothing when the game has none.
struct AchievementsSection: View {
    enum Kind: Hashable {
        case unlocked, locked
    }

    let model: AppModel
    let appID: Int
    let result: Result<AchievementSummary?, any Error>?
    /// nil until the user picks: Unlocked when there are any, otherwise Locked.
    @State private var chosenKind: Kind?
    @State private var showsAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch result {
        case .success(nil):
            EmptyView()
        case .success(let summary?):
            content(summary)
        case .failure(let error):
            GroupBox {
                Text(GameFormat.achievementsError(error))
                    .textStyle(.detail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
            } label: {
                Text("Achievements").textStyle(.sectionTitle)
            }
        case nil:
            content(Self.placeholder)
                .redacted(reason: .placeholder)
                .disabled(true)
        }
    }

    private func content(_ summary: AchievementSummary) -> some View {
        let kind = chosenKind ?? (summary.unlockedCount > 0 ? .unlocked : .locked)
        let all = kind == .unlocked ? summary.unlocked : summary.locked
        let shown = showsAll ? all : Array(all.prefix(AchievementSummary.previewCount))
        return GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                ProgressView(value: Double(summary.unlockedCount), total: Double(summary.achievements.count))
                Picker("Show", selection: kindBinding(current: kind)) {
                    Text("Unlocked \(summary.unlocked.count)").tag(Kind.unlocked)
                    Text("Locked \(summary.locked.count)").tag(Kind.locked)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                if all.isEmpty {
                    Text(kind == .unlocked ? "None unlocked yet." : "Every achievement is unlocked.")
                        .textStyle(.detail)
                }
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(shown) { achievement in
                        AchievementRow(model: model, appID: appID, achievement: achievement)
                    }
                }
                if all.count > AchievementSummary.previewCount {
                    Button(showsAll ? "Show Fewer" : "Show All \(all.count)") {
                        withAnimation(animation) { showsAll.toggle() }
                    }
                    .buttonStyle(.link)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        } label: {
            HStack(alignment: .firstTextBaseline) {
                Text("Achievements").textStyle(.sectionTitle)
                Spacer()
                Text("\(summary.unlockedCount) of \(summary.achievements.count)")
                    .textStyle(.label)
                    .monospacedDigit()
            }
        }
    }

    /// Switching kind starts again from the short list.
    private func kindBinding(current: Kind) -> Binding<Kind> {
        Binding {
            current
        } set: { newKind in
            withAnimation(animation) {
                chosenKind = newKind
                showsAll = false
            }
        }
    }

    private var animation: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.25)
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
        HStack(alignment: .top, spacing: 10) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable()
                } else {
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary)
                }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(isSecret ? "Hidden achievement" : achievement.name).textStyle(.itemTitle)
                if !isSecret, let description = achievement.description {
                    Text(description).textStyle(.detail)
                }
                let detail = GameFormat.achievementDetail(achievement)
                if !detail.isEmpty {
                    Text(detail).textStyle(.label)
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
