import AppKit
import Network
import PitheadCore

/// Keeps the message list in step with Mailpit. It waits for Mailpit's events instead of polling.
@MainActor
final class Inbox: ObservableObject {
    enum State: Equatable { case connecting, online, offline(String) }

    static let shared = Inbox()

    @Published private(set) var state = State.connecting
    @Published private(set) var messages: [Message] = []
    @Published private(set) var unread = 0
    @Published private(set) var findings: [String: Finding] = [:]

    private var mailpit: Mailpit?
    private var connection: Task<Void, Never>?
    private var refresher: Task<Void, Never>?
    private var stale = false
    private var checked: Set<String> = []
    private var newest: Date?
    private let network = NWPathMonitor()
    private var networkKnown = false
    private var networkChange: Task<Void, Never>?

    var isOffline: Bool { if case .offline = state { true } else { false } }

    func start() {
        reconnect()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in Inbox.shared.reconnect() }
        }
        network.pathUpdateHandler = { _ in
            Task { @MainActor in Inbox.shared.networkChanged() }
        }
        network.start(queue: .main)
    }

    /// Network changes come in bursts, so wait for them to settle.
    private func networkChanged() {
        // The first report is the network as it already was.
        guard networkKnown else { networkKnown = true; return }
        networkChange?.cancel()
        networkChange = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { reconnect() }
        }
    }

    /// Reads the server settings again and starts over, forgetting the previous server's messages.
    func serverChanged() {
        messages = []
        findings = [:]
        checked = []
        unread = 0
        newest = nil
        state = .connecting
        reconnect()
    }

    func reconnect() {
        connection?.cancel()
        refresher?.cancel()
        refresher = nil
        stale = false
        connection = Task { await stayConnected() }
    }

    private func stayConnected() async {
        let username = Settings.text(Settings.Key.username)
        do {
            mailpit = try Mailpit(address: Settings.text(Settings.Key.server), username: username,
                                  password: username.isEmpty ? "" : Keychain.password())
        } catch {
            state = .offline(error.localizedDescription)
            return
        }
        guard let mailpit else { return }

        var delay = 2.0
        while !Task.isCancelled {
            let socket = mailpit.events()
            let keepAlive = Task { await Self.keepAlive(socket) }
            do {
                try await withTaskCancellationHandler {
                    // Listen first, so nothing that arrives while the list loads is missed.
                    socket.resume()
                    try await refresh()
                    try await Self.ping(socket)
                    state = .online
                    delay = 2
                    while true {
                        _ = try await socket.receive()
                        refreshSoon()
                    }
                } onCancel: {
                    socket.cancel(with: .goingAway, reason: nil)
                }
            } catch {
                if !Task.isCancelled { state = .offline(Self.explain(error)) }
            }
            keepAlive.cancel()
            socket.cancel()
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .seconds(delay))
            delay = min(delay * 2, 60)
        }
    }

    /// Socket errors read like "The operation couldn’t be completed. Socket is not connected".
    private static func explain(_ error: Error) -> String {
        (error as NSError).domain == NSPOSIXErrorDomain ? "The connection closed." : error.localizedDescription
    }

    /// A dropped network leaves the socket looking open, so check it now and then.
    private static func keepAlive(_ socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(45), tolerance: .seconds(15))
            guard !Task.isCancelled else { return }
            do { try await ping(socket) } catch { socket.cancel(); return }
        }
    }

    private static func ping(_ socket: URLSessionWebSocketTask) async throws {
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            socket.cancel()
        }
        defer { timeout.cancel() }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            var answered = false
            let lock = NSLock()
            socket.sendPing { error in
                // URLSession can call this twice when the socket closes.
                let first = lock.withLock { defer { answered = true }; return !answered }
                guard first else { return }
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    /// One arrival causes several events. Collect them into one refresh.
    private func refreshSoon() {
        stale = true
        guard refresher == nil else { return }
        refresher = Task {
            while stale, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                stale = false
                try? await refresh()
            }
            if !Task.isCancelled { refresher = nil }
        }
    }

    private func refresh() async throws {
        guard let mailpit else { return }
        let listing = try await mailpit.list(limit: Settings.limit)
        try Task.checkCancellation()
        if messages != listing.messages { messages = listing.messages }
        if unread != listing.unread { unread = listing.unread }

        let ids = Set(messages.map(\.id))
        checked.formIntersection(ids)
        if findings.keys.contains(where: { !ids.contains($0) }) { findings = findings.filter { ids.contains($0.key) } }

        let arrived = newest.map { last in listing.messages.filter { $0.created > last && !$0.read } } ?? []
        newest = max(listing.messages.map(\.created).max() ?? .distantPast, newest ?? .distantPast)

        for message in listing.messages where !checked.contains(message.id) && message.size < 2_000_000 {
            guard let source = try? await mailpit.source(message.id) else { continue }
            let subject = message.subject
            let finding = await Task.detached { Finding.find(subject: subject, content: Content(source: source)) }.value
            // The arrivals still need their notifications if a reconnect cancelled this.
            if Task.isCancelled { break }
            checked.insert(message.id)
            if let finding { findings[message.id] = finding }
        }
        Notifier.shared.announce(arrived, findings: findings)
    }

    // MARK: Actions

    func open(_ id: String? = nil) {
        let web = Settings.text(Settings.Key.web)
        guard var url = try? Mailpit.url(web.isEmpty ? Settings.text(Settings.Key.server) : web) else { return }
        if let id { url.append(path: "view/\(id)") }
        NSWorkspace.shared.open(url)
    }

    func copy(_ value: String, from id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        if Settings.flag(Settings.Key.readOnCopy) { act { try await $0.markRead([id]) } }
    }

    func markAllRead() { act { try await $0.markAllRead() } }

    private func act(_ change: @escaping (Mailpit) async throws -> Void) {
        guard let mailpit else { return }
        Task {
            do { try await change(mailpit) } catch { NSSound.beep() }
            refreshSoon()
        }
    }
}
