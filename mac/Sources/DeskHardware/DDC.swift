/// DDC/CI packets as written over I2C to the display, and parsers for its replies.
public enum DDC {
    /// VCP code for the monitor's input source.
    public static let inputSourceVCP: UInt8 = 0x60
    /// I2C address of the display's DDC/CI endpoint.
    public static let chipAddress: UInt8 = 0x37
    /// Source (host) address; also the I2C data address used by IOAVService.
    public static let hostAddress: UInt8 = 0x51
    /// Destination address of the display, included only in the checksum.
    static let displayWriteAddress: UInt8 = 0x6E
    /// Source address the display puts in its replies' checksum.
    static let replyChecksumSeed: UInt8 = 0x50
    /// Bytes to read for a Get VCP reply.
    public static let vcpReplyLength = 11
    /// Bytes to read for one capabilities chunk (up to 32 bytes of text plus header and checksum).
    public static let capabilitiesReplyLength = 38

    /// Payload for Set VCP Feature: length byte, opcode, VCP code, value (big-endian), checksum.
    public static func setVCPPacket(code: UInt8, value: UInt16) -> [UInt8] {
        withChecksum([0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    /// Payload for Get VCP Feature.
    public static func getVCPPacket(code: UInt8) -> [UInt8] {
        withChecksum([0x82, 0x01, code])
    }

    /// Payload for Capabilities Request, starting `offset` bytes into the capabilities string.
    public static func capabilitiesPacket(offset: UInt16) -> [UInt8] {
        withChecksum([0x83, 0xF3, UInt8(offset >> 8), UInt8(offset & 0xFF)])
    }

    /// Get VCP Feature reply: 0x6E, length, 0x02, result, code, type, max (2), current (2), checksum.
    /// Nil if malformed, for another code, or the display reports the code unsupported.
    public static func parseVCPReply(_ reply: [UInt8], code: UInt8) -> (current: UInt16, maximum: UInt16)? {
        guard reply.count >= vcpReplyLength, hasValidChecksum(Array(reply.prefix(vcpReplyLength))),
              reply[2] == 0x02, reply[3] == 0x00, reply[4] == code
        else { return nil }
        return (UInt16(reply[8]) << 8 | UInt16(reply[9]), UInt16(reply[6]) << 8 | UInt16(reply[7]))
    }

    /// Capabilities reply: 0x6E, 0x80 | length, 0xE3, offset (2), text, checksum. Returns the text,
    /// empty at the end of the string; nil if malformed or for another offset.
    public static func parseCapabilitiesReply(_ reply: [UInt8], offset: UInt16) -> [UInt8]? {
        guard reply.count >= 6, reply[1] & 0x80 != 0 else { return nil }
        let length = Int(reply[1] & 0x7F)
        guard length >= 3, reply.count >= length + 3, hasValidChecksum(Array(reply.prefix(length + 3))),
              reply[2] == 0xE3, UInt16(reply[3]) << 8 | UInt16(reply[4]) == offset
        else { return nil }
        return Array(reply[5..<(length + 2)])
    }

    /// Input source values listed under `60(...)` in a capabilities string, e.g. "60(0F 11 12)".
    public static func inputSources(inCapabilities capabilities: String) -> [UInt16] {
        guard let range = capabilities.range(of: #"(?<![0-9A-Fa-f])60\(([0-9A-Fa-f ]*)\)"#, options: .regularExpression)
        else { return [] }
        return capabilities[range].dropFirst(3).dropLast()
            .split(separator: " ").compactMap { UInt16($0, radix: 16) }
    }

    /// The model name in a capabilities string, e.g. "Lenovo Legion 27Q-10 OLED" from "model(...)".
    public static func model(inCapabilities capabilities: String) -> String? {
        guard let range = capabilities.range(of: #"model\(([^()]*)\)"#, options: .regularExpression) else { return nil }
        let name = capabilities[range].dropFirst(6).dropLast().trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    private static func withChecksum(_ packet: [UInt8]) -> [UInt8] {
        packet + [packet.reduce(displayWriteAddress ^ hostAddress, ^)]
    }

    private static func hasValidChecksum(_ reply: [UInt8]) -> Bool {
        reply.dropLast().reduce(replyChecksumSeed, ^) == reply.last
    }
}
