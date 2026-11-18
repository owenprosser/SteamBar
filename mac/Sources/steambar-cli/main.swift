import DeskHardware
import Foundation

/// Parses decimal ("15") or hex ("0x0f").
func parseNumber(_ text: String) -> Int? {
    text.lowercased().hasPrefix("0x") ? Int(text.dropFirst(2), radix: 16) : Int(text)
}

func hex(_ value: UInt16) -> String {
    String(format: "0x%02X", value)
}

func usage() -> Never {
    print("""
        usage: steambar-cli ddc-input <value>                 set monitor input source (VCP 0x60), e.g. 0x0f
               steambar-cli ddc-get                           show the monitor's current input source
               steambar-cli ddc-caps                          show the monitor's capabilities and input sources
               steambar-cli hid-list                          list connected Logitech HID++ devices
               steambar-cli hid-switch <productID> <channel>  move a device to Easy-Switch channel 1-3
        """)
    exit(64)
}

let args = Array(CommandLine.arguments.dropFirst())
do {
    switch args.first {
    case "ddc-input":
        guard args.count == 2, let value = parseNumber(args[1]), let input = UInt16(exactly: value) else { usage() }
        try IOAVDisplaySwitcher().setInput(input)
    case "ddc-get":
        guard args.count == 1 else { usage() }
        print(hex(try IOAVDisplaySwitcher().currentInput()))
    case "ddc-caps":
        guard args.count == 1 else { usage() }
        let capabilities = try IOAVDisplaySwitcher().capabilities()
        print(capabilities)
        print("Input sources: " + DDC.inputSources(inCapabilities: capabilities).map(hex).joined(separator: " "))
    case "hid-list":
        guard args.count == 1 else { usage() }
        for device in HIDHostSwitcher.connectedDevices() {
            print("0x" + String(device.productID, radix: 16, uppercase: true) + "  " + device.name)
        }
    case "hid-switch":
        guard args.count == 3, let productID = parseNumber(args[1]), let channel = parseNumber(args[2]),
              (1...3).contains(channel)
        else { usage() }
        try HIDHostSwitcher().switchHost(productID: productID, toChannel: channel)
    default:
        usage()
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error.localizedDescription) (\(error))\n".utf8))
    exit(1)
}
