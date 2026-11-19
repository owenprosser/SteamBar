import SwiftUI

/// The text styles of the game browser's detail pane. Built on the system text styles, so they
/// follow the Mac's text size setting; hierarchy comes from size, weight and colour together.
enum BrowserTextStyle {
    /// The game's name.
    case title
    /// Section headings: Achievements, About.
    case sectionTitle
    /// What a stat is, above its value: small, grey, capitals.
    case statLabel
    /// A stat's value, e.g. "12.4 h".
    case statValue
    /// Field labels such as Developer, and a stat's detail line.
    case label
    /// An achievement's name.
    case itemTitle
    /// Paragraphs such as the store description.
    case body
    /// Supporting lines: achievement descriptions, dates, rarity, status.
    case detail

    var font: Font {
        switch self {
        case .title: .largeTitle.weight(.bold)
        case .sectionTitle: .title3.weight(.semibold)
        case .statLabel: .caption.weight(.medium)
        case .statValue: .title2.weight(.semibold).monospacedDigit()
        case .label: .subheadline
        case .itemTitle: .body.weight(.medium)
        case .body: .body
        case .detail: .callout
        }
    }

    var color: HierarchicalShapeStyle {
        switch self {
        case .title, .sectionTitle, .statValue, .itemTitle, .body: .primary
        case .statLabel, .label, .detail: .secondary
        }
    }
}

extension View {
    func textStyle(_ style: BrowserTextStyle) -> some View {
        font(style.font)
            .foregroundStyle(style.color)
            .textCase(style == .statLabel ? .uppercase : nil)
    }
}
