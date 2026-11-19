import Foundation

/// `GET /status` from the PC agent.
public struct AgentStatus: Codable, Sendable, Equatable {
    public var online: Bool
    public var hostname: String
    /// MAC address of the PC adapter that served the request, for Wake-on-LAN.
    public var macAddress: String
    public var steamRunning: Bool
    public var runningAppID: Int?

    enum CodingKeys: String, CodingKey {
        case online, hostname, macAddress, steamRunning
        case runningAppID = "runningAppId"
    }

    public init(online: Bool, hostname: String, macAddress: String, steamRunning: Bool, runningAppID: Int?) {
        self.online = online
        self.hostname = hostname
        self.macAddress = macAddress
        self.steamRunning = steamRunning
        self.runningAppID = runningAppID
    }
}

/// The SteamBar agent running on the PC.
public protocol AgentAPI: Sendable {
    func status() async throws -> AgentStatus
    func games() async throws -> [Game]
    func launch(appID: Int) async throws
    func install(appID: Int) async throws
    func icon(appID: Int) async throws -> Data
}

public struct AgentClient: AgentAPI {
    public let baseURL: URL
    private let token: String
    private let http: any HTTPClient

    /// `host` is an IPv4 address or host name; nil if empty or not a plain host.
    public init?(host: String, port: Int, token: String, http: any HTTPClient) {
        let host = host.trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty,
              host.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }),
              let url = URL(string: "http://\(host):\(port)")
        else { return nil }
        baseURL = url
        self.token = token
        self.http = http
    }

    public func status() async throws -> AgentStatus {
        try JSONDecoder().decode(AgentStatus.self, from: await send(path: "status"))
    }

    public func games() async throws -> [Game] {
        try JSONDecoder().decode([AgentGame].self, from: await send(path: "games")).map(\.game)
    }

    public func launch(appID: Int) async throws {
        _ = try await send(path: "launch", method: "POST", body: JSONEncoder().encode(AppRequest(appId: appID)))
    }

    /// Opens Steam's install dialog on the PC. An agent older than this endpoint answers 404.
    public func install(appID: Int) async throws {
        _ = try await send(path: "install", method: "POST", body: JSONEncoder().encode(AppRequest(appId: appID)))
    }

    public func icon(appID: Int) async throws -> Data {
        try await send(path: "games/\(appID)/icon")
    }

    private func send(path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path), timeoutInterval: 5)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await http.send(request)
        guard (200..<300).contains(response.statusCode) else { throw SteamBarError.httpStatus(response.statusCode) }
        return data
    }
}

private struct AgentGame: Decodable {
    let appId: Int
    let name: String
    let lastPlayed: Int?
    /// Absent from agents older than the browser; every game they list is installed.
    let installed: Bool?
    let sizeOnDisk: Int64?
    let updatePending: Bool?

    var game: Game {
        let played = lastPlayed.flatMap { $0 > 0 ? Date(timeIntervalSince1970: TimeInterval($0)) : nil }
        let install = InstallState(
            installed: installed ?? true, sizeOnDisk: sizeOnDisk, updatePending: updatePending ?? false)
        return Game(appID: appId, name: name, lastPlayed: played, iconURL: nil, install: install)
    }
}

private struct AppRequest: Encodable {
    let appId: Int
}
