// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

// The two file icons and their labels are live Finder items, positioned in dmg.py.
let width = 620, height = 364
func rgb(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func caption(_ text: String, _ center: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ hex: Int) {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                    .foregroundColor: rgb(hex)]
    let bounds = text.size(withAttributes: attributes)
    text.draw(at: NSPoint(x: (CGFloat(width) - bounds.width) / 2, y: center - bounds.height / 2),
              withAttributes: attributes)
}
for factor in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * factor, pixelsHigh: height * factor,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(factor), y: CGFloat(factor))
    NSGradient(starting: rgb(0xe5edff), ending: rgb(0xf9fbff))!
        .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)
    let card = NSBezierPath(roundedRect: NSRect(x: 30, y: 82, width: 560, height: 188), xRadius: 28, yRadius: 28)
    NSColor.white.withAlphaComponent(0.93).setFill()
    card.fill()
    rgb(0xd8e3fd).setStroke()
    card.stroke()
    caption("NTFS Writer", 318, 31, .bold, 0x132349)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 272, y: 190))
    arrow.line(to: NSPoint(x: 346, y: 190))
    arrow.move(to: NSPoint(x: 328, y: 208))
    arrow.line(to: NSPoint(x: 346, y: 190))
    arrow.line(to: NSPoint(x: 328, y: 172))
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 6
    rgb(0x315fed).setStroke()
    arrow.stroke()
    caption("Drag NTFS Writer to Applications", 53, 16, .semibold, 0x172c54)
    caption("Glisse NTFS Writer dans Applications", 30, 14, .medium, 0x405886)
    NSGraphicsContext.restoreGraphicsState()
    bitmap.size = NSSize(width: width, height: height)
    let suffix = factor == 1 ? "" : "@2x"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/Install\(suffix).png"))
}
