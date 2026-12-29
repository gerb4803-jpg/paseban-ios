import Security
import Foundation

enum Vault {
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "id.paseban.ios.providers",
         kSecAttrAccount as String: id.uuidString]
    }

    static func read(_ id: UUID) throws -> String {
        var request = query(id)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { throw ClientError.keychain }
        return value
    }

    static func store(_ key: String, for id: UUID) throws {
        var request = query(id)
        if key.isEmpty {
            let result = SecItemDelete(request as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else { throw ClientError.keychain }
            return
        }
        let attrs: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var result = SecItemUpdate(request as CFDictionary, attrs as CFDictionary)
        if result == errSecItemNotFound {
            request.merge(attrs) { _, new in new }
            result = SecItemAdd(request as CFDictionary, nil)
        }
        guard result == errSecSuccess else { throw ClientError.keychain }
    }
}
