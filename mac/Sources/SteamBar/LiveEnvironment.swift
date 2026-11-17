import DeskHardware
import Foundation
import SteamBarCore
import UserNotifications

extension AppEnvironment {
    /// Real services. Display and device switching are logging placeholders until the hardware work lands.
    @MainActor
    static func live() -> AppEnvironment {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        let http = URLSession.shared
        return AppEnvironment(
            defaults: .standard,
            secrets: Keychain(),
            http: http,
            gameCache: GameCache(fileURL: CacheLocation.directory.appending(path: "games.json")),
            iconCache: IconCache(directory: CacheLocation.directory.appending(path: "icons"), http: http),
            waker: WakeOnLANSender(),
            display: LoggingDisplaySwitcher(),
            hosts: LoggingHostSwitcher(),
            sleep: { try await Task.sleep(for: $0) },
            notify: { message in
                let content = UNMutableNotificationContent()
                content.title = "SteamBar"
                content.body = message
                UNUserNotificationCenter.current().add(
                    UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil),
                    withCompletionHandler: nil)
            })
    }
}
