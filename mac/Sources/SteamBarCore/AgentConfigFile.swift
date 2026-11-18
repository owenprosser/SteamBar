import Foundation

/// Writes the PC agent's `%APPDATA%\SteamBarAgent\config.json` from the Mac's settings, so the two
/// sides agree on token, port, inputs and devices.
public enum AgentConfigFile {
    /// Bluetooth product IDs of common Logitech devices, for naming them in the config.
    public static let knownNames = [
        0xB35B: "MX Keys", 0xB378: "MX Keys S", 0xB369: "MX Keys Mini",
        0xB023: "MX Master 3", 0xB034: "MX Master 3S",
    ]

    /// Indented JSON in the agent's format, with input codes and product IDs as hex strings.
    /// Both devices are always listed (disabled ones with `enabled: false`) so they're easy to turn on later.
    public static func json(settings: AppSettings, token: String) -> String {
        let devices = [(settings.keyboard, "Keyboard"), (settings.mouse, "Mouse")].map { device, fallbackName in
            """
                {
                  "name": \(quoted(knownNames[device.productID] ?? fallbackName)),
                  "productId": \(quoted(InputPreset.hex(device.productID))),
                  "macChannel": \(device.macChannel),
                  "pcChannel": \(device.pcChannel),
                  "enabled": \(device.enabled)
                }
            """
        }
        return """
            {
              "token": \(quoted(token.trimmingCharacters(in: .whitespacesAndNewlines))),
              "port": \(settings.agentPort),
              "macInput": \(quoted(InputPreset.hex(settings.macInput))),
              "pcInput": \(quoted(InputPreset.hex(settings.pcInput))),
              "devices": [
            \(devices.joined(separator: ",\n"))
              ]
            }

            """
    }

    /// A JSON string literal, escaped by JSONEncoder.
    private static func quoted(_ text: String) -> String {
        let data = (try? JSONEncoder().encode(text)) ?? Data("\"\"".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}
