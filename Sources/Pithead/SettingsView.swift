import PitheadCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var inbox: Inbox

    @State private var server = ""
    @State private var web = ""
    @State private var username = ""
    @State private var password = ""
    @State private var testing = false
    @State private var result: (ok: Bool, text: String)?

    @AppStorage(Settings.Key.notify) private var notify = true
    @AppStorage(Settings.Key.sound) private var sound = true
    @AppStorage(Settings.Key.inboxes) private var inboxes = ""
    @AppStorage(Settings.Key.showCount) private var showCount = true
    @AppStorage(Settings.Key.limit) private var limit = 20
    @AppStorage(Settings.Key.readOnCopy) private var readOnCopy = false

    @State private var atLogin = false
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Server") {
                TextField("Address", text: $server, prompt: Text("http://localhost:8025"))
                TextField("Web address", text: $web, prompt: Text("Same as address"))
                    .help("Where messages open in your browser, if that’s different, such as behind a reverse proxy.")
                TextField("Username", text: $username, prompt: Text("None"))
                if !username.isEmpty { SecureField("Password", text: $password) }
                HStack {
                    if let result {
                        Text(result.text).foregroundStyle(result.ok ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if testing { ProgressView().controlSize(.small) }
                    Button("Connect") { connect() }.disabled(testing).keyboardShortcut(.defaultAction)
                }
            }
            Section("Notifications") {
                Toggle("Notify me about new mail", isOn: $notify)
                    .onChange(of: notify) { if notify { Notifier.shared.requestPermission() } }
                Toggle("Play a sound", isOn: $sound).disabled(!notify)
                TextField("Only these inboxes", text: $inboxes, prompt: Text("All")).disabled(!notify)
                    .help("Tags or names before the @, separated by commas.")
            }
            Section("Menu bar") {
                Toggle("Show the unread count", isOn: $showCount)
                Picker("Messages to list", selection: $limit) {
                    ForEach([10, 20, 50, 100], id: \.self) { Text(String($0)).tag($0) }
                }
                .onChange(of: limit) { inbox.reconnect() }
                Toggle("Mark a message as read when I copy from it", isOn: $readOnCopy)
                Toggle("Start at login", isOn: Binding(get: { atLogin }, set: setAtLogin))
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: load)
    }

    private func load() {
        server = Settings.text(Settings.Key.server)
        web = Settings.text(Settings.Key.web)
        username = Settings.text(Settings.Key.username)
        password = username.isEmpty ? "" : Keychain.password()
        atLogin = SMAppService.mainApp.status == .enabled
        result = nil
    }

    /// Saves only an address that answers, so a typo doesn't replace one that works.
    private func connect() {
        testing = true
        result = nil
        Task {
            defer { testing = false }
            do {
                if !web.isEmpty { _ = try Mailpit.url(web) }
                let found = try await Mailpit(address: server, username: username, password: password).list(limit: 1)
                guard Keychain.save(username.isEmpty ? "" : password) else {
                    result = (false, "Couldn’t save the password in the Keychain.")
                    return
                }
                let store = UserDefaults.standard
                store.set(server, forKey: Settings.Key.server)
                store.set(web, forKey: Settings.Key.web)
                store.set(username, forKey: Settings.Key.username)
                result = (true, "Connected: \(found.total) messages, \(found.unread) unread.")
                inbox.serverChanged()
            } catch {
                result = (false, error.localizedDescription)
            }
        }
    }

    private func setAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        atLogin = SMAppService.mainApp.status == .enabled
    }
}
