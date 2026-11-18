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

/// What the external display reports about its inputs over DDC/CI.
public struct DisplayInputs: Sendable, Hashable {
    /// The model name from the capabilities string, if it has one.
    public let model: String?
    /// Input source values (VCP 0x60) the display supports, in the order it lists them.
    public let inputs: [UInt16]
    /// The input the display is showing now, if it answered.
    public let current: UInt16?

    public init(model: String?, inputs: [UInt16], current: UInt16?) {
        self.model = model
        self.inputs = inputs
        self.current = current
    }
}

/// A Logitech device that this Mac can reach over HID++.
public struct LogitechDevice: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        case keyboard, mouse, other
    }

    public let productID: Int
    public let name: String
    public let kind: Kind

    public init(productID: Int, name: String, kind: Kind = .other) {
        self.productID = productID
        self.name = name
        self.kind = kind
    }

    /// Keyboard or mouse from the device's HID usage pairs (Generic Desktop 0x01, usage 0x06 or 0x02).
    static func kind(usagePairs: [(page: Int, usage: Int)]) -> Kind {
        if usagePairs.contains(where: { $0 == (1, 6) }) { return .keyboard }
        if usagePairs.contains(where: { $0 == (1, 2) }) { return .mouse }
        return .other
    }
}
