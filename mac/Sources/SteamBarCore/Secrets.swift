import Foundation
import Security

public enum SecretAccount: String, CaseIterable, Sendable {
    case agentToken
    case steamAPIKey
}

public protocol SecretStore: Sendable {
    func string(for account: String) -> String?
    /// nil or empty deletes the item.
    func set(_ value: String?, for account: String) throws
}

/// Generic passwords in the login keychain.
public struct Keychain: SecretStore {
    public let service: String

    public init(service: String = "com.owenprosser.SteamBar") {
        self.service = service
    }

    public func string(for account: String) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func set(_ value: String?, for account: String) throws {
        guard let value, !value.isEmpty else {
            let deleteStatus = SecItemDelete(baseQuery(account) as CFDictionary)
            guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
                throw SteamBarError.keychain(deleteStatus)
            }
            return
        }
        let data = Data(value.utf8)
        // Update in place so the existing secret survives a failed write.
        var status = SecItemUpdate(
            baseQuery(account) as CFDictionary,
            [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var query = baseQuery(account)
            query[kSecValueData as String] = data
            status = SecItemAdd(query as CFDictionary, nil)
            // Another writer added the item between the update and the add.
            if status == errSecDuplicateItem {
                status = SecItemUpdate(
                    baseQuery(account) as CFDictionary,
                    [kSecValueData as String: data] as CFDictionary)
            }
        }
        guard status == errSecSuccess else { throw SteamBarError.keychain(status) }
    }

    private func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

/// Shared secret between the Mac app and the PC agent.
public enum AgentToken {
    /// 32 random bytes, base64url without padding (43 characters).
    public static func generate() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed: \(status)")
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
