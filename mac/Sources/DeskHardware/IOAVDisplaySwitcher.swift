import CIOAVService
import Foundation
import IOKit

/// DDC/CI via Apple Silicon's private IOAVService, targeting the first external display.
public struct IOAVDisplaySwitcher: DisplaySwitching {
    /// Displays need time to prepare a reply after a request (DDC/CI asks for at least 40 ms).
    private static let replyDelay: useconds_t = 50_000
    private static let readAttempts = 3
    /// Capabilities strings are a few hundred bytes; this stops a misbehaving display looping forever.
    private static let maxCapabilitiesLength = 4096

    public init() {}

    /// The input source the display is showing now (VCP 0x60).
    public func currentInput() throws -> UInt16 {
        guard let service = Self.firstExternalService() else { throw DeskHardwareError.noExternalDisplay }
        let reply = try Self.request(service, DDC.getVCPPacket(code: DDC.inputSourceVCP), replyLength: DDC.vcpReplyLength) {
            DDC.parseVCPReply($0, code: DDC.inputSourceVCP)
        }
        return reply.current
    }

    /// The display's MCCS capabilities string, which lists the VCP codes and input values it supports.
    public func capabilities() throws -> String {
        guard let service = Self.firstExternalService() else { throw DeskHardwareError.noExternalDisplay }
        var text: [UInt8] = []
        while text.count < Self.maxCapabilitiesLength {
            let offset = UInt16(text.count)
            let chunk = try Self.request(service, DDC.capabilitiesPacket(offset: offset), replyLength: DDC.capabilitiesReplyLength) {
                DDC.parseCapabilitiesReply($0, offset: offset)
            }
            if chunk.isEmpty { break }
            text += chunk
        }
        return String(decoding: text.filter { $0 != 0 }, as: UTF8.self)
    }

    /// The display's model, supported inputs and current input. Takes about a second (the capabilities
    /// string arrives in 32-byte chunks); call off the main thread.
    public func detectInputs() throws -> DisplayInputs {
        let capabilities = try capabilities()
        return DisplayInputs(
            model: DDC.model(inCapabilities: capabilities),
            inputs: DDC.inputSources(inCapabilities: capabilities),
            current: try? currentInput())
    }

    /// Writes `packet`, waits, and reads the reply, retrying when it doesn't parse.
    private static func request<T>(
        _ service: IOAVService, _ packet: [UInt8], replyLength: Int, parse: ([UInt8]) -> T?
    ) throws -> T {
        var packet = packet
        for _ in 0..<readAttempts {
            let written = IOAVServiceWriteI2C(
                service, UInt32(DDC.chipAddress), UInt32(DDC.hostAddress), &packet, UInt32(packet.count))
            guard written == kIOReturnSuccess else { throw DeskHardwareError.i2cWriteFailed(written) }
            usleep(replyDelay)
            var reply = [UInt8](repeating: 0, count: replyLength)
            let read = IOAVServiceReadI2C(
                service, UInt32(DDC.chipAddress), UInt32(DDC.hostAddress), &reply, UInt32(replyLength))
            guard read == kIOReturnSuccess else { throw DeskHardwareError.i2cReadFailed(read) }
            if let parsed = parse(reply) { return parsed }
        }
        throw DeskHardwareError.invalidDDCReply
    }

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
