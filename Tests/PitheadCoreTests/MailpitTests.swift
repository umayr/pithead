import Foundation
import Testing

@testable import PitheadCore

/// Serialized, because the stubbed server is shared.
@Suite(.serialized) final class MailpitTests {
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        session = URLSession(configuration: configuration)
        StubServer.reset()
    }

    private func mailpit(username: String = "", password: String = "") throws -> Mailpit {
        try Mailpit(
            address: "http://mail.example.com/pit", username: username, password: password, session: session)
    }

    @Test(arguments: [
        (" localhost:8025/ ", "http://localhost:8025"),
        ("192.168.1.2:8025", "http://192.168.1.2:8025"),
        ("https://example.com/mail//", "https://example.com/mail"),
        ("HTTPS://example.com", "HTTPS://example.com"),
    ])
    func readsAddress(address: String, url: String) throws {
        #expect(try Mailpit.url(from: address).absoluteString == url)
    }

    @Test(arguments: ["", " ", "http://", "ftp://example.com", "file:///tmp"])
    func rejectsAddress(address: String) {
        #expect(throws: MailpitError.invalidAddress) { try Mailpit.url(from: address) }
    }

    @Test func listsMessages() async throws {
        StubServer.respond(with: #"{"total": 3, "unread": 1, "messages": []}"#)
        let listing = try await mailpit().messages(limit: 7)
        #expect(listing == Listing(total: 3, unread: 1, messages: []))

        let request = try #require(StubServer.requests.first)
        #expect(request.url == "http://mail.example.com/pit/api/v1/messages?limit=7")
        #expect(request.authorization == nil)
    }

    @Test func signsIn() async throws {
        _ = try await mailpit(username: "me", password: "p:w").source(of: "abc")
        let request = try #require(StubServer.requests.first)
        #expect(request.url == "http://mail.example.com/pit/api/v1/message/abc/raw")
        #expect(request.authorization == "Basic bWU6cDp3")
    }

    @Test func marksMessagesAsRead() async throws {
        try await mailpit().markAsRead(["a", "b"])
        let request = try #require(StubServer.requests.first)
        #expect(request.method == "PUT")
        let body = try JSONSerialization.jsonObject(with: request.body) as? NSDictionary
        #expect(body == ["IDs": ["a", "b"], "Read": true])
    }

    @Test func marksAllAsReadWithoutIDs() async throws {
        try await mailpit().markAllAsRead()
        let request = try #require(StubServer.requests.first)
        #expect(String(decoding: request.body, as: UTF8.self) == #"{"Read":true}"#)
    }

    /// Mailpit takes an empty list to mean every message.
    @Test func sendsNothingForNoMessages() async throws {
        try await mailpit().markAsRead([])
        #expect(StubServer.requests.isEmpty)
    }

    @Test(arguments: [(401, MailpitError.unauthorized), (403, .unauthorized), (500, .status(500))])
    func reportsStatus(status: Int, error: MailpitError) async throws {
        StubServer.respond(with: "", status: status)
        let mailpit = try mailpit()
        await #expect(throws: error) { try await mailpit.messages(limit: 1) }
    }

    @Test(arguments: ["<html>Sign in</html>", "{}", ""])
    func recognizesOtherServers(response: String) async throws {
        StubServer.respond(with: response)
        let mailpit = try mailpit()
        await #expect(throws: MailpitError.notMailpit) { try await mailpit.messages(limit: 1) }
    }

    @Test(arguments: [
        ("http://example.com", "ws://example.com/api/events"),
        ("https://example.com/mail", "wss://example.com/mail/api/events"),
    ])
    func opensEventSocket(address: String, url: String) throws {
        let socket = try Mailpit(address: address).events()
        #expect(socket.originalRequest?.url?.absoluteString == url)
    }
}

/// Answers every request of a session, and notes what was asked.
private final class StubServer: URLProtocol {
    struct Request {
        var url: String?
        var method: String?
        var authorization: String?
        var body: Data
    }

    // Safe because the tests that use it run one at a time, and wait for each request.
    nonisolated(unsafe) private(set) static var requests: [Request] = []
    nonisolated(unsafe) private static var response = (status: 200, body: Data())

    static func reset() {
        requests = []
        response = (200, Data())
    }

    static func respond(with body: String, status: Int = 200) {
        response = (status, Data(body.utf8))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: Self.response.status, httpVersion: nil, headerFields: nil)
        else { return }
        Self.requests.append(
            Request(
                url: url.absoluteString, method: request.httpMethod,
                authorization: request.value(forHTTPHeaderField: "Authorization"),
                body: request.httpBodyStream.map(Self.read) ?? Data()))
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.response.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer[..<count])
        }
        return data
    }
}
