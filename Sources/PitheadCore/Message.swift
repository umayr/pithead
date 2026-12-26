import Foundation

/// A name and address from a message's headers.
public struct Mailbox: Codable, Equatable, Sendable {
    public var name: String
    public var address: String

    public init(name: String = "", address: String) {
        self.name = name
        self.address = address
    }

    private enum CodingKeys: String, CodingKey {
        case name = "Name"
        case address = "Address"
    }
}

/// A message as Mailpit lists it, without its text.
public struct Message: Identifiable, Equatable, Sendable {
    public var id: String
    public var from: Mailbox?
    public var to: [Mailbox]
    public var subject: String
    public var created: Date
    public var tags: [String]
    public var size: Int
    public var isRead: Bool

    public init(
        id: String, from: Mailbox? = nil, to: [Mailbox] = [], subject: String = "", created: Date = .now,
        tags: [String] = [], size: Int = 0, isRead: Bool = false
    ) {
        self.id = id
        self.from = from
        self.to = to
        self.subject = subject
        self.created = created
        self.tags = tags
        self.size = size
        self.isRead = isRead
    }

    /// The sender's name, or their address when they gave no name.
    public var sender: String {
        let name = from?.name.printable ?? ""
        return name.isEmpty ? from?.address.printable ?? "Unknown sender" : name
    }

    /// The first tag, or the name before the @ when the message has none.
    public var inbox: String {
        (tags.first ?? String(to.first?.address.prefix { $0 != "@" } ?? "")).printable
    }

    /// The subject, ready to show.
    public var title: String {
        let title = subject.printable
        return title.isEmpty ? "(no subject)" : title
    }
}

extension Message: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id = "ID"
        case from = "From"
        case to = "To"
        case subject = "Subject"
        case created = "Created"
        case tags = "Tags"
        case size = "Size"
        case isRead = "Read"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        from = try container.decodeIfPresent(Mailbox.self, forKey: .from)
        to = try container.decodeIfPresent([Mailbox].self, forKey: .to) ?? []
        subject = try container.decode(String.self, forKey: .subject)
        created = try container.decode(Date.self, forKey: .created)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        size = try container.decodeIfPresent(Int.self, forKey: .size) ?? 0
        isRead = try container.decode(Bool.self, forKey: .isRead)
    }
}

/// The newest messages, with counts for the whole mailbox.
public struct Listing: Decodable, Equatable, Sendable {
    public var total: Int
    public var unread: Int
    public var messages: [Message]
}

extension String {
    /// The text without control characters and text-direction overrides, which could disguise it.
    ///
    /// Anyone can send mail to Mailpit, so nothing from a message is shown without this.
    public var printable: String {
        let scalars = unicodeScalars.filter { scalar in
            switch scalar.value {
            case 0x202A...0x202E, 0x2066...0x2069: false
            default: scalar.properties.generalCategory != .control
            }
        }
        return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespaces)
    }
}
