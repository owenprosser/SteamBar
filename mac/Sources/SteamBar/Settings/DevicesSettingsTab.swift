import DeskHardware
import SteamBarCore
import SwiftUI

struct DevicesSettingsTab: View {
    var body: some View {
        Form {
            DeviceSection(title: "Keyboard", keys: DefaultsKey.keyboard, fallback: .keyboardDefault)
            DeviceSection(title: "Mouse", keys: DefaultsKey.mouse, fallback: .mouseDefault)
            Section {
            } footer: {
                Text("Bluetooth product IDs: MX Keys 0xB35B, MX Keys S 0xB378, MX Master 3 0xB023, MX Master 3S 0xB034. Channels are the Easy-Switch numbers printed on the device.")
            }
        }
        .formStyle(.grouped)
    }
}

struct DeviceSection: View {
    let title: String
    @AppStorage private var enabled: Bool
    @AppStorage private var productID: Int
    @AppStorage private var macChannel: Int
    @AppStorage private var pcChannel: Int
    @State private var detected: [LogitechDevice] = []
    @State private var detecting = false
    @State private var showingDetected = false

    init(title: String, keys: DefaultsKey.Device, fallback: DeviceConfig) {
        self.title = title
        _enabled = AppStorage(wrappedValue: fallback.enabled, keys.enabled)
        _productID = AppStorage(wrappedValue: fallback.productID, keys.productID)
        _macChannel = AppStorage(wrappedValue: fallback.macChannel, keys.macChannel)
        _pcChannel = AppStorage(wrappedValue: fallback.pcChannel, keys.pcChannel)
    }

    var body: some View {
        Section(title) {
            Toggle("Switch with desk", isOn: $enabled)
            Group {
                HexField(title: "Product ID", value: $productID)
                HStack {
                    Button("Detect…", action: detect)
                        .disabled(detecting)
                    if detecting { ProgressView().controlSize(.small) }
                }
                channelPicker("Mac channel", selection: $macChannel)
                channelPicker("PC channel", selection: $pcChannel)
            }
            .disabled(!enabled)
        }
        .confirmationDialog(
            detected.isEmpty ? "No Logitech devices found" : "Choose your \(title.lowercased())",
            isPresented: $showingDetected, titleVisibility: .visible
        ) {
            ForEach(detected, id: \.self) { device in
                Button("\(device.name) (\(InputPreset.hex(device.productID)))") { productID = device.productID }
            }
        } message: {
            Text(detected.isEmpty
                ? "Connect the device to this Mac over Bluetooth, then try again."
                : "Logitech devices connected to this Mac over Bluetooth.")
        }
    }

    /// Lists connected devices off the main thread (IOKit enumeration can stall), then offers them.
    private func detect() {
        detecting = true
        Task {
            detected = await Task.detached { HIDHostSwitcher.connectedDevices() }.value
            detecting = false
            showingDetected = true
        }
    }

    private func channelPicker(_ label: String, selection: Binding<Int>) -> some View {
        Picker(label, selection: selection) {
            ForEach(1...3, id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.segmented)
    }
}
