import SwiftUI

/// The text styles of the game browser's detail pane. Built on the system text styles, so they
/// follow the Mac's text size setting; hierarchy comes from size, weight and colour together.
enum BrowserTextStyle {
    /// The game's name.
    case title
    /// Section headings: Achievements, About.
    case sectionTitle
    /// What a stat is, above its value: small, capitals, the faintest grey.
    case statLabel
    /// A stat's value, e.g. "17.8": large and bold, but grey like the rest of the strip.
    case statValue
    /// The unit or detail under a stat's value, e.g. "Hours".
    case statDetail
    /// A field's name above its value in About, e.g. Developer: body size, grey.
    case infoLabel
    /// Small grey labels, e.g. "3 of 51".
    case label
    /// An achievement's name.
    case itemTitle
    /// The line under an achievement's name.
    case itemDescription
    /// Supporting facts at the foot of an item: unlock date, rarity. Smallest and faintest.
    case meta
    /// Paragraphs such as the store description.
    case body
    /// Supporting sentences: status, "None unlocked yet.", errors.
    case detail

    var font: Font {
        switch self {
        case .title: .largeTitle.weight(.bold)
        case .sectionTitle: .title3.weight(.semibold)
        case .statLabel: .caption.weight(.semibold)
        case .statValue: .title2.weight(.bold).monospacedDigit()
        case .statDetail: .subheadline
        case .infoLabel: .body
        case .label: .subheadline
        case .itemTitle: .body.weight(.medium)
        case .itemDescription: .subheadline
        case .meta: .caption
        case .body: .body
        case .detail: .callout
        }
    }

    var color: HierarchicalShapeStyle {
        switch self {
        case .title, .sectionTitle, .itemTitle, .body: .primary
        case .statValue, .statDetail, .infoLabel, .label, .itemDescription, .detail: .secondary
        case .statLabel, .meta: .tertiary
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
