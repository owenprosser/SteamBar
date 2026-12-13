import Foundation

/// UserDefaults keys, shared by `AppSettings` and the Settings views' `@AppStorage`.
public enum DefaultsKey {
    public static let agentHost = "agentHost"
    public static let agentPort = "agentPort"
    public static let macAddress = "macAddress"
    public static let steamID = "steamID"
    public static let macInput = "macInput"
    public static let pcInput = "pcInput"
    public static let artworkStyle = "artworkStyle"

    public struct Device: Sendable {
        public let enabled: String
        public let productID: String
        public let macChannel: String
        public let pcChannel: String

        init(_ prefix: String) {
            enabled = "\(prefix)Enabled"
            productID = "\(prefix)ProductID"
            macChannel = "\(prefix)MacChannel"
            pcChannel = "\(prefix)PCChannel"
        }
    }

    public static let keyboard = Device("keyboard")
    public static let mouse = Device("mouse")
}

/// A Logitech device that follows the desk, and its Easy-Switch channel (1–3) on each machine.
public struct DeviceConfig: Sendable, Equatable {
    public var enabled: Bool
    public var productID: Int
    public var macChannel: Int
    public var pcChannel: Int

    public init(enabled: Bool, productID: Int, macChannel: Int, pcChannel: Int) {
        self.enabled = enabled
        self.productID = productID
        self.macChannel = macChannel
        self.pcChannel = pcChannel
    }

    /// MX Keys over Bluetooth.
    public static let keyboardDefault = DeviceConfig(enabled: true, productID: 0xB35B, macChannel: 1, pcChannel: 2)
    /// MX Master 3S over Bluetooth.
    public static let mouseDefault = DeviceConfig(enabled: false, productID: 0xB034, macChannel: 1, pcChannel: 2)
}

public enum DeskSide: Sendable {
    case mac, pc
}

public struct DeviceTarget: Sendable, Equatable {
    public var productID: Int
    public var channel: Int

    public init(productID: Int, channel: Int) {
        self.productID = productID
        self.channel = channel
    }
}

/// Everything that has to change to hand the desk to one machine.
public struct DeskTarget: Sendable, Equatable {
    public var displayInput: UInt16
    public var devices: [DeviceTarget]

    public init(displayInput: UInt16, devices: [DeviceTarget]) {
        self.displayInput = displayInput
        self.devices = devices
    }
}

/// Snapshot of the non-secret settings.
public struct AppSettings: Sendable, Equatable {
    public static let defaultPort = 47830
    public static let defaultMacInput = InputPreset.displayPort1.rawValue
    public static let defaultPCInput = InputPreset.hdmi1.rawValue

    public var agentHost: String
    public var agentPort: Int
    public var macAddress: String
    public var steamID: String
    public var macInput: Int
    public var pcInput: Int
    public var keyboard: DeviceConfig
    public var mouse: DeviceConfig
    public var artworkStyle: ArtworkStyle

    public static func load(from defaults: UserDefaults) -> AppSettings {
        func int(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        func device(_ keys: DefaultsKey.Device, _ fallback: DeviceConfig) -> DeviceConfig {
            DeviceConfig(
                enabled: bool(keys.enabled, fallback.enabled),
                productID: int(keys.productID, fallback.productID),
                macChannel: int(keys.macChannel, fallback.macChannel),
                pcChannel: int(keys.pcChannel, fallback.pcChannel))
        }
        return AppSettings(
            agentHost: defaults.string(forKey: DefaultsKey.agentHost) ?? "",
            agentPort: int(DefaultsKey.agentPort, defaultPort),
            macAddress: defaults.string(forKey: DefaultsKey.macAddress) ?? "",
            steamID: defaults.string(forKey: DefaultsKey.steamID) ?? "",
            macInput: int(DefaultsKey.macInput, defaultMacInput),
            pcInput: int(DefaultsKey.pcInput, defaultPCInput),
            keyboard: device(DefaultsKey.keyboard, .keyboardDefault),
            mouse: device(DefaultsKey.mouse, .mouseDefault),
            artworkStyle: defaults.string(forKey: DefaultsKey.artworkStyle).flatMap(ArtworkStyle.init) ?? .default)
    }

    public func target(for side: DeskSide) -> DeskTarget {
        DeskTarget(
            displayInput: UInt16(clamping: side == .pc ? pcInput : macInput),
            devices: [keyboard, mouse].filter(\.enabled).map {
                DeviceTarget(productID: $0.productID, channel: side == .pc ? $0.pcChannel : $0.macChannel)
            })
    }
}
