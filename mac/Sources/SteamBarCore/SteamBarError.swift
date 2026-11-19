import Foundation

public enum SteamBarError: Error, Equatable, LocalizedError {
    case httpStatus(Int)
    case notConfigured(String)
    case wakeTimedOut
    case gameStartTimedOut
    case wakeFailed(errno: Int32)
    case keychain(OSStatus)
    case privateProfile

    public var errorDescription: String? {
        switch self {
        case .httpStatus(let code): "The server returned HTTP \(code)."
        case .notConfigured(let setting): "\(setting) is not set in Settings."
        case .wakeTimedOut: "The PC didn't come online after Wake-on-LAN."
        case .gameStartTimedOut: "The game didn't start on the PC."
        case .wakeFailed(let code): "Couldn't send the Wake-on-LAN packet (errno \(code))."
        case .keychain(let status): "Keychain error \(status)."
        case .privateProfile:
            "Achievements are private — set Game details to Public in your Steam privacy settings."
        }
    }
}
