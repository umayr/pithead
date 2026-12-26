import Foundation

/// Why Mailpit couldn't be used.
public enum MailpitError: LocalizedError, Equatable {
    case invalidAddress
    case unauthorized
    case notMailpit
    case status(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidAddress: "Enter an address such as http://localhost:8025."
        case .unauthorized: "Mailpit needs a username and password, or they are wrong."
        case .notMailpit: "Something answered at this address, but it isn’t Mailpit."
        case .status(let code): "Mailpit answered with error \(code)."
        }
    }
}

/// A client for the parts of Mailpit's API that Pithead uses.
public struct Mailpit: Sendable {
    public let baseURL: URL
    private let authorization: String?
    private let session: URLSession

    public init(
        address: String, username: String = "", password: String = "", session: URLSession = .shared
    ) throws {
        baseURL = try Self.url(from: address)
        authorization =
            username.isEmpty ? nil : "Basic " + Data("\(username):\(password)".utf8).base64EncodedString()
        self.session = session
    }

    /// Turns what someone typed, such as `localhost:8025/`, into a URL.
    public static func url(from address: String) throws -> URL {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "http://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
            ["http", "https"].contains(scheme), let host = url.host(), !host.isEmpty
        else { throw MailpitError.invalidAddress }
        return url
    }

    /// The newest messages, newest first.
    public func messages(limit: Int) async throws -> Listing {
        let request = request("api/v1/messages", query: [URLQueryItem(name: "limit", value: String(limit))])
        let data = try await data(for: request)
        do {
            return try Self.decoder.decode(Listing.self, from: data)
        } catch {
            throw MailpitError.notMailpit
        }
    }

    /// The source of a message.
    ///
    /// Unlike Mailpit's message and view endpoints, this doesn't mark the message as read.
    public func source(of id: Message.ID) async throws -> Data {
        try await data(for: request("api/v1/message/\(id)/raw"))
    }

    public func markAsRead(_ ids: [Message.ID]) async throws {
        // Mailpit applies a request without IDs to every message.
        guard !ids.isEmpty else { return }
        try await update(ReadUpdate(ids: ids))
    }

    public func markAllAsRead() async throws {
        try await update(ReadUpdate(ids: nil))
    }

    /// A socket on which Mailpit sends an event when a message arrives, changes or is deleted.
    public func events() -> URLSessionWebSocketTask {
        var request = request("api/events")
        if let url = request.url, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.scheme = components.scheme?.lowercased() == "https" ? "wss" : "ws"
            request.url = components.url
        }
        return session.webSocketTask(with: request)
    }

    // MARK: Requests

    private struct ReadUpdate: Encodable {
        var ids: [Message.ID]?
        var read = true

        enum CodingKeys: String, CodingKey {
            case ids = "IDs"
            case read = "Read"
        }
    }

    private func update(_ update: ReadUpdate) async throws {
        var request = request("api/v1/messages")
        request.httpMethod = "PUT"
        request.httpBody = try JSONEncoder().encode(update)
        _ = try await data(for: request)
    }

    private func request(_ path: String, query: [URLQueryItem] = []) -> URLRequest {
        var url = baseURL.appending(path: path)
        // Even an empty list adds a question mark.
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        return request
    }

    private func data(for request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw MailpitError.notMailpit }
        switch response.statusCode {
        case 200: return data
        case 401, 403: throw MailpitError.unauthorized
        default: throw MailpitError.status(response.statusCode)
        }
    }

    // MARK: Decoding

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
            }
            return date
        }
        return decoder
    }

    /// Reads a date with any number of fractional digits.
    ///
    /// Go writes 0 to 9 of them, and Foundation's ISO 8601 parser wants a fixed number.
    static func date(from text: String) -> Date? {
        guard let match = text.wholeMatch(of: /([^.]+?)(\.\d+)?(Z|[+-]\d\d:\d\d)/),
            let date = try? Date(String(match.1 + match.3), strategy: .iso8601)
        else { return nil }
        let fraction = match.2.flatMap { Double("0" + $0) } ?? 0
        return date.addingTimeInterval(fraction)
    }
}
