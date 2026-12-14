// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: CommandLine.arguments[2])
let data = try Data(contentsOf: source) as NSData
try data.compressed(using: .lzfse).write(to: target.appendingPathComponent("Essai.lzfse"), options: .atomic)

func color(_ value: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: 1)
}
func panel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
           _ radius: CGFloat, _ top: Int, _ bottom: Int) {
    let path = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height),
                            xRadius: radius, yRadius: radius)
    NSGradient(starting: color(top), ending: color(bottom))!.draw(in: path, angle: -90)
}
for size in [16,32,128,256,512] {
    for factor in [1,2] {
        let pixels = size * factor
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let scale = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
        shadow.shadowBlurRadius = 20 * scale
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
        shadow.set()
        panel(95, 95, 834, 834, 190, 0x55bcff, 0x2039bb)
        panel(195, 251, 634, 198, 78, 0xf8fdff, 0x94b9ee)
        NSShadow().set()
        panel(225, 279, 574, 112, 54, 0x111a51, 0x374f92)
        panel(670, 314, 69, 38, 19, 0x8effe7, 0x23eabe)
        for x in [295,338,381,424] {
            panel(CGFloat(x), 303, 16, 60, 8, 0x526fb9, 0x8ca5db)
        }
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 512, y: 774))
        path.line(to: NSPoint(x: 512, y: 514))
        path.move(to: NSPoint(x: 367, y: 641))
        path.line(to: NSPoint(x: 512, y: 499))
        path.line(to: NSPoint(x: 657, y: 641))
        path.lineWidth = 91
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.white.setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (factor == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/AppIcon.iconset/" + name))
    }
}
