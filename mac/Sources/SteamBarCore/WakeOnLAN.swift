import Darwin
import Foundation

public struct MACAddress: Equatable, Sendable, CustomStringConvertible {
    public let bytes: [UInt8]

    /// Accepts "AA:BB:CC:DD:EE:FF" or Windows-style "aa-bb-cc-dd-ee-ff".
    public init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == ":" || $0 == "-" })
        guard parts.count == 6 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard part.count == 2, let byte = UInt8(part, radix: 16) else { return nil }
            bytes.append(byte)
        }
        self.bytes = bytes
    }

    public var description: String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}

public enum WakeOnLAN {
    /// Six 0xFF bytes followed by the MAC address sixteen times.
    public static func magicPacket(for mac: MACAddress) -> [UInt8] {
        Array(repeating: 0xFF, count: 6) + Array([[UInt8]](repeating: mac.bytes, count: 16).joined())
    }

    /// Broadcasts the magic packet on the local network (UDP 255.255.255.255).
    public static func send(to mac: MACAddress, port: UInt16 = 9) throws {
        let socketFD = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard socketFD >= 0 else { throw SteamBarError.wakeFailed(errno: errno) }
        defer { close(socketFD) }

        var broadcast: Int32 = 1
        guard setsockopt(socketFD, SOL_SOCKET, SO_BROADCAST, &broadcast, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            throw SteamBarError.wakeFailed(errno: errno)
        }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = in_addr_t(0xFFFF_FFFF)

        let packet = magicPacket(for: mac)
        let sent = packet.withUnsafeBytes { buffer in
            withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(socketFD, buffer.baseAddress, buffer.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent == packet.count else { throw SteamBarError.wakeFailed(errno: errno) }
    }
}

public protocol WakeSending: Sendable {
    func wake(_ mac: MACAddress) throws
}

public struct WakeOnLANSender: WakeSending {
    public init() {}

    public func wake(_ mac: MACAddress) throws {
        try WakeOnLAN.send(to: mac)
    }
}
