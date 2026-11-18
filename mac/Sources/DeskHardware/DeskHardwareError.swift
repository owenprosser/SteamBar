import Foundation
import IOKit

public enum DeskHardwareError: Error, Equatable, LocalizedError {
    case noExternalDisplay
    case i2cWriteFailed(IOReturn)
    case i2cReadFailed(IOReturn)
    case invalidDDCReply
    case hidOpenFailed(IOReturn)
    case hidWriteFailed(IOReturn)
    case deviceNotFound(productID: Int)
    case invalidChannel(Int)
    case changeHostUnsupported
    case hidppError(code: UInt8)
    case timeout

    public var errorDescription: String? {
        switch self {
        case .noExternalDisplay: "No external display found."
        case .i2cWriteFailed(let code): "The display rejected the DDC command (IOReturn \(Self.hex(code)))."
        case .i2cReadFailed(let code): "Couldn't read the display's DDC reply (IOReturn \(Self.hex(code)))."
        case .invalidDDCReply: "The display's DDC reply was missing or malformed."
        case .hidOpenFailed(let code):
            "Couldn't open the Logitech device (IOReturn \(Self.hex(code))). "
                + "Allow SteamBar in System Settings › Privacy & Security › Input Monitoring."
        case .hidWriteFailed(let code):
            "Couldn't send to the Logitech device (IOReturn \(Self.hex(code)))."
        case .deviceNotFound(let productID):
            "Logitech device 0x\(String(productID, radix: 16, uppercase: true)) "
                + "is not connected to this Mac over Bluetooth."
        case .invalidChannel(let channel): "Easy-Switch channel \(channel) is not 1–3."
        case .changeHostUnsupported: "The device doesn't support Easy-Switch host changes."
        case .hidppError(let code): "The device returned HID++ error \(code)."
        case .timeout: "The device didn't answer."
        }
    }

    private static func hex(_ code: IOReturn) -> String {
        "0x" + String(UInt32(bitPattern: code), radix: 16, uppercase: true)
    }
}
