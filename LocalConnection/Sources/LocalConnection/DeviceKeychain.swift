import Foundation
import Security

/// Stores the player identifier in the keychain, outside of what is moved to other devices.
enum DeviceKeychain {
    private static var query: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "LocalConnection",
            kSecAttrAccount: "playerID",
            kSecUseDataProtectionKeychain: true
        ]
    }

    static func load() -> String? {
        var query = query
        query[kSecReturnData] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// When saving fails, the identifier lasts until the app quits.
    static func save(_ value: String) {
        var attributes = query
        attributes[kSecValueData] = Data(value.utf8)
        attributes[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }
}
