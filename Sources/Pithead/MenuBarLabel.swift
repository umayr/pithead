import SwiftUI

/// The envelope in the menu bar, with the unread count.
struct MenuBarLabel: View {
    let inbox: Inbox
    @AppStorage(Preferences.Key.showsCount) private var showsCount = true

    var body: some View {
        Image(nsImage: inbox.isOffline ? .envelopeOffline : .envelope)
            .accessibilityLabel(inbox.isOffline ? "Pithead, offline" : "Pithead, \(inbox.unread) unread")
        if showsCount, !inbox.isOffline, inbox.unread > 0 {
            Text(inbox.unread, format: .number)
        }
    }
}

@MainActor
extension NSImage {
    fileprivate static let envelope = menuBarEnvelope { symbol, bounds in
        symbol.draw(in: bounds)
    }

    /// SF Symbols has no envelope with a slash, so this draws one.
    fileprivate static let envelopeOffline = menuBarEnvelope { symbol, bounds in
        symbol.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 0.5)
        let slash = NSBezierPath()
        slash.move(to: NSPoint(x: bounds.minX + 3, y: bounds.minY + 1))
        slash.line(to: NSPoint(x: bounds.maxX - 3, y: bounds.maxY - 1))
        slash.lineCapStyle = .round

        // Clear a gap around the slash, then draw it.
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        slash.lineWidth = 4
        slash.stroke()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSColor.black.withAlphaComponent(0.6).setStroke()
        slash.lineWidth = 1.4
        slash.stroke()
    }

    private static func menuBarEnvelope(draw: @escaping @Sendable (NSImage, NSRect) -> Void) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        guard
            let symbol = NSImage(systemSymbolName: "envelope", accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration)
        else { preconditionFailure("SF Symbols has had this symbol since macOS 11") }
        let image = NSImage(size: symbol.size, flipped: false) { bounds in
            draw(symbol, bounds)
            return true
        }
        image.isTemplate = true
        return image
    }
}
