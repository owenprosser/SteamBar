import OSLog

private let logger = Logger(subsystem: "com.owenprosser.SteamBar", category: "DeskHardware")

/// Logs what it would do instead of touching the display; for development away from the desk.
public struct LoggingDisplaySwitcher: DisplaySwitching {
    public init() {}

    public func setInput(_ value: UInt16) throws {
        logger.info("Display (logging only): set input to 0x\(String(value, radix: 16, uppercase: true), privacy: .public)")
    }
}

/// Logs what it would do instead of touching any device; for development away from the desk.
public struct LoggingHostSwitcher: HostSwitching {
    public init() {}

    public func switchHost(productID: Int, toChannel channel: Int) throws {
        logger.info("Device (logging only): switch 0x\(String(productID, radix: 16, uppercase: true), privacy: .public) to channel \(channel, privacy: .public)")
    }
}
