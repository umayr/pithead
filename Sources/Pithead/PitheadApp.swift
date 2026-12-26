import SwiftUI

@main
struct PitheadApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            PanelView(inbox: delegate.inbox)
        } label: {
            MenuBarLabel(inbox: delegate.inbox)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(inbox: delegate.inbox, notifier: delegate.notifier)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let notifier: Notifier
    let inbox: Inbox

    override init() {
        let preferences = Preferences()
        let notifier = Notifier(preferences: preferences)
        self.notifier = notifier
        inbox = Inbox(preferences: preferences, announce: notifier.post)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        notifier.onResponse = { [inbox] response in
            switch response {
            case .open(let id): inbox.open(id)
            case .copy(let value, let id): inbox.copy(value, from: id)
            }
        }
        notifier.start()
        Task { await inbox.run() }
    }
}
