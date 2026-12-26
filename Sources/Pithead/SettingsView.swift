import PitheadCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let inbox: Inbox
    let notifier: Notifier

    var body: some View {
        Form {
            ServerSection(inbox: inbox)
            NotificationSection(notifier: notifier)
            MenuBarSection(inbox: inbox)
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ServerSection: View {
    private enum Outcome {
        case success(String)
        case failure(String)
    }

    let inbox: Inbox
    @State private var address = ""
    @State private var web = ""
    @State private var username = ""
    @State private var password = ""
    @State private var isConnecting = false
    @State private var outcome: Outcome?

    var body: some View {
        Section("Server") {
            TextField("Address", text: $address, prompt: Text("http://localhost:8025"))
            TextField("Web address", text: $web, prompt: Text("Same as address"))
                .help(
                    "Where messages open in your browser, if that’s different, such as behind a reverse proxy."
                )
            TextField("Username", text: $username, prompt: Text("None"))
            if !username.isEmpty {
                SecureField("Password", text: $password)
            }
            HStack {
                switch outcome {
                case .success(let text): Text(text).foregroundStyle(.secondary)
                case .failure(let text): Text(text).foregroundStyle(.red)
                case nil: EmptyView()
                }
                Spacer()
                if isConnecting { ProgressView().controlSize(.small) }
                Button("Connect") {
                    Task { await connect() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isConnecting)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        address = inbox.preferences.server
        web = inbox.preferences.web
        username = inbox.preferences.username
        password = username.isEmpty ? "" : Keychain.password()
        outcome = nil
    }

    /// Saves only a server that answers, so that a typo doesn't replace one that works.
    private func connect() async {
        isConnecting = true
        outcome = nil
        defer { isConnecting = false }
        do {
            if !web.isEmpty { _ = try Mailpit.url(from: web) }
            let mailpit = try Mailpit(address: address, username: username, password: password)
            let listing = try await mailpit.messages(limit: 1)
            try Keychain.save(username.isEmpty ? "" : password)
            inbox.preferences.server = address
            inbox.preferences.web = web
            inbox.preferences.username = username
            inbox.serverChanged()
            outcome = .success("Connected: \(listing.total) messages, \(listing.unread) unread.")
        } catch {
            outcome = .failure(error.localizedDescription)
        }
    }
}

private struct NotificationSection: View {
    let notifier: Notifier
    @AppStorage(Preferences.Key.notifies) private var notifies = true
    @AppStorage(Preferences.Key.playsSound) private var playsSound = true
    @AppStorage(Preferences.Key.inboxes) private var inboxes = ""

    var body: some View {
        Section("Notifications") {
            Toggle("Notify me about new mail", isOn: $notifies)
                .onChange(of: notifies) {
                    if notifies { notifier.requestPermission() }
                }
            Group {
                Toggle("Play a sound", isOn: $playsSound)
                TextField("Only these inboxes", text: $inboxes, prompt: Text("All"))
                    .help("Tags or names before the @, separated by commas.")
            }
            .disabled(!notifies)
        }
    }
}

private struct MenuBarSection: View {
    let inbox: Inbox
    @AppStorage(Preferences.Key.showsCount) private var showsCount = true
    @AppStorage(Preferences.Key.limit) private var limit = 20
    @AppStorage(Preferences.Key.readsOnCopy) private var readsOnCopy = false
    @State private var startsAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Section("Menu bar") {
            Toggle("Show the unread count", isOn: $showsCount)
            Picker("Messages to list", selection: $limit) {
                ForEach([10, 20, 50, 100], id: \.self) { Text($0, format: .number) }
            }
            .onChange(of: limit) { inbox.reconnect() }
            Toggle("Mark a message as read when I copy from it", isOn: $readsOnCopy)
            Toggle(
                "Start at login",
                isOn: Binding {
                    startsAtLogin
                } set: {
                    setStartsAtLogin($0)
                })
            if let loginError {
                Text(loginError).foregroundStyle(.red)
            }
        }
    }

    private func setStartsAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }
}
