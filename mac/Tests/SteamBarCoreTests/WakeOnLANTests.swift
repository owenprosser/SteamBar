import Testing
@testable import SteamBarCore

struct MACAddressTests {
    @Test func parsesColonAndDashForms() {
        let expected: [UInt8] = [0xAA, 0xBB, 0xCC, 0x01, 0x02, 0x03]
        #expect(MACAddress("AA:BB:CC:01:02:03")?.bytes == expected)
        #expect(MACAddress("aa-bb-cc-01-02-03")?.bytes == expected)
        #expect(MACAddress(" aa:bb:cc:01:02:03 ")?.bytes == expected)
    }

    @Test func rejectsMalformed() {
        #expect(MACAddress("") == nil)
        #expect(MACAddress("AA:BB:CC:01:02") == nil)
        #expect(MACAddress("AA:BB:CC:01:02:03:04") == nil)
        #expect(MACAddress("AA:BB:CC:01:02:ZZ") == nil)
        #expect(MACAddress("AAA:BB:CC:01:02:03") == nil)
    }

    @Test func formatsUppercaseColons() {
        #expect(MACAddress("aa-bb-cc-01-02-03")?.description == "AA:BB:CC:01:02:03")
    }
}

struct WakeOnLANTests {
    @Test func magicPacketIsSyncStreamThenSixteenRepeats() throws {
        let mac = try #require(MACAddress("AA:BB:CC:01:02:03"))
        let packet = WakeOnLAN.magicPacket(for: mac)
        #expect(packet.count == 102)
        #expect(Array(packet[0..<6]) == Array(repeating: 0xFF, count: 6))
        for repeatIndex in 0..<16 {
            let start = 6 + repeatIndex * 6
            #expect(Array(packet[start..<start + 6]) == mac.bytes)
        }
    }
}
