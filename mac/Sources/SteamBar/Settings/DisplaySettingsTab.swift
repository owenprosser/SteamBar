import DeskHardware
import SteamBarCore
import SwiftUI

struct DisplaySettingsTab: View {
    @AppStorage(DefaultsKey.macInput) private var macInput = AppSettings.defaultMacInput
    @AppStorage(DefaultsKey.pcInput) private var pcInput = AppSettings.defaultPCInput
    @State private var detected: DisplayInputs?
    @State private var detectError: String?
    @State private var detecting = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Monitor") {
                    if detecting {
                        ProgressView().controlSize(.small)
                    } else if let detected {
                        Text(detected.model ?? "Unknown model")
                    } else {
                        Text(detectError ?? "Not detected")
                    }
                }
                if let current = detected?.current {
                    LabeledContent("Showing now", value: InputPreset.title(for: Int(current)))
                }
                Button("Detect Again", action: detect)
                    .disabled(detecting)
            } header: {
                Text("Monitor")
            } footer: {
                Text("Read from the monitor over DDC/CI. The input showing now is this Mac's.")
            }

            Section {
                InputPicker(title: "Mac input", value: $macInput, detected: detectedInputs, current: currentInput)
                InputPicker(title: "PC input", value: $pcInput, detected: detectedInputs, current: currentInput)
            } footer: {
                Text(detectedInputs.isEmpty
                    ? "Input source codes sent over DDC/CI (VCP 0x60). Codes vary by monitor; use Custom if the presets don't work."
                    : "The inputs your monitor supports. Choose the one each machine is plugged into.")
            }
        }
        .formStyle(.grouped)
        .task { detect() }
    }

    private var detectedInputs: [Int] { detected?.inputs.map(Int.init) ?? [] }
    private var currentInput: Int? { detected?.current.map(Int.init) }

    /// Reads the monitor off the main thread (DDC replies take about a second). If the saved Mac input
    /// isn't one the monitor supports, defaults it to the input showing now, which is this Mac's.
    private func detect() {
        detecting = true
        Task {
            let result = await Task.detached { Result { try IOAVDisplaySwitcher().detectInputs() } }.value
            switch result {
            case .success(let inputs):
                detected = inputs
                detectError = nil
                if let current = inputs.current, !inputs.inputs.contains(UInt16(clamping: macInput)) {
                    macInput = Int(current)
                }
            case .failure(let error):
                detected = nil
                detectError = error.localizedDescription
            }
            detecting = false
        }
    }
}

/// The monitor's detected inputs (or the presets, if detection failed) plus a Custom… option that
/// reveals a hex field. A saved value that isn't listed still shows, so it never silently changes.
struct InputPicker: View {
    let title: String
    @Binding var value: Int
    let detected: [Int]
    let current: Int?
    @State private var isCustom = false
    private static let customTag = -1

    var body: some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.self) { input in
                Text(label(input)).tag(input)
            }
            if !options.contains(value) {
                Text(InputPreset.title(for: value) + (detected.isEmpty ? "" : " · Not on this monitor")).tag(value)
            }
            Divider()
            Text("Custom…").tag(Self.customTag)
        }
        if isCustom {
            HexField(title: "\(title) code", value: $value)
        }
    }

    private var options: [Int] {
        detected.isEmpty ? InputPreset.allCases.map(\.rawValue) : detected
    }

    private func label(_ input: Int) -> String {
        InputPreset.title(for: input) + (input == current ? " · Showing now" : "")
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
