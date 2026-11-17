import Observation
import ServiceManagement

/// Wraps the app's login item registration.
@MainActor
@Observable
final class LaunchAtLogin {
    private(set) var status = SMAppService.mainApp.status
    private(set) var errorMessage: String?

    /// On while registered, or registered but awaiting approval in System Settings.
    var isOn: Bool { status == .enabled || status == .requiresApproval }

    /// A one-line explanation shown under the toggle when something needs the user's attention.
    var footnote: String? {
        if let errorMessage { return errorMessage }
        if status == .requiresApproval { return "Approve SteamBar in System Settings › General › Login Items." }
        return nil
    }

    func refresh() { status = SMAppService.mainApp.status }

    func set(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            errorMessage = "Couldn't change login item: \(error.localizedDescription)"
        }
        refresh()
    }
}
