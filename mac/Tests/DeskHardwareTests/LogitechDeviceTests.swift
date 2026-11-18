import Testing
@testable import DeskHardware

struct LogitechDeviceTests {
    @Test func keyboardUsageMakesAKeyboard() {
        // MX Keys Mini over Bluetooth: keyboard, consumer control, HID++.
        #expect(LogitechDevice.kind(usagePairs: [(1, 6), (12, 1), (0xFF43, 0x0202)]) == .keyboard)
    }

    @Test func mouseUsageMakesAMouse() {
        #expect(LogitechDevice.kind(usagePairs: [(1, 2), (0xFF43, 0x0202)]) == .mouse)
    }

    @Test func otherUsagesAreOther() {
        #expect(LogitechDevice.kind(usagePairs: [(12, 1), (0xFF43, 0x0202)]) == .other)
        #expect(LogitechDevice.kind(usagePairs: []) == .other)
    }
}
