/// Logitech HID++ 2.0 long reports, as used over direct Bluetooth.
///
/// Layout: `[0x11, deviceIndex, featureIndex, (function << 4) | softwareID, params × 16]`.
/// Feature index 0 is the Root feature; errors come back with feature index 0xFF.
public enum HIDPP {
    public static let longReportID: UInt8 = 0x11
    public static let longReportLength = 20
    /// Default device index for a device connected directly over Bluetooth (not via a receiver).
    /// Some firmware answers only to 0x00 instead; `HIDHostSwitcher` retries with `fallbackDeviceIndex`.
    public static let deviceIndex: UInt8 = 0xFF
    public static let fallbackDeviceIndex: UInt8 = 0x00
    public static let changeHostFeature: UInt16 = 0x1814
    /// Arbitrary non-zero tag echoed in replies, so ours can be told apart from notifications.
    public static let softwareID: UInt8 = 0x0A

    static let rootFeatureIndex: UInt8 = 0x00
    static let errorFeatureIndex: UInt8 = 0xFF

    public enum GetFeatureResult: Equatable, Sendable {
        case index(UInt8)
        case unsupported
        case error(code: UInt8)
    }

    static func request(
        deviceIndex: UInt8, featureIndex: UInt8, function: UInt8, params: [UInt8] = []
    ) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: longReportLength)
        report[0] = longReportID
        report[1] = deviceIndex
        report[2] = featureIndex
        report[3] = (function << 4) | softwareID
        for (offset, byte) in params.prefix(longReportLength - 4).enumerated() {
            report[4 + offset] = byte
        }
        return report
    }

    /// Root.getFeature(featureID): asks which index the device uses for `feature`.
    public static func getFeatureRequest(_ feature: UInt16, deviceIndex: UInt8 = HIDPP.deviceIndex) -> [UInt8] {
        request(deviceIndex: deviceIndex, featureIndex: rootFeatureIndex, function: 0, params: [UInt8(feature >> 8), UInt8(feature & 0xFF)])
    }

    /// ChangeHost.setCurrentHost: `channel` is the Easy-Switch number printed on the device (1–3).
    public static func changeHostRequest(
        featureIndex: UInt8, channel: Int, deviceIndex: UInt8 = HIDPP.deviceIndex
    ) -> [UInt8] {
        precondition((1...3).contains(channel), "Easy-Switch channel must be 1–3")
        return request(deviceIndex: deviceIndex, featureIndex: featureIndex, function: 1, params: [UInt8(channel - 1)])
    }

    /// Interprets a reply to `getFeatureRequest`; nil if the report is something else.
    public static func parseGetFeature(_ report: [UInt8]) -> GetFeatureResult? {
        guard report.count >= 7, report[0] == longReportID else { return nil }
        let requestFunctionByte = softwareID // function 0
        if report[2] == errorFeatureIndex, report[3] == rootFeatureIndex, report[4] == requestFunctionByte {
            return .error(code: report[5])
        }
        guard report[2] == rootFeatureIndex, report[3] == requestFunctionByte else { return nil }
        return report[4] == 0 ? .unsupported : .index(report[4])
    }

    /// Like `parseGetFeature`, but also returns the device index the reply came from (`report[1]`),
    /// which is the index to use for the follow-up request.
    public static func parseGetFeatureReply(_ report: [UInt8]) -> (deviceIndex: UInt8, result: GetFeatureResult)? {
        guard let result = parseGetFeature(report) else { return nil }
        return (report[1], result)
    }
}
