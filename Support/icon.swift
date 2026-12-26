// Draws the app icon: swift Support/icon.swift <folder.iconset>
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(pixels) / 1024
    NSAffineTransform(transform: AffineTransform(scale: scale)).concat()

    let plate = NSBezierPath(
        roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(
        starting: NSColor(red: 0.13, green: 0.31, blue: 0.38, alpha: 1),
        ending: NSColor(red: 0.24, green: 0.48, blue: 0.57, alpha: 1))!.draw(in: plate, angle: 90)

    NSColor.white.setStroke()
    let envelope = NSBezierPath(
        roundedRect: NSRect(x: 272, y: 332, width: 480, height: 360), xRadius: 52, yRadius: 52)
    envelope.move(to: NSPoint(x: 290, y: 650))
    envelope.line(to: NSPoint(x: 512, y: 478))
    envelope.line(to: NSPoint(x: 734, y: 650))
    envelope.lineWidth = 44
    envelope.lineJoinStyle = .round
    envelope.lineCapStyle = .round
    envelope.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: folder.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: folder.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
