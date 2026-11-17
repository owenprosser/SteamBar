import Testing
@testable import DeskHardware

private func padded(_ bytes: [UInt8]) -> [UInt8] {
    bytes + Array(repeating: 0, count: 20 - bytes.count)
}

struct HIDPPTests {
    @Test func getFeatureRequestAsksRootForChangeHost() {
        #expect(HIDPP.getFeatureRequest(0x1814) == padded([0x11, 0xFF, 0x00, 0x0A, 0x18, 0x14]))
    }

    @Test func changeHostRequestUsesZeroBasedHostIndex() {
        #expect(HIDPP.changeHostRequest(featureIndex: 0x0A, channel: 2) == padded([0x11, 0xFF, 0x0A, 0x1A, 0x01]))
        #expect(HIDPP.changeHostRequest(featureIndex: 0x09, channel: 1) == padded([0x11, 0xFF, 0x09, 0x1A, 0x00]))
    }

    @Test func requestsHonourDeviceIndexOverride() {
        #expect(HIDPP.getFeatureRequest(0x1814, deviceIndex: 0x00) == padded([0x11, 0x00, 0x00, 0x0A, 0x18, 0x14]))
        #expect(
            HIDPP.changeHostRequest(featureIndex: 0x0A, channel: 2, deviceIndex: 0x00)
                == padded([0x11, 0x00, 0x0A, 0x1A, 0x01]))
    }

    @Test func retriesGetFeatureWithFallbackIndexOnTimeout() throws {
        var sent: [UInt8] = []
        var replies: [Result<HIDPP.GetFeatureResult, DeskHardwareError>] = [.failure(.timeout), .success(.index(9))]
        let found = try HIDHostSwitcher.findChangeHostFeature(
            deviceIndices: [0xFF, 0x00], send: { sent.append($0) },
            awaitReply: { try replies.removeFirst().get() })
        #expect(sent == [0xFF, 0x00])
        #expect(found.deviceIndex == 0x00)
        #expect(found.result == .index(9))
    }

    @Test func doesNotRetryWhenFirstIndexAnswers() throws {
        var sent: [UInt8] = []
        let found = try HIDHostSwitcher.findChangeHostFeature(
            deviceIndices: [0xFF, 0x00], send: { sent.append($0) }, awaitReply: { .unsupported })
        #expect(sent == [0xFF])
        #expect(found.deviceIndex == 0xFF)
    }

    @Test func throwsTimeoutWhenBothIndicesTimeOut() {
        #expect(throws: DeskHardwareError.timeout) {
            try HIDHostSwitcher.findChangeHostFeature(
                deviceIndices: [0xFF, 0x00], send: { _ in }, awaitReply: { throw DeskHardwareError.timeout })
        }
    }

    @Test func parsesFeatureIndex() {
        #expect(HIDPP.parseGetFeature(padded([0x11, 0xFF, 0x00, 0x0A, 0x09, 0x00, 0x01])) == .index(0x09))
    }

    @Test func zeroIndexMeansUnsupported() {
        #expect(HIDPP.parseGetFeature(padded([0x11, 0xFF, 0x00, 0x0A, 0x00])) == .unsupported)
    }

    @Test func parsesErrorReply() {
        #expect(HIDPP.parseGetFeature(padded([0x11, 0xFF, 0xFF, 0x00, 0x0A, 0x05])) == .error(code: 0x05))
    }

    @Test func ignoresUnrelatedReports() {
        // Notification from another feature
        #expect(HIDPP.parseGetFeature(padded([0x11, 0xFF, 0x05, 0x00, 0x01])) == nil)
        // Root reply for a different software ID
        #expect(HIDPP.parseGetFeature(padded([0x11, 0xFF, 0x00, 0x01, 0x09])) == nil)
        // Short report
        #expect(HIDPP.parseGetFeature([0x10, 0xFF, 0x00]) == nil)
    }
}
