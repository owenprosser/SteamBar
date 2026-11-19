import SwiftUI

/// The text styles of the game browser's detail pane. Built on the system text styles, so they
/// follow the Mac's text size setting; hierarchy comes from size, weight and colour together.
enum BrowserTextStyle {
    /// The game's name.
    case title
    /// Section headings: Stats, Achievements, About.
    case sectionTitle
    /// A stat's number, e.g. "12.4 h".
    case statValue
    /// What a stat is, under its number; also field labels such as Developer.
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
        case .label, .detail: .secondary
        }
    }
}

extension View {
    func textStyle(_ style: BrowserTextStyle) -> some View {
        font(style.font).foregroundStyle(style.color)
    }
}
