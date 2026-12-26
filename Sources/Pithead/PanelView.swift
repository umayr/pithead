import PitheadCore
import SwiftUI

/// What opens from the menu bar: the latest messages.
struct PanelView: View {
    let inbox: Inbox
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 372)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Mailpit").fontWeight(.semibold)
            if !inbox.isOffline {
                Text(summary).foregroundStyle(.secondary)
            }
            Spacer()
            if !inbox.isOffline, inbox.unread > 0 {
                Button("Mark all read", action: inbox.markAllAsRead).buttonStyle(.text)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(status)
                .foregroundStyle(inbox.isOffline ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            Spacer()
            Button("Open Mailpit") { inbox.open() }.buttonStyle(.text)
            Menu {
                Button("Settings…") {
                    // A menu bar app isn't active, so its window would open behind the others.
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                }
                Divider()
                Button("Quit Pithead") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Settings and quit")
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }

    @ViewBuilder private var content: some View {
        if case .offline(let reason) = inbox.state {
            PanelMessage(title: "Can’t reach Mailpit", detail: "\(reason) Pithead keeps trying.") {
                Button("Try now", action: inbox.reconnect).buttonStyle(.text)
            }
        } else if !inbox.messages.isEmpty {
            messageList
        } else if inbox.state == .online {
            PanelMessage(title: "No messages", detail: "Mail sent to Mailpit shows up here.")
        } else {
            ProgressView().controlSize(.small).frame(height: 150)
        }
    }

    private var messageList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(inbox.messages) { message in
                    MessageRow(message: message, finding: inbox.findings[message.id], inbox: inbox)
                }
            }
            .padding(5)
        }
        // The menu bar window doesn't size itself around a scroll view.
        .frame(height: min(CGFloat(inbox.messages.count) * MessageRow.height + 10, 9 * MessageRow.height))
    }

    private var summary: String {
        if inbox.unread > 0 { return "\(inbox.unread) unread" }
        return inbox.messages.isEmpty ? "" : "All read"
    }

    private var status: String {
        switch inbox.state {
        case .connecting: "Connecting…"
        case .online: "Connected"
        case .offline: "Offline"
        }
    }
}

/// Says why there is no list.
private struct PanelMessage<Action: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var action: Action

    var body: some View {
        VStack(spacing: 5) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            action
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 36)
        .frame(maxWidth: .infinity)
    }
}

extension PanelMessage where Action == EmptyView {
    fileprivate init(title: String, detail: String) {
        self.init(title: title, detail: detail) {}
    }
}

private struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.accentColor)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == TextButtonStyle {
    fileprivate static var text: Self { Self() }
}
