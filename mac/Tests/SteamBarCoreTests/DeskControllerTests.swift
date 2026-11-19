import Foundation
import Testing
@testable import SteamBarCore

private let target = DeskTarget(
    displayInput: 0x11,
    devices: [DeviceTarget(productID: 0xB35B, channel: 2), DeviceTarget(productID: 0xB034, channel: 2)])
private let mac = MACAddress("AA:BB:CC:DD:EE:FF")

private struct Harness {
    let agent: FakeAgent
    let waker = FakeWaker()
    let display: FakeDisplay
    let hosts: FakeHosts
    let events = Locked<[String]>([])
    let sleeps = Locked(0)
    let phases = Locked<[LaunchPhase]>([])

    init(statuses: [AgentStatus?], displayFails: Bool = false, failingDevices: Set<Int> = [],
         statusError: (any Error)? = nil, launchError: (any Error)? = nil) {
        agent = FakeAgent(statuses: statuses, statusError: statusError, launchError: launchError)
        display = FakeDisplay(fails: displayFails, log: events)
        hosts = FakeHosts(failing: failingDevices, log: events)
    }

    func controller(macAddress: MACAddress? = mac) -> DeskController {
        let sleeps = sleeps
        return DeskController(
            agent: agent, waker: waker, display: display, hosts: hosts, macAddress: macAddress,
            sleep: { _ in sleeps.withValue { $0 += 1 } })
    }

    func launch(macAddress: MACAddress? = mac) async throws -> [DeskSwitchFailure] {
        let phases = phases
        return try await controller(macAddress: macAddress)
            .launch(appID: 42, target: target) { phase in phases.withValue { $0.append(phase) } }
    }
}

struct DeskControllerTests {
    @Test func onlinePCLaunchesThenSwitches() async throws {
        let harness = Harness(statuses: [onlineStatus(), onlineStatus(), onlineStatus(running: 42)])

        let failures = try await harness.launch()

        #expect(failures.isEmpty)
        #expect(harness.phases.current == [.launching, .waitingForGame, .switchingDesk])
        #expect(harness.agent.launched.current == [42])
        #expect(harness.waker.woken.current.isEmpty)
        #expect(harness.display.inputs.current == [0x11])
        #expect(harness.hosts.switches.current == target.devices)
        #expect(harness.sleeps.current == 1)
    }

    @Test func offlinePCIsWokenFirst() async throws {
        let harness = Harness(statuses: [nil, nil, nil, onlineStatus(), onlineStatus(running: 42)])

        _ = try await harness.launch()

        #expect(harness.waker.woken.current == [mac!])
        #expect(harness.phases.current == [.waking, .launching, .waitingForGame, .switchingDesk])
        #expect(harness.sleeps.current == 2)
    }

