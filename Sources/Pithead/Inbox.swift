import AppKit
import Network
import Observation
import PitheadCore
import os

/// Keeps the message list in step with Mailpit. It waits for Mailpit's events instead of polling.
@MainActor
@Observable
final class Inbox {
    enum State: Equatable {
        case connecting
        case online
        case offline(reason: String)
    }

    private(set) var state = State.connecting
    private(set) var messages: [Message] = []
    private(set) var unread = 0
    private(set) var findings: [Message.ID: Finding] = [:]

    var isOffline: Bool {
        if case .offline = state { true } else { false }
    }

    let preferences: Preferences
    @ObservationIgnored private let password: () -> String
    @ObservationIgnored private let announce: @MainActor ([MailAlert]) -> Void

    @ObservationIgnored private var mailpit: Mailpit?
    @ObservationIgnored private var connection: Task<Void, Never>?
    @ObservationIgnored private var refresher: Task<Void, Never>?
    @ObservationIgnored private var needsRefresh = false
    @ObservationIgnored private var searched: Set<Message.ID> = []
    @ObservationIgnored private var tracker = ArrivalTracker()

    /// - Parameters:
    ///   - password: Asked for only when there is a username.
    ///   - announce: Gets the alerts to show when mail arrives.
    init(
        preferences: Preferences, password: @escaping () -> String = Keychain.password,
        announce: @escaping @MainActor ([MailAlert]) -> Void
    ) {
        self.preferences = preferences
        self.password = password
        self.announce = announce
    }

    // MARK: Connection

    /// Connects, and connects again whenever the Mac wakes up or changes network. Runs until cancelled.
    func run() async {
        reconnect()
        await withDiscardingTaskGroup { group in
            group.addTask { await self.reconnectAfterWaking() }
            group.addTask { await self.reconnectOnNetworkChange() }
        }
    }

    private func reconnectAfterWaking() async {
        let wakes = NSWorkspace.shared.notificationCenter
            .notifications(named: NSWorkspace.didWakeNotification).map { _ in }
        for await _ in wakes { reconnect() }
    }

    private func reconnectOnNetworkChange() async {
        var pending: Task<Void, Never>?
        // The first path is the network as it already was.
        for await _ in NWPathMonitor().dropFirst() {
            // Changes come in bursts, so wait for them to settle.
            pending?.cancel()
            pending = Task {
                guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
                reconnect()
            }
        }
    }

    /// Starts over with the server in the settings, and forgets the messages of the previous one.
    func serverChanged() {
        state = .connecting
        messages = []
        unread = 0
        findings = [:]
        searched = []
        tracker = ArrivalTracker()
        reconnect()
    }

    func reconnect() {
        connection?.cancel()
        refresher?.cancel()
        refresher = nil
        needsRefresh = false
        connection = Task { await stayConnected() }
    }

    private func stayConnected() async {
        let mailpit: Mailpit
        do {
            let username = preferences.username
            mailpit = try Mailpit(
                address: preferences.server, username: username, password: username.isEmpty ? "" : password())
        } catch {
            state = .offline(reason: error.localizedDescription)
            return
        }
        self.mailpit = mailpit

        var delay = Duration.seconds(2)
        while !Task.isCancelled {
            do {
                try await listen(to: mailpit) { delay = .seconds(2) }
            } catch {
                guard !Task.isCancelled else { return }
                state = .offline(reason: Self.reason(for: error))
            }
            try? await Task.sleep(for: delay)
            delay = min(delay * 2, .seconds(60))
        }
    }

    /// Refreshes on every event from Mailpit, until the connection fails.
    private func listen(to mailpit: Mailpit, onConnect: () -> Void) async throws {
        let socket = mailpit.events()
        let heartbeat = Task { await socket.keepAlive() }
        defer {
            heartbeat.cancel()
            socket.cancel()
        }
        try await withTaskCancellationHandler {
            // Listen first, so that nothing that arrives while the list loads is missed.
            socket.resume()
            try await refresh()
            try await socket.ping()
            state = .online
            onConnect()
            while true {
                _ = try await socket.receive()
                scheduleRefresh()
            }
        } onCancel: {
            socket.cancel()
        }
    }

