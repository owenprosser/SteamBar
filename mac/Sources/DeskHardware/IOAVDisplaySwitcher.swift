import CIOAVService
import Foundation
import IOKit

/// DDC/CI via Apple Silicon's private IOAVService, targeting the first external display.
public struct IOAVDisplaySwitcher: DisplaySwitching {
    public init() {}

    public func setInput(_ value: UInt16) throws {
        guard let service = Self.firstExternalService() else { throw DeskHardwareError.noExternalDisplay }
        var packet = DDC.setVCPPacket(code: DDC.inputSourceVCP, value: value)
        // Some displays drop a single write; m1ddc sends every command twice with a short gap.
        for _ in 0..<2 {
            usleep(10_000)
            let result = IOAVServiceWriteI2C(
                service, UInt32(DDC.chipAddress), UInt32(DDC.hostAddress), &packet, UInt32(packet.count))
            guard result == kIOReturnSuccess else { throw DeskHardwareError.i2cWriteFailed(result) }
        }
    }

    private static func firstExternalService() -> IOAVService? {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator)
            == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            let location = IORegistryEntryCreateCFProperty(service, "Location" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String
            let avService = location == "External"
                ? IOAVServiceCreateWithService(kCFAllocatorDefault, service)?.takeRetainedValue()
                : nil
            // Released before advancing: a `defer` here would run after `service` is reassigned.
            IOObjectRelease(service)
            if let avService { return avService }
            service = IOIteratorNext(iterator)
        }
        return nil
    }
}
