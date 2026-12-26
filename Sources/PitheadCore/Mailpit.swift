import Foundation

public struct Address: Decodable, Equatable, Sendable {
    public let Name: String
    public let Address: String
}

public struct Message: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let from: Address?
    public let to: [Address]
    public let subject: String
    public let created: Date
    public let tags: [String]
    public let size: Int
    public var read: Bool

    enum CodingKeys: String, CodingKey {
        case id = "ID", from = "From", to = "To", subject = "Subject", created = "Created"
        case tags = "Tags", size = "Size", read = "Read"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        from = try c.decodeIfPresent(PitheadCore.Address.self, forKey: .from)
        to = try c.decodeIfPresent([PitheadCore.Address].self, forKey: .to) ?? []
        subject = try c.decode(String.self, forKey: .subject)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        size = try c.decodeIfPresent(Int.self, forKey: .size) ?? 0
        read = try c.decode(Bool.self, forKey: .read)
        let stamp = try c.decode(String.self, forKey: .created)
        guard let date = Self.date(stamp) else {
            throw DecodingError.dataCorruptedError(forKey: .created, in: c, debugDescription: "Bad date \(stamp)")
        }
        created = date
    }

    /// Go writes 0 to 9 fractional digits, which ISO8601DateFormatter doesn't accept.
    static func date(_ stamp: String) -> Date? {
        let whole = stamp.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        guard let date = ISO8601DateFormatter().date(from: whole) else { return nil }
        guard let range = stamp.range(of: #"\.\d+"#, options: .regularExpression) else { return date }
        return date.addingTimeInterval(Double("0" + stamp[range]) ?? 0)
    }

    public var sender: String {
        let name = (from?.Name ?? "").printable
        return name.isEmpty ? (from?.Address ?? "Unknown sender").printable : name
    }

    /// The first tag, or the name before the @ when the message has none.
    public var inbox: String {
        if let tag = tags.first { return tag.printable }
        return String((to.first?.Address ?? "").prefix { $0 != "@" }).printable
    }

    public var title: String {
        let text = subject.printable
        return text.isEmpty ? "(no subject)" : text
    }
}

extension String {
    /// Anyone can send mail here, so drop control characters and text-direction overrides before showing it.
    public var printable: String {
        let kept = unicodeScalars.filter { s in
            !(s.properties.generalCategory == .control || (0x202A...0x202E).contains(s.value) || (0x2066...0x2069).contains(s.value))
        }
        return String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespaces)
    }
}

public struct Listing: Decodable, Sendable {
    public let total: Int
    public let unread: Int
    public let messages: [Message]
}

public enum MailpitError: LocalizedError, Equatable {
    case badAddress, unauthorized, notMailpit, status(Int)

    public var errorDescription: String? {
        switch self {
        case .badAddress: "Enter an address such as http://localhost:8025."
        case .unauthorized: "Mailpit needs a username and password, or they are wrong."
        case .notMailpit: "Something answered at this address, but it isn’t Mailpit."
        case .status(let code): "Mailpit answered with error \(code)."
        }
    }
}

public struct Mailpit: Sendable {
    public let base: URL
    let authorization: String?

    public init(address: String, username: String = "", password: String = "") throws {
        base = try Self.url(address)
        authorization = username.isEmpty ? nil : "Basic " + Data("\(username):\(password)".utf8).base64EncodedString()
    }

    public static func url(_ address: String) throws -> URL {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "http://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false
        else { throw MailpitError.badAddress }
        return url
    }

    func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil) -> URLRequest {
        let url = base.appending(path: path)
        var request = URLRequest(url: query.isEmpty ? url : url.appending(queryItems: query), timeoutInterval: 10)
        request.httpMethod = method
        request.httpBody = body
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let authorization { request.setValue(authorization, forHTTPHeaderField: "Authorization") }
        return request
    }

    func fetch(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return data
        case 401, 403: throw MailpitError.unauthorized
        case let code: throw MailpitError.status(code)
        }
    }

    public func list(limit: Int) async throws -> Listing {
        let data = try await fetch(request("api/v1/messages", query: [.init(name: "limit", value: String(limit))]))
        do { return try JSONDecoder().decode(Listing.self, from: data) } catch { throw MailpitError.notMailpit }
    }

    /// The message source. Unlike Mailpit's message and view endpoints, this doesn't mark it as read.
    public func source(_ id: String) async throws -> Data {
        try await fetch(request("api/v1/message/\(id)/raw"))
    }

    public func markRead(_ ids: [String]) async throws {
        // Mailpit applies a request without IDs to every message.
        guard !ids.isEmpty else { return }
        try await setRead(["IDs": ids, "Read": true])
    }

    public func markAllRead() async throws { try await setRead(["Read": true]) }

    private func setRead(_ body: [String: Any]) async throws {
        _ = try await fetch(request("api/v1/messages", method: "PUT", body: JSONSerialization.data(withJSONObject: body)))
    }

    /// Mailpit sends an event here whenever a message arrives, changes or is deleted.
    public func events() -> URLSessionWebSocketTask {
        var request = request("api/events")
        var parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
        parts.scheme = parts.scheme?.lowercased() == "https" ? "wss" : "ws"
        request.url = parts.url
        return URLSession.shared.webSocketTask(with: request)
    }
}
