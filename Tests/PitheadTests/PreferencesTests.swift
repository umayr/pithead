import Foundation
import Testing

@testable import Pithead

@Suite struct PreferencesTests {
    private let defaults: TemporaryDefaults
    private let preferences: Preferences

    init() throws {
        defaults = try TemporaryDefaults()
        preferences = Preferences(store: defaults.store)
    }

    @Test func startsWithDefaults() {
        #expect(preferences.server == "http://localhost:8025")
        #expect(preferences.notifies)
        #expect(preferences.playsSound)
        #expect(!preferences.readsOnCopy)
        #expect(preferences.limit == 20)
        #expect(preferences.inboxes.isEmpty)
    }

    @Test func splitsInboxes() {
        defaults.store.set(" Shop, ops,,news trips ", forKey: Preferences.Key.inboxes)
        #expect(preferences.inboxes == ["shop", "ops", "news", "trips"])
    }

    @Test(arguments: [(-1, 5), (50, 50), (100_000, 100)])
    func boundsLimit(stored: Int, limit: Int) {
        defaults.store.set(stored, forKey: Preferences.Key.limit)
        #expect(preferences.limit == limit)
    }

    @Test func opensMessagesAtWebAddress() {
        #expect(preferences.webURL()?.absoluteString == "http://localhost:8025")
        #expect(preferences.webURL(for: "abc")?.absoluteString == "http://localhost:8025/view/abc")
        preferences.web = "https://mail.example.com/pit/"
        #expect(preferences.webURL(for: "abc")?.absoluteString == "https://mail.example.com/pit/view/abc")
        preferences.web = "file:///Applications"
        #expect(preferences.webURL() == nil)
    }
}
