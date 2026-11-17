import SteamBarCore
import SwiftUI

/// Edits an integer as hex ("0x0F"). Text that doesn't parse leaves the value unchanged; a value set
/// elsewhere (e.g. by Detect) replaces the text.
struct HexField: View {
    let title: String
    @Binding var value: Int
    @State private var text = ""

    var body: some View {
        TextField(title, text: $text, prompt: Text("0x0F"))
            .onAppear { text = InputPreset.hex(value) }
            .onChange(of: text) { _, newText in
                if let parsed = InputPreset.parseHex(newText) { value = parsed }
            }
            .onChange(of: value) { _, newValue in
                if InputPreset.parseHex(text) != newValue { text = InputPreset.hex(newValue) }
            }
    }
}
