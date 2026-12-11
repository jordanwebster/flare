import AppKit
import FlareCore

@MainActor
public final class IconCache {
    public static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 512
    }

    public func icon(for item: SearchItem) -> NSImage {
        let key = item.id as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let image: NSImage
        switch item.kind {
        case .app, .directory:
            if let path = item.path {
                image = NSWorkspace.shared.icon(forFile: path)
            } else {
                image = makeSymbolBadge(symbol: "folder.fill", tint: .systemBlue)
            }
        case .settingsPane:
            image = makeSymbolBadge(
                symbol: item.sfSymbol ?? "gear",
                tint: NSColor(calibratedRed: 0.42, green: 0.56, blue: 0.92, alpha: 1.0)
            )
        case .action:
            let tint: NSColor
            switch item.systemAction {
            case .setLightMode:
                tint = NSColor(calibratedRed: 0.96, green: 0.66, blue: 0.16, alpha: 1.0)
            case .setDarkMode:
                tint = NSColor(calibratedRed: 0.48, green: 0.44, blue: 0.94, alpha: 1.0)
            default:
                tint = .systemOrange
            }
            image = makeSymbolBadge(symbol: item.sfSymbol ?? "sparkles", tint: tint)
        }

        image.size = NSSize(width: 28, height: 28)
        cache.setObject(image, forKey: key)
        return image
    }

    private func makeSymbolBadge(symbol: String, tint: NSColor) -> NSImage {
        let size = NSSize(width: 28, height: 28)
        let img = NSImage(size: size)
        img.lockFocus()

        let rect = NSRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
        let bgPath = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        tint.withAlphaComponent(0.18).setFill()
        bgPath.fill()

        tint.withAlphaComponent(0.32).setStroke()
        bgPath.lineWidth = 0.75
        bgPath.stroke()

        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold)
        if let sym = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let tinted = NSImage(size: sym.size)
            tinted.lockFocus()
            tint.set()
            let symRect = NSRect(origin: .zero, size: sym.size)
            sym.draw(in: symRect)
            symRect.fill(using: .sourceAtop)
            tinted.unlockFocus()

            let drawRect = NSRect(
                x: (size.width - sym.size.width) / 2.0,
                y: (size.height - sym.size.height) / 2.0,
                width: sym.size.width,
                height: sym.size.height
            )
            tinted.draw(in: drawRect)
        }

        img.unlockFocus()
        return img
    }
}
