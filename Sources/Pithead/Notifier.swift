import PitheadCore
import UserNotifications

/// Shows notifications and passes on what the user does with them.
@MainActor
final class Notifier: NSObject {
    enum Response: Equatable {
        case open(Message.ID?)
        case copy(String, from: Message.ID)
    }

    var onResponse: (Response) -> Void = { _ in }

    private enum Identifier {
        static let open = "open"
        static let copy = "copy"
        static let code = "code"
        static let link = "link"
        static let summary = "summary"
        static let messageID = "id"
        static let value = "copy"
    }

    private let preferences: Preferences

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            Self.category(Identifier.code, copyTitle: "Copy Code"),
            Self.category(Identifier.link, copyTitle: "Copy Link"),
        ])
        if preferences.notifies { requestPermission() }
    }

    func requestPermission() {
        Task {
            try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
    }

    func post(_ alerts: [MailAlert]) {
        for alert in alerts {
            let content = Self.content(for: alert)
            if preferences.playsSound { content.sound = .default }
            let id = alert.messageID ?? Identifier.summary
            UNUserNotificationCenter.current()
                .add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    static func content(for alert: MailAlert) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.subtitle = alert.subtitle
        content.body = alert.body
        content.threadIdentifier = alert.inbox
        if let id = alert.messageID { content.userInfo[Identifier.messageID] = id }
        if let finding = alert.finding {
            content.userInfo[Identifier.value] = finding.value
            content.categoryIdentifier =
                switch finding {
                case .code: Identifier.code
                case .link: Identifier.link
                }
        }
        return content
    }

    /// What a click on a notification or one of its buttons asks for.
    nonisolated static func response(to action: String, userInfo: [AnyHashable: Any]) -> Response? {
        let id = userInfo[Identifier.messageID] as? String
        switch action {
        case UNNotificationDefaultActionIdentifier, Identifier.open:
            return .open(id)
        case Identifier.copy:
            guard let id, let value = userInfo[Identifier.value] as? String else { return nil }
            return .copy(value, from: id)
        default:
            return nil
        }
    }

    private static func category(_ identifier: String, copyTitle: String) -> UNNotificationCategory {
        let actions = [
            UNNotificationAction(identifier: Identifier.copy, title: copyTitle),
            UNNotificationAction(identifier: Identifier.open, title: "Open"),
        ]
        return UNNotificationCategory(identifier: identifier, actions: actions, intentIdentifiers: [])
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let response = Self.response(to: response.actionIdentifier, userInfo: userInfo) {
            Task { @MainActor in onResponse(response) }
        }
        completionHandler()
    }
}
