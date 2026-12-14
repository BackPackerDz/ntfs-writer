// SPDX-License-Identifier: GPL-2.0-or-later
// Render the actual app view, without a drive or user files.
import SwiftUI
import AppKit

@main
struct Preview {
    @MainActor static func main() throws {
        guard CGSessionCopyCurrentDictionary() != nil, CGMainDisplayID() != 0 else {
            FileHandle.standardError.write(Data("Preview rendering requires an active macOS desktop.\n".utf8))
            exit(2)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.applicationIconImage = NSImage(contentsOfFile: ".build/AppIcon.iconset/icon_128x128@2x.png")
        let code = AppLanguage.current.code
        let expected = CommandLine.arguments[1]
        precondition(code == expected, "Unexpected language: \(code), expected \(expected)")
        let model = CopyModel()
        let count = 3
        if code == "fr" {
            precondition(localized("Drop files or folders here") == "Glisse tes fichiers ou dossiers ici")
            precondition(localized("\(count) items") == "3 éléments")
            precondition(Problem("Choose a drive first.").localizedDescription == "Sélectionne un disque.")
        } else {
            precondition(localized("Drop files or folders here") == "Drop files or folders here")
            precondition(localized("\(count) items") == "3 items")
            precondition(Problem("Choose a drive first.").localizedDescription == "Choose a drive first.")
        }
        model.folder = "My travel photos"
        model.updateLanguage()
        precondition(model.folder == "My travel photos")
        print("Localized UI, count, alert and user-defined folder passed (\(code)).")
        guard let output = CommandLine.arguments.dropFirst(2).first, output.hasSuffix(".png") else { return }
        let dark = CommandLine.arguments.contains("--dark")
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        app.appearance = appearance
        let controller = NSHostingController(rootView: CopyView(model: model)
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key))
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = appearance
        window.setContentSize(controller.view.fittingSize)
        window.displayIfNeeded()
        controller.view.layoutSubtreeIfNeeded()
        let view = controller.view
        let bounds = view.bounds
        let snap = view.bitmapImageRepForCachingDisplay(in: bounds)!
        view.cacheDisplay(in: bounds, to: snap)
        let shot = NSImage(size: bounds.size)
        shot.addRepresentation(snap)

        let paddingX: CGFloat = 94, paddingY: CGFloat = 44, bar: CGFloat = 0
        let width = bounds.width + paddingX * 2, height = bounds.height + paddingY * 2 + bar
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2),
            pixelsHigh: Int(height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = NSSize(width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let sky = NSColor(srgbRed: 0.67, green: 0.87, blue: 1, alpha: 1)
        let violet = NSColor(srgbRed: 0.48, green: 0.52, blue: 0.95, alpha: 1)
        NSGradient(starting: violet, ending: sky)!.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 28)
        let panel = NSBezierPath(roundedRect: NSRect(x: paddingX, y: paddingY, width: bounds.width,
            height: bounds.height + bar), xRadius: 19, yRadius: 19)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(srgbRed: 0.05, green: 0.10, blue: 0.34, alpha: 0.35)
        shadow.shadowBlurRadius = 52
        shadow.shadowOffset = NSSize(width: 0, height: -16)
        shadow.set()
        (dark ? NSColor(white: 0.105, alpha: 1) : NSColor(srgbRed: 0.965, green: 0.976, blue: 0.996, alpha: 1)).setFill()
        panel.fill()
        NSShadow().set()
        panel.addClip()
        shot.draw(in: NSRect(x: paddingX, y: paddingY, width: bounds.width, height: bounds.height))
        for (i, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: paddingX + 13 + CGFloat(i) * 19, y: height - paddingY - 22, width: 12, height: 12)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
    }
}
