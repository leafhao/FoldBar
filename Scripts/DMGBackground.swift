import AppKit

// Positions are in points, matching the Finder window in dmg-settings.py.
let size = NSSize(width: 560, height: 320)
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 560 * scale, pixelsHigh: 320 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let bounds = NSRect(origin: .zero, size: size)
    NSGradient(starting: .white, ending: NSColor(srgbRed: 0.89, green: 0.94, blue: 1, alpha: 1))!
        .draw(in: bounds, angle: 90)

    func centered(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
        let title = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        title.draw(at: NSPoint(x: (size.width - title.size().width) / 2, y: y))
    }
    centered("FoldBar", y: 247, font: .systemFont(ofSize: 30, weight: .bold),
             color: NSColor(srgbRed: 0.08, green: 0.16, blue: 0.32, alpha: 1))
    centered("将 FoldBar 拖入右侧的「应用程序」文件夹", y: 216, font: .systemFont(ofSize: 15),
             color: NSColor(srgbRed: 0.23, green: 0.32, blue: 0.46, alpha: 1))
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 251, y: 138))
    arrow.line(to: NSPoint(x: 309, y: 138))
    arrow.move(to: NSPoint(x: 294, y: 153))
    arrow.line(to: NSPoint(x: 309, y: 138))
    arrow.line(to: NSPoint(x: 294, y: 123))
    arrow.lineWidth = 5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(srgbRed: 0.11, green: 0.42, blue: 0.91, alpha: 1).setStroke()
    arrow.stroke()
    let file = scale == 1 ? "background.png" : "background@2x.png"
    let directory = URL(fileURLWithPath: CommandLine.arguments[1])
    try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(file))
}
