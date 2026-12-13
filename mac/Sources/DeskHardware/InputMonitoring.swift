import Foundation
import IOKit.hid

/// Whether this app may talk to the keyboard and mouse over HID++ (System Settings › Privacy &
/// Security › Input Monitoring). Without it, `IOHIDManagerOpen` fails with `kIOReturnNotPermitted`.
public enum InputMonitoring: Sendable, Equatable {
    case granted
    /// Turned off in System Settings, or allowed for a differently signed copy of the app (macOS
    /// reports both the same way).
    case denied
    /// Never asked.
    case notDetermined

    public static var current: InputMonitoring {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: .granted
        case kIOHIDAccessTypeDenied: .denied
        default: .notDetermined
        }
    }

    /// Lists the app under Input Monitoring and shows macOS's prompt if it hasn't asked before. The
    /// user still has to turn the app on in System Settings.
    public static func request() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    /// The Input Monitoring pane in System Settings.
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!

    /// Forgets this app's Input Monitoring entry (as `tccutil reset ListenEvent <bundle ID>`), for when
    /// it was allowed for a differently signed copy, then asks again so the app is listed afresh.
    public static func reset(bundleID: String) throws {
        let tccutil = Process()
        tccutil.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        tccutil.arguments = ["reset", "ListenEvent", bundleID]
        tccutil.standardOutput = FileHandle.nullDevice
        tccutil.standardError = FileHandle.nullDevice
        try tccutil.run()
        tccutil.waitUntilExit()
        guard tccutil.terminationStatus == 0 else {
            throw CocoaError(.executableLoad, userInfo: [NSLocalizedDescriptionKey: "tccutil failed (\(tccutil.terminationStatus))."])
        }
        request()
    }
}