    @Test func offlineWithoutMACThrows() async {
        let harness = Harness(statuses: [nil])
        await #expect(throws: SteamBarError.notConfigured("PC MAC address")) {
            try await harness.launch(macAddress: nil)
        }
        #expect(harness.agent.launched.current.isEmpty)
    }

    @Test func wakeTimeoutSwitchesNothing() async {
        let harness = Harness(statuses: [nil])

        await #expect(throws: SteamBarError.wakeTimedOut) { try await harness.launch() }

        #expect(harness.agent.launched.current.isEmpty)
        #expect(harness.display.inputs.current.isEmpty)
        #expect(harness.hosts.switches.current.isEmpty)
        #expect(harness.sleeps.current == 45) // 90 s / 2 s
    }

    @Test func gameThatNeverStartsSwitchesNothing() async {
        let harness = Harness(statuses: [onlineStatus()])

        await #expect(throws: SteamBarError.gameStartTimedOut) { try await harness.launch() }

        #expect(harness.agent.launched.current == [42])
        #expect(harness.display.inputs.current.isEmpty)
        #expect(harness.hosts.switches.current.isEmpty)
        #expect(harness.sleeps.current == 30) // 60 s / 2 s
    }

    @Test func displayFailureStillSwitchesDevices() async throws {
        let harness = Harness(statuses: [onlineStatus(running: 42)], displayFails: true)

        let failures = try await harness.launch()

        #expect(failures == [.display("boom")])
        #expect(harness.hosts.switches.current == target.devices)
    }

    @Test func deviceFailureStillSwitchesRemainingDevices() async throws {
        let harness = Harness(statuses: [onlineStatus(running: 42)], failingDevices: [0xB35B])

        let failures = try await harness.launch()

        #expect(failures == [.device(productID: 0xB35B, "boom")])
        #expect(harness.hosts.switches.current == [DeviceTarget(productID: 0xB034, channel: 2)])
        #expect(harness.events.current == ["display", "device:\(0xB35B)", "device:\(0xB034)"])
    }

    @Test func displaySwitchesBeforeDevices() async throws {
        let harness = Harness(statuses: [onlineStatus(running: 42)])

        _ = try await harness.launch()

        #expect(harness.events.current == ["display", "device:\(0xB35B)", "device:\(0xB034)"])
    }

    @Test func launchErrorIsRethrownWithoutSwitching() async {
        let harness = Harness(statuses: [onlineStatus()], launchError: FakeFailure())

        await #expect(throws: FakeFailure.self) { try await harness.launch() }

        #expect(harness.events.current.isEmpty)
    }

    @Test func httpErrorOnInitialStatusIsNotTreatedAsOffline() async {
        let harness = Harness(statuses: [onlineStatus()], statusError: SteamBarError.httpStatus(401))

        await #expect(throws: SteamBarError.httpStatus(401)) { try await harness.launch() }

        #expect(harness.waker.woken.current.isEmpty)
        #expect(harness.agent.launched.current.isEmpty)
    }

    @Test func unexpectedErrorOnInitialStatusIsRethrownNotTreatedAsOffline() async {
        let harness = Harness(statuses: [onlineStatus()], statusError: FakeFailure())

        await #expect(throws: FakeFailure.self) { try await harness.launch() }

        #expect(harness.waker.woken.current.isEmpty)
        #expect(harness.agent.launched.current.isEmpty)
    }

    @Test func phaseText() {
        #expect(LaunchPhase.waking.statusText(gameName: "Hades II") == "Waking PC…")
        #expect(LaunchPhase.launching.statusText(gameName: "Hades II") == "Launching Hades II…")
        #expect(LaunchPhase.waitingForGame.statusText(gameName: "Hades II") == "Waiting for Hades II to start…")
        #expect(LaunchPhase.switchingDesk.statusText(gameName: "Hades II") == "Switching desk to PC…")
    }

    @Test func failureMessages() {
        #expect(DeskSwitchFailure.display("boom").message == "Display: boom")
        #expect(DeskSwitchFailure.device(productID: 0xB35B, "boom").message == "Device 0xB35B: boom")
    }

    @Test func installWakesThenInstallsWithoutTouchingTheDesk() async throws {
        let harness = Harness(statuses: [nil, onlineStatus()])
        let phases = harness.phases

        try await harness.controller().install(appID: 42) { phase in phases.withValue { $0.append(phase) } }

        #expect(harness.waker.woken.current == [mac])
        #expect(harness.agent.installed.current == [42])
        #expect(harness.phases.current == [.waking, .installing])
        #expect(harness.display.inputs.current.isEmpty)
        #expect(harness.hosts.switches.current.isEmpty)
    }

    @Test func installOnAwakePCDoesNotWake() async throws {
        let harness = Harness(statuses: [onlineStatus()])

        try await harness.controller().install(appID: 42) { _ in }

        #expect(harness.waker.woken.current.isEmpty)
        #expect(harness.agent.installed.current == [42])
    }

    @Test func installingStatusText() {
        #expect(LaunchPhase.installing.statusText(gameName: "Hades II") == "Starting install of Hades II…")
    }
}
