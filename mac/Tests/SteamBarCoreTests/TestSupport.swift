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

/// UserDefaults kept entirely in memory, so tests never write plists to ~/Library/Preferences.
final class InMemoryDefaults: UserDefaults {
    private let store = Locked<[String: Any]>([:])

    init() { super.init(suiteName: nil)! }

    override func object(forKey key: String) -> Any? { store.withValue { $0[key] } }
    override func string(forKey key: String) -> String? { object(forKey: key) as? String }
    override func set(_ value: Any?, forKey key: String) { store.withValue { $0[key] = value } }
    override func set(_ value: Int, forKey key: String) { set(value as Any, forKey: key) }
    override func set(_ value: Bool, forKey key: String) { set(value as Any, forKey: key) }
    override func removeObject(forKey key: String) { store.withValue { $0[key] = nil } }
}

/// An isolated, empty UserDefaults.
func makeDefaults() -> UserDefaults { InMemoryDefaults() }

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
    let statusError: (any Error)?
    let launchError: (any Error)?
    let installed = Locked<[Int]>([])
    let installError: (any Error)?

    init(statuses: [AgentStatus?], games: [Game] = [], statusError: (any Error)? = nil,
         launchError: (any Error)? = nil,
         installError: (any Error)? = nil) {
        self.statusError = statusError
        self.launchError = launchError
        self.installError = installError
        precondition(!statuses.isEmpty)
        script = Locked(statuses)
        gameList = games
    }

    func status() async throws -> AgentStatus {
        if let statusError { throw statusError }
        let next = script.withValue { list in list.count > 1 ? list.removeFirst() : list[0] }
        guard let next else { throw URLError(.cannotConnectToHost) }
        return next
    }

    func games() async throws -> [Game] { gameList }

    func launch(appID: Int) async throws {
        if let launchError { throw launchError }
        launched.withValue { $0.append(appID) }
    }

    func install(appID: Int) async throws {
        if let installError { throw installError }
        installed.withValue { $0.append(appID) }
    }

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
    /// `Thread.isMainThread` for each call; real switchers block, so they must never run on main.
    let ranOnMainThread = Locked<[Bool]>([])
    let fails: Bool
    let log: Locked<[String]>?
    init(fails: Bool = false, log: Locked<[String]>? = nil) {
        self.fails = fails
        self.log = log
    }
    func setInput(_ value: UInt16) throws {
        ranOnMainThread.withValue { $0.append(Thread.isMainThread) }
        log?.withValue { $0.append("display") }
        if fails { throw FakeFailure() }
        inputs.withValue { $0.append(value) }
    }
}

final class FakeHosts: HostSwitching, @unchecked Sendable {
    let switches = Locked<[DeviceTarget]>([])
    /// `Thread.isMainThread` for each call; real switchers block, so they must never run on main.
    let ranOnMainThread = Locked<[Bool]>([])
    let failing: Set<Int>
    let log: Locked<[String]>?
    init(failing: Set<Int> = [], log: Locked<[String]>? = nil) {
        self.failing = failing
        self.log = log
    }
    func switchHost(productID: Int, toChannel channel: Int) throws {
        ranOnMainThread.withValue { $0.append(Thread.isMainThread) }
        log?.withValue { $0.append("device:\(productID)") }
        if failing.contains(productID) { throw FakeFailure() }
        switches.withValue { $0.append(DeviceTarget(productID: productID, channel: channel)) }
    }
}

/// InMemorySecretStore that counts reads, to check how often the Keychain would be hit.
final class CountingSecretStore: SecretStore, @unchecked Sendable {
    private let store: InMemorySecretStore
    let reads = Locked(0)

    init(_ initial: [SecretAccount: String] = [:]) {
        store = InMemorySecretStore(initial)
    }

    func string(for account: String) -> String? {
        reads.withValue { $0 += 1 }
        return store.string(for: account)
    }

    func set(_ value: String?, for account: String) throws {
        try store.set(value, for: account)
    }
}
