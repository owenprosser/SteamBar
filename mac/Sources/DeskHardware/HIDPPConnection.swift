import Foundation
import IOKit.hid

/// One open Bluetooth Logitech device, for sending HID++ reports and reading replies.
/// Replies arrive through the creating thread's run loop, so create, use and release it on one thread.
final class HIDPPConnection {
    private static let bufferSize = 64

    private let manager: IOHIDManager
    private let device: IOHIDDevice
    private let runLoop: CFRunLoop
    private let inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
    private var received: [[UInt8]] = []

    /// Logitech devices with a HID++ collection (usage page 0xFF43, usage 0x0202). The collection is
    /// not the device's primary usage over Bluetooth (that's the keyboard or mouse), so this matches on
    /// any of the device's usage pairs rather than the primary one.
    static func matching(productID: Int?) -> [String: Any] {
        var matching: [String: Any] = [
            kIOHIDVendorIDKey: 0x046D,
            kIOHIDDeviceUsagePageKey: 0xFF43,
            kIOHIDDeviceUsageKey: 0x0202,
        ]
        if let productID { matching[kIOHIDProductIDKey] = productID }
        return matching
    }

    init(productID: Int) throws {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, Self.matching(productID: productID) as CFDictionary)
        guard let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else {
            inputBuffer.deallocate()
            throw DeskHardwareError.deviceNotFound(productID: productID)
        }
        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else {
            // Adds the app to System Settings › Input Monitoring and asks the user, if not asked before.
            if openResult == kIOReturnNotPermitted { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
            inputBuffer.deallocate()
            throw DeskHardwareError.hidOpenFailed(openResult)
        }
        self.device = device
        runLoop = CFRunLoopGetCurrent()

        let callback: IOHIDReportCallback = { context, _, _, _, _, report, length in
            guard let context else { return }
            let connection = Unmanaged<HIDPPConnection>.fromOpaque(context).takeUnretainedValue()
            connection.received.append(Array(UnsafeBufferPointer(start: report, count: length)))
        }
        IOHIDDeviceRegisterInputReportCallback(
            device, inputBuffer, Self.bufferSize, callback, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, runLoop, CFRunLoopMode.defaultMode.rawValue)
    }

    deinit {
        IOHIDDeviceUnscheduleFromRunLoop(device, runLoop, CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        inputBuffer.deallocate()
    }

    /// Sends an output report. `report[0]` is the report ID and stays in the buffer.
    func send(_ report: [UInt8]) throws {
        var bytes = report
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(report[0]), &bytes, bytes.count)
        guard result == kIOReturnSuccess else { throw DeskHardwareError.hidWriteFailed(result) }
    }

    private final class WriteState { var finished = false; var result: IOReturn = kIOReturnSuccess }

    /// Sends an output report asynchronously and pumps the run loop until the device acknowledges it or
    /// `timeout` passes. Throws on a failed write; a timeout throws `.timeout`.
    func sendBounded(_ report: [UInt8], timeout: TimeInterval) throws {
        let state = WriteState()
        let callback: IOHIDReportCallback = { context, result, _, _, _, _, _ in
            guard let context else { return }
            let state = Unmanaged<WriteState>.fromOpaque(context).takeUnretainedValue()
            state.result = result
            state.finished = true
        }
        let deadline = Date().addingTimeInterval(timeout)
        let started: IOReturn = report.withUnsafeBufferPointer { buffer in
            let context = Unmanaged.passUnretained(state).toOpaque()
            let result = IOHIDDeviceSetReportWithCallback(
                device, kIOHIDReportTypeOutput, CFIndex(report[0]), buffer.baseAddress!, buffer.count,
                timeout, callback, context)
            guard result == kIOReturnSuccess else { return result }
            // The report buffer and context must stay valid until the callback fires or we give up.
            while !state.finished && Date() < deadline {
                CFRunLoopRunInMode(.defaultMode, 0.02, true)
            }
            return state.finished ? state.result : kIOReturnTimeout
        }
        guard started == kIOReturnSuccess else {
            throw started == kIOReturnTimeout ? DeskHardwareError.timeout : DeskHardwareError.hidWriteFailed(started)
        }
    }

    /// Runs the run loop until `parse` accepts an incoming report, or `timeout` passes.
    func awaitResponse<T>(timeout: TimeInterval, _ parse: ([UInt8]) -> T?) throws -> T {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for (position, report) in received.enumerated() {
                if let value = parse(report) {
                    received.remove(at: position)
                    return value
                }
            }
            CFRunLoopRunInMode(.defaultMode, 0.02, true)
        }
        throw DeskHardwareError.timeout
    }
}
