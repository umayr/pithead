import Foundation
import PitheadCore
import Testing

@testable import Pithead

@MainActor
private final class AlertLog {
    var alerts: [MailAlert] = []
}

/// Runs against a real Mailpit, if `MAILPIT` in the environment is the path of one.
@MainActor
@Suite(
    .serialized, .timeLimit(.minutes(1)),
    .enabled(if: MailpitServer.executable != nil, "Set MAILPIT to the path of a Mailpit executable"))
struct InboxTests {
    private let server: MailpitServer
    private let defaults: TemporaryDefaults
    private let log = AlertLog()
    private let inbox: Inbox

    private var alerts: [MailAlert] { log.alerts }

    init() throws {
        server = try MailpitServer()
        defaults = try TemporaryDefaults()
        let preferences = Preferences(store: defaults.store)
        preferences.server = server.address
        inbox = Inbox(preferences: preferences, password: { "" }, announce: { [log] in log.alerts += $0 })
    }

    @Test func followsMailbox() async throws {
        try await server.start()
        try await server.send(subject: "Your code", text: "Use code 70518.", tag: "trips")
        try await server.send(subject: "Hello", text: "Nothing here.", tag: "ops")
        inbox.reconnect()

        try await waitUntil { inbox.state == .online && inbox.findings.count == 1 }
        #expect(inbox.messages.map(\.title) == ["Hello", "Your code"])
        #expect(inbox.findings.values.first == .code("70518"))
        // Looking for codes must not mark anything as read.
        #expect(inbox.unread == 2)
        #expect(alerts.isEmpty)

        try await server.send(subject: "Another", text: "Your code is 900417", tag: "trips")
        try await waitUntil { !alerts.isEmpty }
        #expect(alerts.map(\.body) == ["Code: 900417\ntrips"])
        #expect(inbox.unread == 3)

        inbox.markAllAsRead()
        try await waitUntil { inbox.unread == 0 }
        #expect(inbox.messages.allSatisfy { $0.isRead })
        #expect(alerts.count == 1)
    }

    @Test func reconnectsAfterRestart() async throws {
        try await server.start()
        inbox.reconnect()
        try await waitUntil { inbox.state == .online }

        server.stop()
        try await waitUntil { inbox.isOffline }

        try await server.start()
        try await waitUntil { inbox.state == .online }
        try await server.send(subject: "Back", text: "", tag: "ops")
        try await waitUntil { inbox.messages.count == 1 }
    }

    @Test func forgetsPreviousServer() async throws {
        try await server.start()
        try await server.send(subject: "Hello", text: "", tag: "ops")
        inbox.reconnect()
        try await waitUntil { inbox.messages.count == 1 }

        inbox.preferences.server = "ftp://nowhere"
        inbox.serverChanged()
        #expect(inbox.messages.isEmpty)
        try await waitUntil { inbox.isOffline }
    }

    private func waitUntil(
        _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while !condition() {
            try #require(ContinuousClock.now < deadline, "Timed out", sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
