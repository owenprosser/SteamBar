import Foundation

/// Common DDC/CI VCP 0x60 input source codes. Codes vary by monitor, so Custom is always offered.
public enum InputPreset: Int, CaseIterable, Identifiable, Sendable {
    case displayPort1 = 0x0F
    case displayPort2 = 0x10
    case hdmi1 = 0x11
    case hdmi2 = 0x12
    case usbC = 0x1B

    public var id: Int { rawValue }

    public var name: String {
        switch self {
        case .displayPort1: "DisplayPort 1"
        case .displayPort2: "DisplayPort 2"
        case .hdmi1: "HDMI 1"
        case .hdmi2: "HDMI 2"
        case .usbC: "USB-C"
        }
    }

    public var title: String { Self.title(for: rawValue) }

    /// "HDMI 1 (0x11)" for a preset code, "Input 0x05" for any other.
    public static func title(for value: Int) -> String {
        guard let preset = InputPreset(rawValue: value) else { return "Input \(hex(value))" }
        return "\(preset.name) (\(hex(value)))"
    }

    /// "0x0F" style, at least two digits.
    public static func hex(_ value: Int) -> String {
        String(format: "0x%02X", value)
    }

    /// Accepts "0x0f", "0X0F" or "0F"; nil unless a 16-bit hex number.
    public static func parseHex(_ text: String) -> Int? {
        var digits = text.trimmingCharacters(in: .whitespaces)
        if digits.lowercased().hasPrefix("0x") { digits.removeFirst(2) }
        guard !digits.isEmpty, let value = Int(digits, radix: 16), (0...0xFFFF).contains(value) else { return nil }
        return value
    }
}
