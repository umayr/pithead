import PitheadCore
import UserNotifications

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let open = UNNotificationAction(identifier: "open", title: "Open")
        let categories = [("code", "Copy Code"), ("link", "Copy Link")].map { id, title in
            UNNotificationCategory(identifier: id, actions: [UNNotificationAction(identifier: "copy", title: title), open],
                                   intentIdentifiers: [])
        }
        center.setNotificationCategories(Set(categories))
        if Settings.flag(Settings.Key.notify) { requestPermission() }
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func announce(_ arrived: [Message], findings: [String: Finding]) {
        guard Settings.flag(Settings.Key.notify) else { return }
        let inboxes = Settings.inboxes
        let wanted = inboxes.isEmpty ? arrived : arrived.filter { message in
            inboxes.contains(message.inbox.lowercased()) || message.tags.contains { inboxes.contains($0.lowercased()) }
        }
        guard !wanted.isEmpty else { return }

        // After a night asleep there can be many. One notification is enough then.
        if wanted.count > 3 {
            let content = UNMutableNotificationContent()
            content.title = "\(wanted.count) new messages"
            content.body = Set(wanted.map(\.sender)).sorted().prefix(4).joined(separator: ", ")
            post(content, id: "summary")
            return
        }
        for message in wanted.reversed() {
            let content = UNMutableNotificationContent()
            content.title = message.sender
            content.subtitle = message.title
            content.threadIdentifier = message.inbox
            content.userInfo = ["id": message.id]
            var lines = [message.inbox]
            if let finding = findings[message.id] {
                content.userInfo["copy"] = finding.value
                switch finding {
                case .code(let code): content.categoryIdentifier = "code"; lines.insert("Code: \(code)", at: 0)
                case .link(let url): content.categoryIdentifier = "link"; lines.insert("Link: \(url.host ?? "")", at: 0)
                }
            }
            content.body = lines.filter { !$0.isEmpty }.joined(separator: "\n")
            post(content, id: message.id)
        }
    }

    private func post(_ content: UNMutableNotificationContent, id: String) {
        if Settings.flag(Settings.Key.sound) { content.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let id = info["id"] as? String, copy = info["copy"] as? String, action = response.actionIdentifier
        await MainActor.run {
            if action == "copy", let id, let copy {
                Inbox.shared.copy(copy, from: id)
            } else if action != UNNotificationDismissActionIdentifier {
                Inbox.shared.open(id)
            }
        }
    }
}
