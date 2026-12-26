import PitheadCore
import SwiftUI

struct PanelView: View {
    @ObservedObject var inbox: Inbox
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Mailpit").fontWeight(.semibold)
                if !inbox.isOffline { Text(summary).foregroundStyle(.secondary) }
                Spacer()
                if !inbox.isOffline, inbox.unread > 0 {
                    Button("Mark all read") { inbox.markAllRead() }.buttonStyle(LinkStyle())
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            Divider()
            content
            Divider()
            HStack(spacing: 6) {
                Text(status).foregroundStyle(inbox.isOffline ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                Spacer()
                Button("Open Mailpit") { inbox.open() }.buttonStyle(LinkStyle())
                Menu {
                    Button("Settings…") {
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
        .frame(width: 372)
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

    @ViewBuilder private var content: some View {
        if case .offline(let reason) = inbox.state {
            blank("Can’t reach Mailpit", reason + " Pithead keeps trying.") {
                Button("Try now") { inbox.reconnect() }.buttonStyle(LinkStyle())
            }
        } else if inbox.messages.isEmpty {
            if inbox.state == .online {
                blank("No messages", "Mail sent to Mailpit shows up here.") {}
            } else {
                ProgressView().controlSize(.small).frame(height: 150)
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(inbox.messages) { Row(message: $0, finding: inbox.findings[$0.id], inbox: inbox) }
                }
                .padding(5)
            }
            // The menu bar window doesn't size itself around a scroll view.
            .frame(height: min(CGFloat(inbox.messages.count) * Row.height + 10, 9 * Row.height))
        }
    }

    private func blank(_ title: String, _ detail: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 5) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            action()
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 36)
        .frame(maxWidth: .infinity)
    }
}

private struct Row: View {
    static let height: CGFloat = 52

    let message: Message
    let finding: Finding?
    let inbox: Inbox
    @State private var hovered = false
    @State private var copied = false

    var body: some View {
        HStack(spacing: 9) {
            Circle().fill(message.read ? .clear : Color.accentColor).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(message.sender).fontWeight(message.read ? .regular : .semibold)
                    if !message.inbox.isEmpty {
                        Text(message.inbox).font(.system(size: 11)).padding(.horizontal, 5)
                            .background(.primary.opacity(0.08), in: .rect(cornerRadius: 4))
                    }
                }
                Text(message.title).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Text(time).font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
                if let finding { copyButton(finding) }
            }
            .fixedSize()
        }
        .padding(.horizontal, 9)
        .frame(height: Self.height)
        .background(.primary.opacity(hovered ? 0.06 : 0), in: .rect(cornerRadius: 7))
        .contentShape(.rect)
        .onHover { hovered = $0 }
        .onTapGesture { inbox.open(message.id) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open") { inbox.open(message.id) }
    }

    private func copyButton(_ finding: Finding) -> some View {
        Button {
            inbox.copy(finding.value, from: message.id)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        } label: {
            Text(copied ? "Copied" : label(finding))
                .font(.system(size: 12, weight: .medium)).monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Color.accentColor, in: .rect(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .help("Copy \(finding.value)")
        .accessibilityLabel("Copy \(finding.value)")
    }

    private func label(_ finding: Finding) -> String {
        if case .code(let code) = finding { code } else { "Copy link" }
    }

    private var time: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(message.created) { return message.created.formatted(date: .omitted, time: .shortened) }
        if calendar.isDateInYesterday(message.created) { return "Yesterday" }
        if message.created > Date.now.addingTimeInterval(-6 * 86400) { return message.created.formatted(.dateTime.weekday()) }
        return message.created.formatted(.dateTime.month().day())
    }
}

private struct LinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.accentColor)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}
