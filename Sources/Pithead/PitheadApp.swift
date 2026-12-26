import PitheadCore
import SwiftUI

@main
struct PitheadApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var inbox = Inbox.shared
    @AppStorage(Settings.Key.showCount) private var showCount = true

    var body: some Scene {
        MenuBarExtra {
            PanelView(inbox: inbox)
        } label: {
            Image(nsImage: inbox.isOffline ? .envelopeOffline : .envelope)
                .accessibilityLabel(inbox.isOffline ? "Pithead, offline" : "Pithead, \(inbox.unread) unread")
            if showCount, !inbox.isOffline, inbox.unread > 0 { Text(String(inbox.unread)) }
        }
        .menuBarExtraStyle(.window)

        SwiftUI.Settings { SettingsView(inbox: inbox) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) { Settings.registerDefaults() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.shared.start()
        Inbox.shared.start()
    }
}

extension NSImage {
    static let envelope = menuIcon(offline: false)
    static let envelopeOffline = menuIcon(offline: true)

    private static func menuIcon(offline: Bool) -> NSImage {
        let symbol = NSImage(systemSymbolName: "envelope", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))!
        let image = NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect, from: .zero, operation: .sourceOver, fraction: offline ? 0.5 : 1)
            guard offline else { return true }
            let slash = NSBezierPath()
            slash.move(to: NSPoint(x: rect.minX + 3, y: rect.minY + 1))
            slash.line(to: NSPoint(x: rect.maxX - 3, y: rect.maxY - 1))
            slash.lineCapStyle = .round
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            slash.lineWidth = 4
            slash.stroke()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            NSColor.black.withAlphaComponent(0.6).setStroke()
            slash.lineWidth = 1.4
            slash.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
