import DeskHardware
import Foundation

/// Parses decimal ("15") or hex ("0x0f").
func parseNumber(_ text: String) -> Int? {
    text.lowercased().hasPrefix("0x") ? Int(text.dropFirst(2), radix: 16) : Int(text)
}

func usage() -> Never {
    print("""
        usage: steambar-cli ddc-input <value>     set monitor input source (VCP 0x60), e.g. 0x0f
        """)
    exit(64)
}

let args = Array(CommandLine.arguments.dropFirst())
do {
    switch args.first {
    case "ddc-input":
        guard args.count == 2, let value = parseNumber(args[1]), let input = UInt16(exactly: value) else { usage() }
        try IOAVDisplaySwitcher().setInput(input)
    default:
        usage()
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
