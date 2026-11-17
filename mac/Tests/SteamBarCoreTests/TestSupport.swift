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
