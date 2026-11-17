/// DDC/CI "Set VCP Feature" packets, as written over I2C to the display.
public enum DDC {
    /// VCP code for the monitor's input source.
    public static let inputSourceVCP: UInt8 = 0x60
    /// I2C address of the display's DDC/CI endpoint.
    public static let chipAddress: UInt8 = 0x37
    /// Source (host) address; also the I2C data address used by IOAVService.
    public static let hostAddress: UInt8 = 0x51
    /// Destination address of the display, included only in the checksum.
    static let displayWriteAddress: UInt8 = 0x6E

    /// Payload for Set VCP Feature: length byte, opcode, VCP code, value (big-endian), checksum.
    public static func setVCPPacket(code: UInt8, value: UInt16) -> [UInt8] {
        var packet: [UInt8] = [0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)]
        packet.append(packet.reduce(displayWriteAddress ^ hostAddress, ^))
        return packet
    }
}
