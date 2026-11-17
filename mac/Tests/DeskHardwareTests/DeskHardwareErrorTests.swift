import Foundation
import Testing
@testable import DeskHardware

struct DeskHardwareErrorTests {
    @Test func messagesAreReadable() {
        #expect(DeskHardwareError.noExternalDisplay.localizedDescription == "No external display found.")
        #expect(DeskHardwareError.deviceNotFound(productID: 0xB35B).localizedDescription
            == "Logitech device 0xB35B is not connected to this Mac over Bluetooth.")
        #expect(DeskHardwareError.invalidChannel(4).localizedDescription == "Easy-Switch channel 4 is not 1–3.")
    }

    @Test func openFailureMentionsInputMonitoring() {
        #expect(DeskHardwareError.hidOpenFailed(-536870174).localizedDescription.contains("Input Monitoring"))
    }
}
