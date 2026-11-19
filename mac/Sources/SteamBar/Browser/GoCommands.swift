import SwiftUI

private struct StorePageBackKey: FocusedValueKey {
    typealias Value = @MainActor () -> Void
}

extension FocusedValues {
    /// Closes the store page in the Games window; nil while no store page is showing.
    var storePageBack: (@MainActor () -> Void)? {
        get { self[StorePageBackKey.self] }
        set { self[StorePageBackKey.self] = newValue }
    }
}

/// Go › Back (⌘[) in the menu bar while the Games window is in front, as in Finder and Safari.
struct GoCommands: Commands {
    var body: some Commands {
        CommandMenu("Go") {
            BackMenuItem()
        }
    }
}

private struct BackMenuItem: View {
    @FocusedValue(\.storePageBack) private var back

    var body: some View {
        Button("Back") { back?() }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(back == nil)
    }
}
