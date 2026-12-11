import AppKit

/// Colors, metrics, and the Flare mark shared by every launcher view.
enum Theme {
    static let panelWidth: CGFloat = 720
    static let cornerRadius: CGFloat = 18
    static let headerHeight: CGFloat = 60
    static let sectionHeight: CGFloat = 30
    static let rowHeight: CGFloat = 42
    static let footerHeight: CGFloat = 42
    /// Left edge shared by the search glyph, section titles, row icons, and footer.
    static let gutter: CGFloat = 20
    static let iconSize: CGFloat = 24
    static let iconGap: CGFloat = 12

    static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light }
    }

    static func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// Text-safe accent: the light variant is deeper so matched letters stay readable on pale glass.
    static let accent = dynamic(light: rgb(0xC93A12), dark: rgb(0xFF9D57))
    static let surface = dynamic(light: rgb(0xFCFAFB, 0.74), dark: rgb(0x17121D, 0.74))
    static let rim = dynamic(light: rgb(0xFFFFFF, 0.70), dark: rgb(0xFFFFFF, 0.13))
    static let hairline = dynamic(light: rgb(0x1A1020, 0.10), dark: rgb(0xFFFFFF, 0.08))
    static let selection = dynamic(light: rgb(0x2A1830, 0.075), dark: rgb(0xFFFFFF, 0.095))
    static let footerFill = dynamic(light: rgb(0x2A1830, 0.025), dark: rgb(0x000000, 0.16))
    static let keycap = dynamic(light: rgb(0x2A1830, 0.075), dark: rgb(0xFFFFFF, 0.10))

    static let textPrimary = dynamic(light: rgb(0x1D1622), dark: rgb(0xF6F2F7))
    static let textSecondary = dynamic(light: rgb(0x1D1622, 0.64), dark: rgb(0xF6F2F7, 0.60))
    static let textTertiary = dynamic(light: rgb(0x1D1622, 0.54), dark: rgb(0xF6F2F7, 0.46))

    static let emberDeep = rgb(0xFF2453)
    static let ember = rgb(0xFF7430)
    static let emberPale = rgb(0xFFD58A)
}

/// The Flare mark: two flame tongues forming an "F". The small tongue is a scaled copy of
/// the large one, with an even gap carved between them.
enum FlareMark {
    static func path(in rect: CGRect, gap: CGFloat = 4.2) -> CGPath {
        let tongue = CGMutablePath()
        tongue.move(to: CGPoint(x: 24, y: 95))
        tongue.addCurve(to: CGPoint(x: 90, y: 5), control1: CGPoint(x: 6, y: 56), control2: CGPoint(x: 20, y: 8))
        tongue.addCurve(to: CGPoint(x: 57, y: 37), control1: CGPoint(x: 74, y: 14), control2: CGPoint(x: 62, y: 24))
        tongue.addCurve(to: CGPoint(x: 24, y: 95), control1: CGPoint(x: 51, y: 52), control2: CGPoint(x: 50, y: 76))
        tongue.closeSubpath()

        var place = CGAffineTransform(translationX: 34, y: 38).scaledBy(x: 0.56, y: 0.56)
        let small = tongue.copy(using: &place)!
        let moat = small.copy(strokingWithWidth: gap, lineCap: .round, lineJoin: .miter, miterLimit: 10)

        let mark = CGMutablePath()
        mark.addPath(tongue.subtracting(small).subtracting(moat))
        mark.addPath(small)

        // Artwork is authored y-down in a 100-unit box; AppKit draws y-up.
        let scale = min(rect.width, rect.height) / 100
        var fit = CGAffineTransform(translationX: rect.midX - 51 * scale, y: rect.midY + 50 * scale)
            .scaledBy(x: scale, y: -scale)
        return mark.copy(using: &fit)!
    }

    static func gradientImage(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(path(in: rect))
            ctx.clip()
            NSGradient(colorsAndLocations: (Theme.emberDeep, 0), (Theme.ember, 0.5), (Theme.emberPale, 1))?
                .draw(from: NSPoint(x: rect.width * 0.2, y: 0), to: NSPoint(x: rect.width * 0.85, y: rect.height), options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
            return true
        }
    }

    /// Single-color version that adopts the menu bar or `contentTintColor`.
    static func templateImage(size: CGFloat, gap: CGFloat = 6) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(path(in: rect, gap: gap))
            ctx.setFillColor(.black)
            ctx.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }
}
