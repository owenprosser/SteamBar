import Testing
@testable import DeskHardware

struct DDCTests {
    @Test func setInputPacketForDisplayPort1() {
        // 0x6E ^ 0x51 ^ 0x84 ^ 0x03 ^ 0x60 ^ 0x00 ^ 0x0F == 0xD7
        #expect(DDC.setVCPPacket(code: 0x60, value: 0x0F) == [0x84, 0x03, 0x60, 0x00, 0x0F, 0xD7])
    }

    @Test func setPacketSplitsValueIntoHighAndLowBytes() {
        // 0x6E ^ 0x51 ^ 0x84 ^ 0x03 ^ 0x60 ^ 0x01 ^ 0x11 == 0xC8
        #expect(DDC.setVCPPacket(code: 0x60, value: 0x0111) == [0x84, 0x03, 0x60, 0x01, 0x11, 0xC8])
    }

    @Test func addressesMatchDDCCI() {
        #expect(DDC.inputSourceVCP == 0x60)
        #expect(DDC.chipAddress == 0x37)
        #expect(DDC.hostAddress == 0x51)
    }
}

struct DDCReadTests {
    @Test func getPacketForInputSource() {
        // 0x6E ^ 0x51 ^ 0x82 ^ 0x01 ^ 0x60 == 0xDC
        #expect(DDC.getVCPPacket(code: 0x60) == [0x82, 0x01, 0x60, 0xDC])
    }

    @Test func capabilitiesPacketCarriesOffset() {
        // 0x6E ^ 0x51 ^ 0x83 ^ 0xF3 ^ 0x00 ^ 0x20 == 0x6F
        #expect(DDC.capabilitiesPacket(offset: 0x20) == [0x83, 0xF3, 0x00, 0x20, 0x6F])
    }

    @Test func parsesCurrentInputFromReply() {
        let reply = withReplyChecksum([0x6E, 0x88, 0x02, 0x00, 0x60, 0x00, 0x00, 0x12, 0x00, 0x11])
        #expect(DDC.parseVCPReply(reply, code: 0x60)?.current == 0x11)
        #expect(DDC.parseVCPReply(reply, code: 0x60)?.maximum == 0x12)
    }

    @Test func rejectsBadVCPReplies() {
        let good: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x60, 0x00, 0x00, 0x12, 0x00, 0x11]
        #expect(DDC.parseVCPReply(good + [0x00], code: 0x60) == nil)            // bad checksum
        #expect(DDC.parseVCPReply(withReplyChecksum(good), code: 0x10) == nil)  // another code
        var unsupported = good
        unsupported[3] = 0x01
        #expect(DDC.parseVCPReply(withReplyChecksum(unsupported), code: 0x60) == nil)
        #expect(DDC.parseVCPReply([0x6E], code: 0x60) == nil)
    }

    @Test func parsesCapabilitiesChunks() {
        let chunk = withReplyChecksum([0x6E, 0x87, 0xE3, 0x00, 0x20] + Array("(vcp".utf8))
        #expect(DDC.parseCapabilitiesReply(chunk, offset: 0x20) == Array("(vcp".utf8))
        #expect(DDC.parseCapabilitiesReply(chunk, offset: 0x00) == nil)
        let end = withReplyChecksum([0x6E, 0x83, 0xE3, 0x00, 0x24])
        #expect(DDC.parseCapabilitiesReply(end + [0, 0], offset: 0x24) == [])
    }

    @Test func findsInputSourcesInLegionCapabilities() {
        let capabilities = "(prot(monitor)model(Lenovo Legion 27Q-10 OLED)vcp(02 14(01 05 06 08 0B 0F) 16 60(11 12 0F) 72(05 78)))"
        #expect(DDC.inputSources(inCapabilities: capabilities) == [0x11, 0x12, 0x0F])
        #expect(DDC.inputSources(inCapabilities: "vcp(02 10 12)") == [])
    }

    @Test func findsModelInCapabilities() {
        #expect(DDC.model(inCapabilities: "(prot(monitor)type(LCD)model(Lenovo Legion 27Q-10 OLED)cmds(01))")
            == "Lenovo Legion 27Q-10 OLED")
        #expect(DDC.model(inCapabilities: "(prot(monitor)vcp(60(11)))") == nil)
    }

    private func withReplyChecksum(_ bytes: [UInt8]) -> [UInt8] {
        bytes + [bytes.reduce(0x50, ^)]
    }
}
