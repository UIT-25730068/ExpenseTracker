import Foundation
import Security

protocol TokenStore: Sendable {
    func token() -> String?
    func save(token: String) throws
    func clear()
}

enum KeychainError: Error {
    case unhandled(OSStatus)
}

/// Stores the JWT in the Keychain (never UserDefaults). Readable after first unlock, never synced/backed up.
final class KeychainTokenStore: TokenStore {
    private let service: String
    private let account = "auth-token"

    init(service: String = Bundle.main.bundleIdentifier ?? "ExpenseTracker") {
        self.service = service
    }

    func token() -> String? {
        var query = baseQuery()
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(token: String) throws {
        let data = Data(token.utf8)
        var status = SecItemUpdate(baseQuery() as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var attributes = baseQuery()
            attributes[kSecValueData] = data
            attributes[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(attributes as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError.unhandled(status) }
    }

    func clear() {
        SecItemDelete(baseQuery() as CFDictionary)
    }

    private func baseQuery() -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }
}
