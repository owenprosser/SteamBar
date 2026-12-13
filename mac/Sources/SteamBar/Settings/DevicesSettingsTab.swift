import AppKit
import DeskHardware
import SteamBarCore
import SwiftUI

struct DevicesSettingsTab: View {
    @AppStorage(DefaultsKey.keyboard.enabled) private var keyboardEnabled = DeviceConfig.keyboardDefault.enabled
    @AppStorage(DefaultsKey.mouse.enabled) private var mouseEnabled = DeviceConfig.mouseDefault.enabled

    var body: some View {
        Form {
            if keyboardEnabled || mouseEnabled {
                InputMonitoringSection()
            }
            DeviceSection(title: "Keyboard", kind: .keyboard, keys: DefaultsKey.keyboard, fallback: .keyboardDefault)
            DeviceSection(title: "Mouse", kind: .mouse, keys: DefaultsKey.mouse, fallback: .mouseDefault)
            Section {
            } footer: {
                Text("Lists Logitech devices connected to this Mac over Bluetooth. Choose Other… to enter a product ID by hand. Channels are the Easy-Switch numbers printed on the device.")
            }
        }
        .formStyle(.grouped)
    }
}

struct DeviceSection: View {
    let title: String
    let kind: LogitechDevice.Kind
    @AppStorage private var enabled: Bool
    @AppStorage private var productID: Int
    @AppStorage private var macChannel: Int
    @AppStorage private var pcChannel: Int
    /// Connected devices of this section's kind, plus any whose kind is unknown; nil until the first check finishes.
    @State private var devices: [LogitechDevice]?
    @State private var enteringOther = false
    /// Set once the user picks a device, so the connected default never overrides their choice.
    @State private var userChose = false

    private static let statusInterval: Duration = .seconds(3)
    private static let otherTag = -1

    init(title: String, kind: LogitechDevice.Kind, keys: DefaultsKey.Device, fallback: DeviceConfig) {
        self.title = title
        self.kind = kind
        _enabled = AppStorage(wrappedValue: fallback.enabled, keys.enabled)
        _productID = AppStorage(wrappedValue: fallback.productID, keys.productID)
        _macChannel = AppStorage(wrappedValue: fallback.macChannel, keys.macChannel)
        _pcChannel = AppStorage(wrappedValue: fallback.pcChannel, keys.pcChannel)
    }

    var body: some View {
        Section(title) {
            Toggle("Switch with desk", isOn: $enabled)
            Group {
                Picker("Device", selection: selection) {
                    ForEach(devices ?? [], id: \.self) { device in
                        Text("\(device.name) (\(InputPreset.hex(device.productID)))").tag(device.productID)
                    }
                    if !isConnected {
                        Text("\(savedName) (\(InputPreset.hex(productID))) · Not connected").tag(productID)
                    }
                    Divider()
                    Text("Other…").tag(Self.otherTag)
                }
                if enteringOther {
                    HexField(title: "Product ID", value: $productID)
                }
                LabeledContent("Status") { status }
                channelPicker("Mac channel", selection: $macChannel)
                channelPicker("PC channel", selection: $pcChannel)
            }
            .disabled(!enabled)
        }
        .task { await watchDevices() }
    }

    private var selection: Binding<Int> {
        Binding {
            enteringOther ? Self.otherTag : productID
        } set: { tag in
            userChose = true
            enteringOther = tag == Self.otherTag
            if tag != Self.otherTag { productID = tag }
        }
    }

    private var connectedDevice: LogitechDevice? {
        devices?.first { $0.productID == productID }
    }

    private var isConnected: Bool { connectedDevice != nil }

    private var savedName: String { AgentConfigFile.knownNames[productID] ?? "Unknown device" }

    @ViewBuilder private var status: some View {
        if devices == nil {
            ProgressView().controlSize(.small)
        } else if let device = connectedDevice {
            Label {
                Text("\(device.name) (\(InputPreset.hex(device.productID))) · Connected")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(.green)
            }
        } else {
            Label {
                Text("\(InputPreset.hex(productID)) · Not connected")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(.secondary)
            }
        }
    }

    /// Rechecks connected devices every few seconds while the tab is open (off the main thread, as
    /// IOKit enumeration can stall). If the saved device isn't connected and the user hasn't picked
    /// one yet, defaults to the first connected device of this kind.
    private func watchDevices() async {
        while !Task.isCancelled {
            let found = await Task.detached { HIDHostSwitcher.connectedDevices() }.value
            guard !Task.isCancelled else { return }
            devices = found.filter { $0.kind == kind || $0.kind == .other }
            if !userChose, !enteringOther, !isConnected,
               let first = found.first(where: { $0.kind == kind }) {
                productID = first.productID
            }
            try? await Task.sleep(for: Self.statusInterval)
        }
    }

    private func channelPicker(_ label: String, selection: Binding<Int>) -> some View {
        Picker(label, selection: selection) {
            ForEach(1...3, id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.segmented)
    }
}

/// Shown while SteamBar can't open HID devices, which is what moves the keyboard and mouse.
/// Rechecks every couple of seconds, so it goes away once the permission is turned on.
struct InputMonitoringSection: View {
    @State private var access = InputMonitoring.current
    @State private var resetError: String?

    private static let checkInterval: Duration = .seconds(2)

    var body: some View {
        Group {
            if access != .granted {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(access == .denied ? "Input Monitoring is off for SteamBar" : "SteamBar needs Input Monitoring")
                                .font(.headline)
                            Text("Without it, SteamBar can't switch your keyboard or mouse. Turn SteamBar on in System Settings › Privacy & Security › Input Monitoring, then quit and reopen SteamBar.")
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    }
                    HStack {
                        if access == .notDetermined {
                            Button("Allow…") {
                                InputMonitoring.request()
                                NSWorkspace.shared.open(InputMonitoring.settingsURL)
                            }
                        } else {
                            Button("Open Input Monitoring Settings") {
                                NSWorkspace.shared.open(InputMonitoring.settingsURL)
                            }
                            Button("Reset…") { reset() }
                                .help("For when SteamBar is already on in the list but switching still fails.")
                        }
                    }
                } footer: {
                    if let resetError {
                        Text("Couldn't reset: \(resetError)").foregroundStyle(.red)
                    } else if access == .denied {
                        Text("Already on in the list? It was allowed for a different copy of SteamBar, such as one built from source. Click Reset, then turn SteamBar on again.")
                    }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                access = InputMonitoring.current
                try? await Task.sleep(for: Self.checkInterval)
            }
        }
    }

    private func reset() {
        do {
            try InputMonitoring.reset(bundleID: Bundle.main.bundleIdentifier ?? "com.owenprosser.SteamBar")
            resetError = nil
            access = InputMonitoring.current
            NSWorkspace.shared.open(InputMonitoring.settingsURL)
        } catch {
            resetError = error.localizedDescription
        }
    }
}
