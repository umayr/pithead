import PitheadCore
import SwiftUI

struct MessageRow: View {
    static let height: CGFloat = 52

    let message: Message
    let finding: Finding?
    let inbox: Inbox
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            Circle()
                .fill(message.isRead ? .clear : Color.accentColor)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(message.sender).fontWeight(message.isRead ? .regular : .semibold)
                    if !message.inbox.isEmpty { inboxName }
                }
                Text(message.title).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Text(message.created.shortDescription())
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if let finding {
                    CopyButton(finding: finding) { inbox.copy(finding.value, from: message.id) }
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 9)
        .frame(height: Self.height)
        .background(.primary.opacity(isHovered ? 0.06 : 0), in: .rect(cornerRadius: 7))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture { inbox.open(message.id) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open") { inbox.open(message.id) }
    }

    private var inboxName: some View {
        Text(message.inbox)
            .font(.system(size: 11))
            .padding(.horizontal, 5)
            .background(.primary.opacity(0.08), in: .rect(cornerRadius: 4))
    }
}

/// Copies a code or link, and says so for a moment.
private struct CopyButton: View {
    let finding: Finding
    let copy: () -> Void
    @State private var copies = 0
    @State private var hasCopied = false

    var body: some View {
        Button {
            copy()
            copies += 1
        } label: {
            Text(hasCopied ? "Copied" : title)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.accentColor, in: .rect(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .help("Copy \(finding.value)")
        .accessibilityLabel("Copy \(finding.value)")
        .task(id: copies) {
            guard copies > 0 else { return }
            hasCopied = true
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { hasCopied = false }
        }
    }

    private var title: String {
        switch finding {
        case .code(let code): code
        case .link: "Copy link"
        }
    }
}

extension Date {
    /// The time for today, then "Yesterday", the weekday for the last week, and the date before that.
    func shortDescription(now: Date = .now, calendar: Calendar = .current) -> String {
        let days =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: self), to: calendar.startOfDay(for: now)
            ).day ?? 0
        return switch days {
        case 0: formatted(date: .omitted, time: .shortened)
        case 1: "Yesterday"
        case 2...6: formatted(.dateTime.weekday())
        default: formatted(.dateTime.month().day())
        }
    }
}
