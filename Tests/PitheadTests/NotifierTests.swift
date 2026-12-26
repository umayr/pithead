import Foundation
import PitheadCore
import Testing
import UserNotifications

@testable import Pithead

@MainActor
@Suite struct NotifierTests {
    private func content(finding: Finding?) throws -> UNMutableNotificationContent {
        let message = Message(
            id: "abc", from: Mailbox(name: "Shop", address: ""), subject: "Hi", tags: ["shop"])
        let findings = finding.map { ["abc": $0] } ?? [:]
        let alert = try #require(MailAlert.alerts(for: [message], findings: findings).first)
        return Notifier.content(for: alert)
    }

    @Test func offersToCopyCode() throws {
        let content = try content(finding: .code("1234"))
        #expect(content.title == "Shop")
        #expect(content.subtitle == "Hi")
        #expect(content.body == "Code: 1234\nshop")
        #expect(content.threadIdentifier == "shop")
        #expect(content.categoryIdentifier == "code")
        let response = Notifier.response(to: "copy", userInfo: content.userInfo)
        #expect(response == .copy("1234", from: "abc"))
    }

    @Test func opensMessageOnClick() throws {
        let content = try content(finding: nil)
        #expect(content.categoryIdentifier.isEmpty)
        for action in [UNNotificationDefaultActionIdentifier, "open"] {
            #expect(Notifier.response(to: action, userInfo: content.userInfo) == .open("abc"))
        }
        #expect(Notifier.response(to: "copy", userInfo: content.userInfo) == nil)
    }

    @Test func opensMailpitFromSummary() {
        #expect(Notifier.response(to: UNNotificationDefaultActionIdentifier, userInfo: [:]) == .open(nil))
    }

    @Test func ignoresDismissal() {
        let action = UNNotificationDismissActionIdentifier
        #expect(Notifier.response(to: action, userInfo: ["id": "abc"]) == nil)
    }
}
