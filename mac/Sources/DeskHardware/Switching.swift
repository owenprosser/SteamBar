/// Switches the shared monitor's input source (DDC/CI VCP 0x60).
public protocol DisplaySwitching: Sendable {
    /// `value` is the monitor-specific input code, e.g. 0x0F for DisplayPort 1.
    func setInput(_ value: UInt16) throws
}

/// Moves a Logitech Easy-Switch device to another host channel (HID++ Change Host).
public protocol HostSwitching: Sendable {
    /// `channel` is the Easy-Switch number printed on the device (1–3).
    /// May block while waiting for the device; call off the main thread.
    func switchHost(productID: Int, toChannel channel: Int) throws
}

/// A Logitech device that this Mac can reach over HID++.
public struct LogitechDevice: Sendable, Hashable {
    public let productID: Int
    public let name: String

    public init(productID: Int, name: String) {
        self.productID = productID
        self.name = name
    }
}
