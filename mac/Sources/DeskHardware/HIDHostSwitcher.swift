import Foundation
import IOKit.hid

/// HID++ 2.0 Change Host over Bluetooth via IOHIDManager. Blocks for up to 2 s waiting for the
/// device to answer; call off the main thread.
public struct HIDHostSwitcher: HostSwitching {
    private static let replyTimeout: TimeInterval = 2

    public init() {}

    public func switchHost(productID: Int, toChannel channel: Int) throws {
        guard (1...3).contains(channel) else { throw DeskHardwareError.invalidChannel(channel) }
        let connection = try HIDPPConnection(productID: productID)
        try connection.send(HIDPP.getFeatureRequest(HIDPP.changeHostFeature))
        switch try connection.awaitResponse(timeout: Self.replyTimeout, HIDPP.parseGetFeature) {
        case .index(let featureIndex):
            // The device drops this connection as it switches, so no reply is awaited.
            try connection.send(HIDPP.changeHostRequest(featureIndex: featureIndex, channel: channel))
        case .unsupported:
            throw DeskHardwareError.changeHostUnsupported
        case .error(let code):
            throw DeskHardwareError.hidppError(code: code)
        }
    }

    /// Bluetooth Logitech devices connected to this Mac that expose HID++, sorted by product ID.
    /// Listing doesn't open the devices, so it needs no Input Monitoring permission.
    public static func connectedDevices() -> [LogitechDevice] {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, HIDPPConnection.matching(productID: nil) as CFDictionary)
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }
        let found = devices.compactMap { device -> LogitechDevice? in
            guard let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int else {
                return nil
            }
            let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Unknown"
            return LogitechDevice(productID: productID, name: name)
        }
        return Set(found).sorted { $0.productID < $1.productID }
    }
}
