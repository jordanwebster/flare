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
                // Resolve links first (Safari is one), or the icon carries an alias arrow.
                image = NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: path).resolvingSymlinksInPath().path)
            } else {
                image = makeSymbolTile(symbol: "folder.fill", colors: (Theme.rgb(0x4FA3FF), Theme.rgb(0x1A6BEA)))
            }
        case .settingsPane, .action:
            image = makeSymbolTile(symbol: item.sfSymbol ?? "gear", colors: Self.tileColors(for: item))
        }

        image.size = NSSize(width: 28, height: 28)
        cache.setObject(image, forKey: key)
        return image
    }

    /// Tile hues follow the families people already know from System Settings.
    private static func tileColors(for item: SearchItem) -> (top: NSColor, bottom: NSColor) {
        switch item.systemAction {
        case .setLightMode: return (Theme.rgb(0xFFC65C), Theme.rgb(0xF08A1D))
        case .setDarkMode: return (Theme.rgb(0x7B74F2), Theme.rgb(0x473CC0))
        case .toggleAppearance: return (Theme.rgb(0x5B5663), Theme.rgb(0x2C2833))
        case nil: break
        }
        switch item.title {
        case "Wi-Fi", "Bluetooth", "Network", "VPN", "Displays", "Accessibility", "Privacy & Security",
             "AirDrop & Handoff", "Internet Accounts", "Language & Region", "Users & Groups", "Sharing":
            return (Theme.rgb(0x4FA3FF), Theme.rgb(0x1A6BEA))
        case "Sound", "Notifications", "Touch ID & Password":
            return (Theme.rgb(0xFF7187), Theme.rgb(0xE62E50))
        case "Focus", "Screen Time", "Apple Intelligence & Siri":
            return (Theme.rgb(0x8B7BF5), Theme.rgb(0x5642CF))
        case "Battery", "Time Machine":
            return (Theme.rgb(0x58D68A), Theme.rgb(0x1FA35A))
        case "Wallpaper":
            return (Theme.rgb(0x4CCBE6), Theme.rgb(0x1793BD))
        default:
            return (Theme.rgb(0x9C98A6), Theme.rgb(0x66626F))
        }
    }

    private func makeSymbolTile(symbol: String, colors: (top: NSColor, bottom: NSColor)) -> NSImage {
        NSImage(size: NSSize(width: 28, height: 28), flipped: false) { bounds in
            // Match the optical size of app icons, which carry their own margin.
            let tile = NSBezierPath(roundedRect: bounds.insetBy(dx: 2.5, dy: 2.5), xRadius: 5.8, yRadius: 5.8)
            NSGradient(starting: colors.bottom, ending: colors.top)?.draw(in: tile, angle: 90)

            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                .applying(.init(paletteColors: [.white]))
            if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let fit = min(1, 16.5 / max(glyph.size.width, glyph.size.height))
                let size = NSSize(width: glyph.size.width * fit, height: glyph.size.height * fit)
                glyph.draw(in: NSRect(
                    x: bounds.midX - size.width / 2,
                    y: bounds.midY - size.height / 2,
                    width: size.width,
                    height: size.height
                ))
            }
            return true
        }
    }
}
