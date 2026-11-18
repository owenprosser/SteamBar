import Foundation
import IOKit.hid
import os

/// HID++ 2.0 Change Host over Bluetooth via IOHIDManager. Blocks for up to 2 s waiting for the
/// device to answer; call off the main thread.
public struct HIDHostSwitcher: HostSwitching {
    private static let replyTimeout: TimeInterval = 2

    public init() {}

    private static let sendTimeout: TimeInterval = 0.5
    private static let log = Logger(subsystem: "com.owenprosser.SteamBar", category: "DeskHardware")

    public func switchHost(productID: Int, toChannel channel: Int) throws {
        guard (1...3).contains(channel) else { throw DeskHardwareError.invalidChannel(channel) }
        let connection = try HIDPPConnection(productID: productID)
        let (deviceIndex, result) = try Self.findChangeHostFeature(
            deviceIndices: [HIDPP.deviceIndex, HIDPP.fallbackDeviceIndex],
            send: { try connection.send(HIDPP.getFeatureRequest(HIDPP.changeHostFeature, deviceIndex: $0)) },
            awaitReply: { try connection.awaitResponse(timeout: Self.replyTimeout, HIDPP.parseGetFeatureReply) })
        switch result {
        case .index(let featureIndex):
            // The device drops the Bluetooth link as it switches, so this write may fail or never be
            // acknowledged. That's expected (Solaar does the same), so it's logged, not thrown.
            do {
                try connection.sendBounded(
                    HIDPP.changeHostRequest(featureIndex: featureIndex, channel: channel, deviceIndex: deviceIndex),
                    timeout: Self.sendTimeout)
            } catch {
                Self.log.info("Change-host send ended with \(String(describing: error), privacy: .public); expected as the device switches")
            }
        case .unsupported:
            throw DeskHardwareError.changeHostUnsupported
        case .error(let code):
            throw DeskHardwareError.hidppError(code: code)
        }
    }

    /// Sends getFeature with each device index in turn, moving on only after a `.timeout`.
    /// Returns the index the reply came from (its `report[1]`, which may differ from the one asked) and the reply; throws `.timeout` if none did.
    static func findChangeHostFeature(
        deviceIndices: [UInt8],
        send: (UInt8) throws -> Void,
        awaitReply: () throws -> (deviceIndex: UInt8, result: HIDPP.GetFeatureResult)
    ) throws -> (deviceIndex: UInt8, result: HIDPP.GetFeatureResult) {
        for index in deviceIndices {
            try send(index)
            do {
                return try awaitReply()
            } catch DeskHardwareError.timeout {
                continue
            }
        }
        throw DeskHardwareError.timeout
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
            let pairs = (IOHIDDeviceGetProperty(device, kIOHIDDeviceUsagePairsKey as CFString) as? [[String: Int]] ?? [])
                .compactMap { pair -> (page: Int, usage: Int)? in
                    guard let page = pair[kIOHIDDeviceUsagePageKey], let usage = pair[kIOHIDDeviceUsageKey] else { return nil }
                    return (page, usage)
                }
            return LogitechDevice(productID: productID, name: name, kind: LogitechDevice.kind(usagePairs: pairs))
        }
        return Set(found).sorted { $0.productID < $1.productID }
    }
}
