import DeskHardware
import Foundation

public enum LaunchPhase: Equatable, Sendable {
    case waking, launching, waitingForGame, switchingDesk, installing

    public func statusText(gameName: String) -> String {
        switch self {
        case .waking: "Waking PC…"
        case .launching: "Launching \(gameName)…"
        case .waitingForGame: "Waiting for \(gameName) to start…"
        case .switchingDesk: "Switching desk to PC…"
        case .installing: "Starting install of \(gameName)…"
        }
    }
}

public enum DeskSwitchFailure: Equatable, Sendable {
    case display(String)
    case device(productID: Int, String)

    public var message: String {
        switch self {
        case .display(let reason): "Display: \(reason)"
        case .device(let productID, let reason): "Device 0x\(String(productID, radix: 16, uppercase: true)): \(reason)"
        }
    }
}

/// Wakes the PC if needed, launches a game, waits for it to run, then hands the desk to the PC.
public struct DeskController: Sendable {
    private let agent: any AgentAPI
    private let waker: any WakeSending
    private let display: any DisplaySwitching
    private let hosts: any HostSwitching
    private let macAddress: MACAddress?
    private let pollInterval: Duration
    private let wakeTimeout: Duration
    private let gameStartTimeout: Duration
    private let sleep: @Sendable (Duration) async throws -> Void

    public init(
        agent: any AgentAPI, waker: any WakeSending, display: any DisplaySwitching, hosts: any HostSwitching,
        macAddress: MACAddress?,
        pollInterval: Duration = .seconds(2), wakeTimeout: Duration = .seconds(90),
        gameStartTimeout: Duration = .seconds(60),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.agent = agent
        self.waker = waker
        self.display = display
        self.hosts = hosts
        self.macAddress = macAddress
        self.pollInterval = pollInterval
        self.wakeTimeout = wakeTimeout
        self.gameStartTimeout = gameStartTimeout
        self.sleep = sleep
    }

    /// Wakes the PC if needed and asks Steam there to install the game. Never touches the desk.
    public func install(appID: Int, onPhase: @escaping @Sendable (LaunchPhase) async -> Void) async throws {
        try await wakeIfNeeded(onPhase: onPhase)
        await onPhase(.installing)
        try await agent.install(appID: appID)
    }

    private func wakeIfNeeded(onPhase: @Sendable (LaunchPhase) async -> Void) async throws {
        var reachable = true
        do {
            _ = try await agent.status()
        } catch is URLError {
            reachable = false
        }
        guard !reachable else { return }
        guard let macAddress else { throw SteamBarError.notConfigured("PC MAC address") }
        await onPhase(.waking)
        try waker.wake(macAddress)
        try await poll(timeout: wakeTimeout, failure: .wakeTimedOut) { (try? await agent.status()) != nil }
    }

    /// Returns the desk-switch steps that failed (empty on full success). Throws, without touching
    /// the desk, if the PC can't be reached or the game doesn't start.
    public func launch(
        appID: Int, target: DeskTarget, onPhase: @escaping @Sendable (LaunchPhase) async -> Void
    ) async throws -> [DeskSwitchFailure] {
        try await wakeIfNeeded(onPhase: onPhase)

        await onPhase(.launching)
        try await agent.launch(appID: appID)

        await onPhase(.waitingForGame)
        try await poll(timeout: gameStartTimeout, failure: .gameStartTimedOut) {
            (try? await agent.status())?.runningAppID == appID
        }

        await onPhase(.switchingDesk)
        return Self.switchDesk(display: display, hosts: hosts, to: target)
    }

    /// Display first, then each device; every step runs even if an earlier one failed.
    public static func switchDesk(
        display: any DisplaySwitching, hosts: any HostSwitching, to target: DeskTarget
    ) -> [DeskSwitchFailure] {
        var failures: [DeskSwitchFailure] = []
        do {
            try display.setInput(target.displayInput)
        } catch {
            failures.append(.display(error.localizedDescription))
        }
        for device in target.devices {
            do {
                try hosts.switchHost(productID: device.productID, toChannel: device.channel)
            } catch {
                failures.append(.device(productID: device.productID, error.localizedDescription))
            }
        }
        return failures
    }

    private func poll(
        timeout: Duration, failure: SteamBarError, until condition: () async -> Bool
    ) async throws {
        var waited = Duration.zero
        while true {
            if await condition() { return }
            guard waited < timeout else { throw failure }
            try await sleep(pollInterval)
            waited += pollInterval
        }
    }
}
