import Foundation
import Security

/// Keeps the password for Mailpit in the login keychain.
enum Keychain {
    private static var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Bundle.main.bundleIdentifier ?? "ca.ushd.pithead",
            kSecAttrAccount: "mailpit",
        ]
    }

    /// The saved password, or an empty string if there is none or the user refused access to it.
    static func password() -> String {
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data
        else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Saves the password. An empty one removes what was saved.
    static func save(_ password: String) throws {
        let value = [kSecValueData: Data(password.utf8)]
        var status: OSStatus
        if password.isEmpty {
            status = SecItemDelete(item as CFDictionary)
            if status == errSecItemNotFound { status = errSecSuccess }
        } else {
            status = SecItemUpdate(item as CFDictionary, value as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(item.merging(value) { $1 } as CFDictionary, nil)
            }
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}

struct KeychainError: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        let reason = SecCopyErrorMessageString(status, nil) as String? ?? "Error \(status)."
        return "Couldn’t save the password in the Keychain. \(reason)"
    }
}
