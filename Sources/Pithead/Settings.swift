import Foundation
import Security

/// Settings live in UserDefaults, except the password, which is in the Keychain.
enum Settings {
    enum Key {
        static let server = "server", web = "web", username = "username"
        static let notify = "notify", sound = "sound", inboxes = "inboxes"
        static let showCount = "showCount", limit = "limit", readOnCopy = "readOnCopy"
    }

    private static let store = UserDefaults.standard

    static func registerDefaults() {
        store.register(defaults: [
            Key.server: "http://localhost:8025", Key.web: "", Key.username: "",
            Key.notify: true, Key.sound: true, Key.inboxes: "",
            Key.showCount: true, Key.limit: 20, Key.readOnCopy: false,
        ])
    }

    static func text(_ key: String) -> String { store.string(forKey: key) ?? "" }
    static func flag(_ key: String) -> Bool { store.bool(forKey: key) }
    static var limit: Int { min(max(store.integer(forKey: Key.limit), 5), 100) }

    /// The inboxes to notify about. Empty means all of them.
    static var inboxes: Set<String> {
        Set(text(Key.inboxes).lowercased().split { $0 == "," || $0.isWhitespace }.map(String.init))
    }
}

enum Keychain {
    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: Bundle.main.bundleIdentifier ?? "ca.ushd.pithead",
        kSecAttrAccount: "mailpit",
    ]

    static func password() -> String {
        var result: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Returns false if the Keychain refused. An empty password removes the item.
    static func save(_ password: String) -> Bool {
        if password.isEmpty {
            return [errSecSuccess, errSecItemNotFound].contains(SecItemDelete(item as CFDictionary))
        }
        let value: [CFString: Any] = [kSecValueData: Data(password.utf8)]
        let status = SecItemUpdate(item as CFDictionary, value as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(item.merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}
