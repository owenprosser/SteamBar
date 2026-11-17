import SteamBarCore
import SwiftUI

struct DisplaySettingsTab: View {
    @AppStorage(DefaultsKey.macInput) private var macInput = AppSettings.defaultMacInput
    @AppStorage(DefaultsKey.pcInput) private var pcInput = AppSettings.defaultPCInput

    var body: some View {
        Form {
            Section {
                InputPicker(title: "Mac input", value: $macInput)
                InputPicker(title: "PC input", value: $pcInput)
            } footer: {
                Text("Input source codes sent over DDC/CI (VCP 0x60). Codes vary by monitor; use Custom if the presets don't work.")
            }
        }
        .formStyle(.grouped)
    }
}

/// Preset input codes plus a Custom… option that reveals a hex field.
struct InputPicker: View {
    let title: String
    @Binding var value: Int
    @State private var isCustom = false
    private static let customTag = -1

    var body: some View {
        Picker(title, selection: selection) {
            ForEach(InputPreset.allCases) { preset in
                Text(preset.title).tag(preset.rawValue)
            }
            Divider()
            Text("Custom…").tag(Self.customTag)
        }
        .onAppear { isCustom = InputPreset(rawValue: value) == nil }
        if isCustom {
            HexField(title: "\(title) code", value: $value)
        }
    }

    private var selection: Binding<Int> {
        Binding(
            get: { isCustom ? Self.customTag : value },
            set: { newValue in
                isCustom = newValue == Self.customTag
                if !isCustom { value = newValue }
            })
    }
}
