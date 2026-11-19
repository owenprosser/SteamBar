import AppKit
import SteamBarCore
import SwiftUI

/// Progress, an Unlocked / Locked switch and the first few of that kind, with Show All opening every
/// achievement of that kind in a popover; nothing when the game has none.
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
            content(summary, isPlaceholder: false)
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
            content(Self.placeholder, isPlaceholder: true)
                .redacted(reason: .placeholder)
                .disabled(true)
        }
    }

    private func content(_ summary: AchievementSummary, isPlaceholder: Bool) -> some View {
        let kind = kindBinding(for: summary)
        let all = summary.achievements(of: kind.wrappedValue)
        return GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                // Empty while loading, then straight to the real value: never sweeps down from full.
                ProgressView(
                    value: isPlaceholder ? 0 : Double(summary.unlockedCount),
                    total: Double(max(summary.achievements.count, 1)))
                    .transaction { $0.animation = nil }
                KindPicker(kind: kind)
                AchievementList(model: model, appID: appID, achievements: Array(all.prefix(AchievementSummary.previewCount)),
                                kind: kind.wrappedValue)
                // Depends on the total, not the chosen kind: the popover is anchored to this button
                // and closes if the button goes away when its switch changes kind.
                if summary.achievements.count > AchievementSummary.previewCount {
                    Button("Show All") { showsAll = true }
                        .popover(isPresented: $showsAll, arrowEdge: .trailing) {
                            AllAchievements(model: model, appID: appID, summary: summary, kind: kind)
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        } label: {
            SectionHeading(summary: summary)
        }
    }

    /// Unlocked by default when there are any, otherwise Locked, until the user picks.
    private func kindBinding(for summary: AchievementSummary) -> Binding<Kind> {
        let defaultKind: Kind = summary.unlockedCount > 0 ? .unlocked : .locked
        return Binding {
            chosenKind ?? defaultKind
        } set: { newKind in
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { chosenKind = newKind }
        }
    }

    /// Rows shaped like real ones, drawn redacted while achievements load.
    private static let placeholder = AchievementSummary(achievements: (1...AchievementSummary.previewCount).map { index in
        Achievement(
            id: "placeholder-\(index)", name: "Achievement name", description: "What it takes to unlock this one",
            hidden: false, unlockedAt: Date(timeIntervalSince1970: TimeInterval(index)), iconURL: nil,
            lockedIconURL: nil, globalPercent: 10)
    })
}

private extension AchievementSummary {
    func achievements(of kind: AchievementsSection.Kind) -> [Achievement] {
        kind == .unlocked ? unlocked : locked
    }
}

/// "Achievements" with "23 of 50" on the trailing edge.
private struct SectionHeading: View {
    let summary: AchievementSummary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Achievements").textStyle(.sectionTitle)
            Spacer()
            Text("\(summary.unlockedCount) of \(summary.achievements.count)")
                .textStyle(.label)
                .monospacedDigit()
        }
    }
}

private struct KindPicker: View {
    @Binding var kind: AchievementsSection.Kind

    var body: some View {
        Picker("Show", selection: $kind) {
            Text("Unlocked").tag(AchievementsSection.Kind.unlocked)
            Text("Locked").tag(AchievementsSection.Kind.locked)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

/// The section's short list, or an explanation when this kind is empty.
private struct AchievementList: View {
    let model: AppModel
    let appID: Int
    let achievements: [Achievement]
    let kind: AchievementsSection.Kind

    var body: some View {
        if achievements.isEmpty {
            Text(kind == .unlocked ? "None unlocked yet." : "Every achievement is unlocked.")
                .textStyle(.detail)
        }
        // Adaptive columns: as many as fit, like achievements in the Games app; one in a narrow window.
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 280), spacing: 16, alignment: .topLeading)],
            alignment: .leading, spacing: 12
        ) {
            ForEach(achievements) { achievement in
                AchievementRow(model: model, appID: appID, achievement: achievement)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// Show All's popover: the same switch over a lazily built list of every achievement of that kind.
private struct AllAchievements: View {
    let model: AppModel
    let appID: Int
    let summary: AchievementSummary
    @Binding var kind: AchievementsSection.Kind

    var body: some View {
        let achievements = summary.achievements(of: kind)
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(summary: summary)
            KindPicker(kind: $kind)
            if achievements.isEmpty {
                Text(kind == .unlocked ? "None unlocked yet." : "Every achievement is unlocked.")
                    .textStyle(.detail)
            } else {
                // A popover sizes itself to its content's natural height, so a short list is a plain
                // stack and the popover fits it; a longer one scrolls in a fixed height.
                if achievements.count <= Self.unscrolledLimit {
                    rows(achievements)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(achievements) { achievement in
                                AchievementRow(model: model, appID: appID, achievement: achievement)
                            }
                        }
                    }
                    .frame(height: 440)
                }
            }
        }
        .padding()
        .frame(width: 420)
    }

    /// About as many rows as fit in the scrolling list's height.
    private static let unscrolledLimit = 6

    private func rows(_ achievements: [Achievement]) -> some View {
        // Adaptive columns: as many as fit, like achievements in the Games app; one in a narrow window.
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 280), spacing: 16, alignment: .topLeading)],
            alignment: .leading, spacing: 12
        ) {
            ForEach(achievements) { achievement in
                AchievementRow(model: model, appID: appID, achievement: achievement)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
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
                    Rectangle().fill(.quaternary)
                }
            }
            .iconFrame(40)
            VStack(alignment: .leading, spacing: 2) {
                Text(isSecret ? "Hidden achievement" : achievement.name).textStyle(.itemTitle)
                if !isSecret, let description = achievement.description {
                    Text(description).textStyle(.itemDescription)
                }
                let detail = GameFormat.achievementDetail(achievement)
                if !detail.isEmpty {
                    Text(detail).textStyle(.meta)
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
