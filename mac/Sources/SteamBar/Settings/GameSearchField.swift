import AppKit
import Observation
import SteamBarCore
import SwiftUI

/// A search field that suggests games as you type, in a list floating under the field (the
/// `NSSearchField` suggestions pattern from Safari and Mail). Focus stays in the field: ↑/↓ move
/// through the list, Return picks, Escape closes it. Outside editing, the field shows `selection`.
struct GameSearchField: NSViewRepresentable {
    let model: AppModel
    let selection: Game?
    let onChoose: (Game) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = "Search your games"
        field.delegate = context.coordinator
        field.stringValue = selection?.name ?? ""
        context.coordinator.field = field
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.currentEditor() == nil { field.stringValue = selection?.name ?? "" }
    }

    static func dismantleNSView(_ field: NSSearchField, coordinator: Coordinator) {
        coordinator.closeSuggestions()
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: GameSearchField
        weak var field: NSSearchField?
        private let suggestions = Suggestions()
        private var panel: NSPanel?
        private var resignObserver: NSObjectProtocol?

        private static let maxSuggestions = 8

        init(_ parent: GameSearchField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field else { return }
            let query = field.stringValue.trimmingCharacters(in: .whitespaces)
            suggestions.query = query
            suggestions.games = query.isEmpty
                ? []
                : Array(parent.model.games.filter { $0.name.localizedStandardContains(query) }.prefix(Self.maxSuggestions))
            suggestions.highlighted = suggestions.games.isEmpty ? nil : 0
            if suggestions.games.isEmpty { closeSuggestions() } else { showSuggestions() }
        }

        /// Clicking elsewhere ends editing: close the list and show the current game again.
        func controlTextDidEndEditing(_ notification: Notification) {
            closeSuggestions()
            field?.stringValue = parent.selection?.name ?? ""
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard panel != nil else { return false }
            switch selector {
            case #selector(NSResponder.moveDown(_:)):
                moveHighlight(by: 1)
            case #selector(NSResponder.moveUp(_:)):
                moveHighlight(by: -1)
            case #selector(NSResponder.insertNewline(_:)):
                if let index = suggestions.highlighted { choose(suggestions.games[index]) }
            case #selector(NSResponder.cancelOperation(_:)):
                closeSuggestions()
                field?.stringValue = parent.selection?.name ?? ""
            default:
                return false
            }
            return true
        }

        private func moveHighlight(by step: Int) {
            guard !suggestions.games.isEmpty else { return }
            let current = suggestions.highlighted ?? (step > 0 ? -1 : suggestions.games.count)
            suggestions.highlighted = min(max(current + step, 0), suggestions.games.count - 1)
        }

        private func choose(_ game: Game) {
            closeSuggestions()
            field?.stringValue = game.name
            parent.onChoose(game)
        }

        private func showSuggestions() {
            guard let field, let window = field.window else { return }
            let panel = panel ?? makePanel(attachedTo: window)
            let height = CGFloat(suggestions.games.count) * SuggestionList.rowHeight + 2 * SuggestionList.padding
            let fieldFrame = window.convertToScreen(field.convert(field.bounds, to: nil))
            panel.setFrame(
                NSRect(x: fieldFrame.minX, y: fieldFrame.minY - height - 3, width: fieldFrame.width, height: height),
                display: true)
        }

        private func makePanel(attachedTo window: NSWindow) -> NSPanel {
            let panel = NSPanel(
                contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            panel.hasShadow = true
            panel.isOpaque = false
            panel.backgroundColor = .clear

            let background = NSVisualEffectView()
            background.material = .menu
            background.state = .active
            background.wantsLayer = true
            background.layer?.cornerRadius = 6
            background.layer?.masksToBounds = true
            let list = ClickThroughHostingView(rootView: SuggestionList(
                model: parent.model, suggestions: suggestions, onChoose: { [weak self] in self?.choose($0) }))
            list.frame = background.bounds
            list.autoresizingMask = [.width, .height]
            background.addSubview(list)
            panel.contentView = background

            // A child window moves with the Settings window and closes with it.
            window.addChildWindow(panel, ordered: .above)
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.closeSuggestions() }
            }
            self.panel = panel
            return panel
        }

        func closeSuggestions() {
            if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
            resignObserver = nil
            guard let panel else { return }
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
            self.panel = nil
        }
    }
}

/// What the floating list shows; the coordinator changes it as you type and press keys.
@MainActor @Observable
final class Suggestions {
    var query = ""
    var games: [Game] = []
    var highlighted: Int?
}

/// The panel never becomes key (so typing stays in the field), which would otherwise make the first
/// click on a row only "activate" it rather than choose the game.
private final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Menu-style rows: the game's icon and name, the matched text in bold, the highlighted row in the
/// accent colour (following the pointer or ↑/↓).
struct SuggestionList: View {
    let model: AppModel
    let suggestions: Suggestions
    let onChoose: (Game) -> Void

    static let rowHeight: CGFloat = 22
    static let padding: CGFloat = 5

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(suggestions.games.enumerated()), id: \.element.id) { index, game in
                row(game, highlighted: suggestions.highlighted == index)
                    .onHover { if $0 { suggestions.highlighted = index } }
                    .onTapGesture { onChoose(game) }
                    .task { await model.loadIcon(for: game) }
            }
        }
        .padding(Self.padding)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ game: Game, highlighted: Bool) -> some View {
        HStack(spacing: 6) {
            icon(for: game)
                .frame(width: 16, height: 16)
            name(game.name)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(height: Self.rowHeight)
        .foregroundStyle(highlighted ? Color.white : Color.primary)
        .background(highlighted ? Color.accentColor : .clear, in: .rect(cornerRadius: 4))
        .contentShape(.rect)
    }

    @ViewBuilder
    private func icon(for game: Game) -> some View {
        let data = model.icons[game.appID]
        if let image = ImageCache.image(data, key: "suggestion-icon-\(game.appID)-\(data?.count ?? 0)") {
            Image(nsImage: image).resizable().clipShape(.rect(cornerRadius: 3, style: .continuous))
        } else {
            Image(systemName: "gamecontroller").imageScale(.small)
        }
    }

    /// The name with the part matching the search in bold, as in Spotlight.
    private func name(_ name: String) -> Text {
        guard let match = name.range(of: suggestions.query, options: [.caseInsensitive, .diacriticInsensitive])
        else { return Text(name) }
        return Text(name[..<match.lowerBound]) + Text(name[match]).bold() + Text(name[match.upperBound...])
    }
}
