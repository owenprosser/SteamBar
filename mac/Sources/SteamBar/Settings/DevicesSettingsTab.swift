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
                channelPicker("Mac channel", selection: $macChannel)
                channelPicker("PC channel", selection: $pcChannel)
            }
            .disabled(!enabled)
        }
    }

    private func channelPicker(_ label: String, selection: Binding<Int>) -> some View {
        Picker(label, selection: selection) {
            ForEach(1...3, id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.segmented)
    }
}
