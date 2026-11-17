import AppKit
import SteamBarCore

/// Refreshes the model when the menu opens, after wake, and every 5 minutes.
@MainActor
final class RefreshScheduler {
    private let model: AppModel
    private var timer: Timer?
    private var observers: [any NSObjectProtocol] = []

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        let model = model
        let refresh: @Sendable (Notification) -> Void = { _ in Task { @MainActor in await model.refresh() } }
        observers = [
            NotificationCenter.default.addObserver(
                forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main, using: refresh),
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh),
        ]
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
            Task { @MainActor in await model.refresh() }
        }
    }
}
