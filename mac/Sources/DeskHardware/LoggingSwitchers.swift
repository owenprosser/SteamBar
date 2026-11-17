import OSLog

private let logger = Logger(subsystem: "com.owenprosser.SteamBar", category: "DeskHardware")

/// Stand-in until the real DDC implementation lands; logs what it would do.
public struct LoggingDisplaySwitcher: DisplaySwitching {
    public init() {}

    public func setInput(_ value: UInt16) throws {
        logger.info("Display placeholder: set input to 0x\(String(value, radix: 16, uppercase: true), privacy: .public)")
    }
}

/// Stand-in until the real HID++ implementation lands; logs what it would do.
public struct LoggingHostSwitcher: HostSwitching {
    public init() {}

    public func switchHost(productID: Int, toChannel channel: Int) throws {
        logger.info("Device placeholder: switch 0x\(String(productID, radix: 16, uppercase: true), privacy: .public) to channel \(channel, privacy: .public)")
    }
}
