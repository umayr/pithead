import Foundation
import Testing

@testable import PitheadCore

@Suite struct ArrivalTests {
    private func message(_ id: String, at seconds: TimeInterval, tags: [String] = [], isRead: Bool = false)
        -> Message
    {
        Message(
            id: id, from: Mailbox(name: "Sender \(id)", address: "\(id)@example.com"),
            to: [Mailbox(address: "ops@example.com")], subject: "Subject \(id)",
            created: Date(timeIntervalSince1970: seconds), tags: tags, isRead: isRead)
    }

    @Test func reportsOnlyNewUnreadMail() {
        var tracker = ArrivalTracker()
        let old = message("old", at: 1)
        #expect(tracker.arrivals(in: [old]).isEmpty)
        #expect(tracker.arrivals(in: [old]).isEmpty)

        let new = message("new", at: 3)
        let read = message("read", at: 2, isRead: true)
        #expect(tracker.arrivals(in: [new, read, old]) == [new])
        #expect(tracker.arrivals(in: [new, read, old]).isEmpty)
    }

    @Test func reportsFirstMessageInEmptyMailbox() {
        var tracker = ArrivalTracker()
        #expect(tracker.arrivals(in: []).isEmpty)
        #expect(tracker.arrivals(in: [message("a", at: 1)]).count == 1)
    }

    @Test func staysQuietWhenNewestMailIsDeleted() {
        var tracker = ArrivalTracker()
        _ = tracker.arrivals(in: [message("b", at: 2), message("a", at: 1)])
        #expect(tracker.arrivals(in: [message("a", at: 1)]).isEmpty)
        #expect(tracker.arrivals(in: [message("b", at: 2), message("a", at: 1)]).isEmpty)
    }

    @Test func describesFindings() throws {
        let link = try #require(URL(string: "https://example.com/confirm?secret=1"))
        let alerts = MailAlert.alerts(
            for: [message("c", at: 3), message("b", at: 2, tags: ["shop"]), message("a", at: 1)],
            findings: ["a": .code("1234"), "b": .link(link)])
        #expect(alerts.map(\.messageID) == ["a", "b", "c"])
        #expect(alerts.map(\.title) == ["Sender a", "Sender b", "Sender c"])
        #expect(alerts.map(\.subtitle) == ["Subject a", "Subject b", "Subject c"])
        #expect(alerts.map(\.body) == ["Code: 1234\nops", "Link: example.com\nshop", "ops"])
        #expect(alerts.map(\.finding) == [.code("1234"), .link(link), nil])
    }

    @Test func summarizesManyMessages() {
        let alerts = MailAlert.alerts(for: (1...6).map { message("\($0)", at: Double($0)) }, findings: [:])
        #expect(alerts.map(\.title) == ["6 new messages"])
        #expect(alerts.first?.body == "Sender 1, Sender 2, Sender 3, Sender 4")
        #expect(alerts.first?.messageID == nil)
    }

    @Test(
        arguments: [
            ([], ["a", "b", "c"]), (["shop"], ["b"]), (["ops"], ["a", "c"]), (["other"], []),
        ] as [(Set<String>, [String])])
    func filtersByInbox(inboxes: Set<String>, ids: [String]) {
        let messages = [message("c", at: 3), message("b", at: 2, tags: ["Shop"]), message("a", at: 1)]
        let alerts = MailAlert.alerts(for: messages, findings: [:], inboxes: inboxes)
        #expect(alerts.compactMap(\.messageID) == ids)
    }
}
