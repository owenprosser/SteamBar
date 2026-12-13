import AppKit
import Observation
import Sparkle

/// Sparkle updates from the appcast at `SUFeedURL` (Info.plist), published by
/// `.github/workflows/mac-release.yml`. Sparkle checks daily when automatic checks are on
/// (release builds turn them on; local builds, version 0.0.0, don't).
///
/// SteamBar has no Dock icon, so Sparkle's window for an update it finds by itself could appear
/// behind other apps. Instead, a background find puts "Update to <version>…" at the top of the menu,
/// and choosing it opens Sparkle's window in front.
@MainActor
@Observable
final class Updater: NSObject {
    /// The version a scheduled check found and is waiting for the user to look at.
    private(set) var pendingVersion: String?
    @ObservationIgnored private var controller: SPUStandardUpdaterController!

    var automaticallyChecks: Bool {
        get {
            access(keyPath: \.automaticallyChecks)
            return controller.updater.automaticallyChecksForUpdates
        }
        set {
            withMutation(keyPath: \.automaticallyChecks) {
                controller.updater.automaticallyChecksForUpdates = newValue
            }
        }
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    func checkForUpdates() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }
}

extension Updater: SPUStandardUserDriverDelegate {
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Let Sparkle show its window only when it would come to the front anyway.
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        let version = update.displayVersionString
        MainActor.assumeIsolated {
            if !handleShowingUpdate {
                pendingVersion = version
            }
        }
    }

    nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        MainActor.assumeIsolated { pendingVersion = nil }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { pendingVersion = nil }
    }
}
