import Foundation
import Testing

/// A Mailpit of its own for a test, with an empty mailbox that is deleted afterwards.
@MainActor
final class MailpitServer {
    nonisolated static let executable = ProcessInfo.processInfo.environment["MAILPIT"]

    let address: String
    private let port = Int.random(in: 20_000...50_000)
    private let folder: URL
    private var process: Process?

    init() throws {
        address = "http://127.0.0.1:\(port)"
        folder = FileManager.default.temporaryDirectory.appending(path: "pithead-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        process?.terminate()
        process?.waitUntilExit()
        try? FileManager.default.removeItem(at: folder)
    }

    func start() async throws {
        let process = Process()
        process.executableURL = URL(filePath: try #require(Self.executable))
        process.arguments = [
            "--listen", "127.0.0.1:\(port)", "--smtp", "127.0.0.1:\(port + 1)",
            "--database", folder.appending(path: "mailpit.db").path, "--disable-version-check", "--quiet",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.process = process

        let ready = try #require(URL(string: "\(address)/readyz"))
        for _ in 0..<500 {
            if let (_, response) = try? await URLSession.shared.data(from: ready),
                (response as? HTTPURLResponse)?.statusCode == 200
            {
                return
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("Mailpit didn’t start")
    }

    func stop() {
        process?.terminate()
        process?.waitUntilExit()
        process = nil
    }

    func send(subject: String, text: String, tag: String) async throws {
        var request = URLRequest(url: try #require(URL(string: "\(address)/api/v1/send")))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "From": ["Email": "sender@example.com"], "To": [["Email": "\(tag)@example.com"]],
            "Subject": subject, "Text": text, "Tags": [tag],
        ])
        let (_, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
    }
}
