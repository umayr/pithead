import Foundation

/// Tells new mail apart from mail that was already there.
public struct ArrivalTracker: Sendable {
    private var newest: Date?

    public init() {}

    /// The unread messages that arrived since the last call. The first call only takes note of what's there.
    public mutating func arrivals(in messages: [Message]) -> [Message] {
        let previous = newest
        newest = max(messages.map(\.created).max() ?? .distantPast, previous ?? .distantPast)
        guard let previous else { return [] }
        return messages.filter { $0.created > previous && !$0.isRead }
    }
}

/// What a notification about new mail says.
public struct MailAlert: Equatable, Sendable {
    /// The message it is about. A summary of several has none.
    public var messageID: Message.ID?
    public var title: String
    public var subtitle = ""
    public var body: String
    public var inbox = ""
    public var finding: Finding?

    /// Most of the time this is one alert a message. After a night asleep it is a single summary.
    ///
    /// - Parameter inboxes: The inboxes to tell about, in lower case. Empty means all of them.
    public static func alerts(
        for messages: [Message], findings: [Message.ID: Finding], inboxes: Set<String> = []
    ) -> [MailAlert] {
        let wanted = messages.filter { message in
            inboxes.isEmpty
                || !inboxes.isDisjoint(with: (message.tags + [message.inbox]).map { $0.lowercased() })
        }
        if wanted.count > 3 {
            let senders = Set(wanted.map(\.sender)).sorted().prefix(4).joined(separator: ", ")
            return [MailAlert(title: "\(wanted.count) new messages", body: senders)]
        }
        // Oldest first, so the newest ends up on top.
        return wanted.reversed().map { MailAlert(message: $0, finding: findings[$0.id]) }
    }

    private init(title: String, body: String) {
        self.title = title
        self.body = body
    }

    private init(message: Message, finding: Finding?) {
        let hint: String? =
            switch finding {
            case .code(let code): "Code: \(code)"
            case .link(let url): "Link: \(url.host() ?? "")"
            case nil: nil
            }
        messageID = message.id
        title = message.sender
        subtitle = message.title
        body = [hint, message.inbox].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n")
        inbox = message.inbox
        self.finding = finding
    }
}