    private static func reason(for error: any Error) -> String {
        // A socket's own errors read like "The operation couldn’t be completed. Socket is not connected".
        error is POSIXError || (error as NSError).domain == NSPOSIXErrorDomain
            ? "The connection closed." : error.localizedDescription
    }

    // MARK: Messages

    /// Refreshes soon. One arrival causes several events, and they share a refresh.
    private func scheduleRefresh() {
        needsRefresh = true
        guard refresher == nil else { return }
        refresher = Task {
            while needsRefresh {
                guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
                needsRefresh = false
                try? await refresh()
                guard !Task.isCancelled else { return }
            }
            refresher = nil
        }
    }

    private func refresh() async throws {
        guard let mailpit else { return }
        let listing = try await mailpit.messages(limit: preferences.limit)
        try Task.checkCancellation()

        // Setting these redraws the views, even when nothing changed.
        if messages != listing.messages { messages = listing.messages }
        if unread != listing.unread { unread = listing.unread }

        let arrivals = tracker.arrivals(in: listing.messages)
        await findCodesAndLinks(in: listing.messages, using: mailpit)
        guard preferences.notifies, !arrivals.isEmpty else { return }
        announce(MailAlert.alerts(for: arrivals, findings: findings, inboxes: preferences.inboxes))
    }

    private func findCodesAndLinks(in messages: [Message], using mailpit: Mailpit) async {
        let ids = Set(messages.map(\.id))
        searched.formIntersection(ids)
        if !ids.isSuperset(of: findings.keys) { findings = findings.filter { ids.contains($0.key) } }

        // A bigger message is mostly attachments, and not worth downloading for a code.
        for message in messages where !searched.contains(message.id) && message.size < 2_000_000 {
            guard let source = try? await mailpit.source(of: message.id) else { continue }
            let finding = await Self.finding(in: source, subject: message.subject)
            guard !Task.isCancelled else { return }
            searched.insert(message.id)
            if let finding { findings[message.id] = finding }
        }
    }

    /// Runs off the main actor, because a large message takes a while to read.
    private nonisolated static func finding(in source: Data, subject: String) async -> Finding? {
        Finding(subject: subject, body: MessageBody(source: source))
    }

    // MARK: Actions

    /// Opens a message, or Mailpit's front page, in the browser.
    func open(_ id: Message.ID? = nil) {
        guard let url = preferences.webURL(for: id) else { return }
        NSWorkspace.shared.open(url)
    }

    func copy(_ value: String, from id: Message.ID) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        guard preferences.readsOnCopy else { return }
        update { try await $0.markAsRead([id]) }
    }

    func markAllAsRead() {
        update { try await $0.markAllAsRead() }
    }

    private func update(_ change: @escaping @Sendable (Mailpit) async throws -> Void) {
        guard let mailpit else { return }
        Task {
            do {
                try await change(mailpit)
            } catch {
                NSSound.beep()
            }
            scheduleRefresh()
        }
    }
}

extension URLSessionWebSocketTask {
    /// Checks the connection now and then, because a dropped network leaves the socket looking open.
    fileprivate func keepAlive() async {
        while (try? await Task.sleep(for: .seconds(45), tolerance: .seconds(15))) != nil {
            guard (try? await ping()) != nil else { return cancel() }
        }
    }

    /// Waits for the server's answer, and closes the socket if none comes in 10 seconds.
    fileprivate func ping() async throws {
        let timeout = Task {
            try await Task.sleep(for: .seconds(10))
            cancel()
        }
        defer { timeout.cancel() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let hasResumed = OSAllocatedUnfairLock(initialState: false)
            sendPing { error in
                // URLSession can call this twice when the socket closes, and a continuation resumes once.
                let isRepeat = hasResumed.withLock { hasResumed in
                    defer { hasResumed = true }
                    return hasResumed
                }
                guard !isRepeat else { return }
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
