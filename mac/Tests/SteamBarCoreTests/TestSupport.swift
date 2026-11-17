import DeskHardware
import Foundation
@testable import SteamBarCore

/// Thread-safe box for test fakes that are shared with `@Sendable` code.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) { self.value = value }

    @discardableResult
    func withValue<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.withLock { body(&value) }
    }

    var current: Value { withValue { $0 } }
}

/// A fresh empty directory under the system temp dir.
func makeTemporaryDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "SteamBarTests-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// Records requests and answers each with `handler`'s (status code, body).
final class FakeHTTPClient: HTTPClient, @unchecked Sendable {
    private let recorded = Locked<[URLRequest]>([])
    private let handler: @Sendable (URLRequest) throws -> (Int, Data)

    init(handler: @escaping @Sendable (URLRequest) throws -> (Int, Data)) {
        self.handler = handler
    }

    var requests: [URLRequest] { recorded.current }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recorded.withValue { $0.append(request) }
        let (status, body) = try handler(request)
        return (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

/// An isolated, empty UserDefaults suite.
func makeDefaults() -> UserDefaults {
    UserDefaults(suiteName: "SteamBarTests-\(UUID().uuidString)")!
}

final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let values = Locked<[String: String]>([:])

    init(_ initial: [SecretAccount: String] = [:]) {
        values.withValue { stored in
            for (account, value) in initial { stored[account.rawValue] = value }
        }
    }

    func string(for account: String) -> String? { values.current[account] }

    func set(_ value: String?, for account: String) throws {
        values.withValue { $0[account] = value }
    }
}

func onlineStatus(running appID: Int? = nil) -> AgentStatus {
    AgentStatus(online: true, hostname: "GAMING-PC", macAddress: "AA:BB:CC:DD:EE:FF",
                steamRunning: true, runningAppID: appID)
}

/// Answers `status()` from a script: each call takes the next entry, the last entry repeats.
/// A nil entry means the PC is unreachable.
final class FakeAgent: AgentAPI, @unchecked Sendable {
    private let script: Locked<[AgentStatus?]>
    let launched = Locked<[Int]>([])
    private let gameList: [Game]

    init(statuses: [AgentStatus?], games: [Game] = []) {
        precondition(!statuses.isEmpty)
        script = Locked(statuses)
        gameList = games
    }

    func status() async throws -> AgentStatus {
        let next = script.withValue { list in list.count > 1 ? list.removeFirst() : list[0] }
        guard let next else { throw URLError(.cannotConnectToHost) }
        return next
    }

    func games() async throws -> [Game] { gameList }

    func launch(appID: Int) async throws { launched.withValue { $0.append(appID) } }

    func icon(appID: Int) async throws -> Data { throw URLError(.fileDoesNotExist) }
}

final class FakeWaker: WakeSending, @unchecked Sendable {
    let woken = Locked<[MACAddress]>([])
    func wake(_ mac: MACAddress) throws { woken.withValue { $0.append(mac) } }
}

struct FakeFailure: Error, LocalizedError {
    var errorDescription: String? { "boom" }
}

final class FakeDisplay: DisplaySwitching, @unchecked Sendable {
    let inputs = Locked<[UInt16]>([])
    let fails: Bool
    init(fails: Bool = false) { self.fails = fails }
    func setInput(_ value: UInt16) throws {
        if fails { throw FakeFailure() }
        inputs.withValue { $0.append(value) }
    }
}

final class FakeHosts: HostSwitching, @unchecked Sendable {
    let switches = Locked<[DeviceTarget]>([])
    func switchHost(productID: Int, toChannel channel: Int) throws {
        switches.withValue { $0.append(DeviceTarget(productID: productID, channel: channel)) }
    }
}
