import Foundation
import PitheadCore

/// The settings, except the password, which is in the Keychain.
struct Preferences {
    enum Key {
        static let server = "server"
        static let web = "web"
        static let username = "username"
        static let notifies = "notify"
        static let playsSound = "sound"
        static let inboxes = "inboxes"
        static let showsCount = "showCount"
        static let limit = "limit"
        static let readsOnCopy = "readOnCopy"
    }

    let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        store.register(defaults: [
            Key.server: "http://localhost:8025",
            Key.notifies: true,
            Key.playsSound: true,
            Key.showsCount: true,
            Key.limit: 20,
        ])
    }

    var server: String {
        get { store.string(forKey: Key.server) ?? "" }
        nonmutating set { store.set(newValue, forKey: Key.server) }
    }

    /// Where messages open in the browser. Empty means at the server's address.
    var web: String {
        get { store.string(forKey: Key.web) ?? "" }
        nonmutating set { store.set(newValue, forKey: Key.web) }
    }

    var username: String {
        get { store.string(forKey: Key.username) ?? "" }
        nonmutating set { store.set(newValue, forKey: Key.username) }
    }

    var notifies: Bool { store.bool(forKey: Key.notifies) }
    var playsSound: Bool { store.bool(forKey: Key.playsSound) }
    var readsOnCopy: Bool { store.bool(forKey: Key.readsOnCopy) }

    /// How many messages to list.
    var limit: Int { min(max(store.integer(forKey: Key.limit), 5), 100) }

    /// The inboxes to notify about, in lower case. Empty means all of them.
    var inboxes: Set<String> {
        let names = (store.string(forKey: Key.inboxes) ?? "").lowercased()
        return Set(names.split { $0 == "," || $0.isWhitespace }.map(String.init))
    }

    /// Mailpit's page for a message, or its front page.
    func webURL(for id: Message.ID? = nil) -> URL? {
        guard let url = try? Mailpit.url(from: web.isEmpty ? server : web) else { return nil }
        return id.map { url.appending(path: "view/\($0)") } ?? url
    }
}
