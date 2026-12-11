import AppKit

/// Tinted glass over the system blur: keeps text legible on any wallpaper, with a warm
/// light source at the top-left that the search divider catches like a burning fuse.
@MainActor
final class GlassView: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        NSBezierPath(roundedRect: bounds, xRadius: Theme.cornerRadius, yRadius: Theme.cornerRadius).addClip()
        Theme.surface.setFill()
        bounds.fill()

        NSGraphicsContext.saveGraphicsState()
        NSRect(x: 0, y: 0, width: bounds.width, height: 240).clip()
        NSGradient(colorsAndLocations:
            (Theme.ember.withAlphaComponent(dark ? 0.20 : 0.17), 0),
            (Theme.emberDeep.withAlphaComponent(dark ? 0.07 : 0.05), 0.45),
            (Theme.emberDeep.withAlphaComponent(0), 1)
        )?.draw(fromCenter: NSPoint(x: 32, y: 0), radius: 0, toCenter: NSPoint(x: 32, y: 0), radius: 240, options: [])
        NSGraphicsContext.restoreGraphicsState()

        Theme.footerFill.setFill()
        NSRect(x: 0, y: bounds.height - Theme.footerHeight, width: bounds.width, height: Theme.footerHeight).fill()

        Theme.hairline.setFill()
        NSRect(x: 0, y: bounds.height - Theme.footerHeight, width: bounds.width, height: 1).fill()
        let fuse = NSRect(x: 0, y: Theme.headerHeight, width: bounds.width, height: 1)
        fuse.fill()
        NSGradient(colorsAndLocations:
            (Theme.emberDeep.withAlphaComponent(0.55), 0),
            (Theme.ember.withAlphaComponent(0.95), 0.07),
            (Theme.ember.withAlphaComponent(0.25), 0.28),
            (Theme.ember.withAlphaComponent(0), 0.5)
        )?.draw(in: fuse, angle: 0)

        let rim = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: Theme.cornerRadius - 0.5,
            yRadius: Theme.cornerRadius - 0.5
        )
        rim.lineWidth = 1
        Theme.rim.setStroke()
        rim.stroke()
    }
}

/// A run of key glyphs, each in its own cap.
@MainActor
final class KeycapsView: NSView {
    private let capHeight: CGFloat = 20
    private let font = NSFont.systemFont(ofSize: 11.5, weight: .medium)

    var keys: [String] = [] {
        didSet { invalidateIntrinsicContentSize(); needsDisplay = true }
    }

    private func capWidth(_ key: String) -> CGFloat {
        max(capHeight, ceil((key as NSString).size(withAttributes: [.font: font]).width) + 10)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: keys.map(capWidth).reduce(0, +) + CGFloat(max(0, keys.count - 1)) * 3, height: capHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        var x: CGFloat = 0
        for key in keys {
            let cap = NSRect(x: x, y: (bounds.height - capHeight) / 2, width: capWidth(key), height: capHeight)
            Theme.keycap.setFill()
            NSBezierPath(roundedRect: cap, xRadius: 5.5, yRadius: 5.5).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.textSecondary]
            let size = (key as NSString).size(withAttributes: attrs)
            (key as NSString).draw(at: NSPoint(x: cap.midX - size.width / 2, y: cap.midY - size.height / 2), withAttributes: attrs)
            x = cap.maxX + 3
        }
    }
}

/// One footer action: label followed by its shortcut.
@MainActor
final class ActionHintView: NSStackView {
    convenience init(title: String, keys: [String], primary: Bool) {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12, weight: primary ? .semibold : .medium)
        label.textColor = primary ? Theme.textPrimary : Theme.textSecondary
        let caps = KeycapsView()
        caps.keys = keys
        self.init(views: [label, caps])
        orientation = .horizontal
        spacing = 7
    }
}

@MainActor
final class SectionHeaderView: NSView {
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        for label in [title, detail] {
            label.font = .systemFont(ofSize: 11.5, weight: .semibold)
            label.textColor = Theme.textTertiary
            label.lineBreakMode = .byTruncatingMiddle
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
        }
        detail.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        detail.setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.gutter),
            title.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            title.trailingAnchor.constraint(lessThanOrEqualTo: detail.leadingAnchor, constant: -12),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.gutter),
            detail.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func configure(title: String, detail: String) {
        self.title.stringValue = title
        self.detail.stringValue = detail
    }
}

@MainActor
final class EmptyStateView: NSStackView {
    private let headline = NSTextField(labelWithString: "")

    convenience init() {
        self.init(views: [])
        let mark = NSImageView(image: FlareMark.templateImage(size: 40, gap: 4.2))
        mark.contentTintColor = Theme.textTertiary.withAlphaComponent(0.28)
        headline.font = .systemFont(ofSize: 14, weight: .medium)
        headline.textColor = Theme.textPrimary
        headline.lineBreakMode = .byTruncatingTail
        let hint = NSTextField(labelWithString: "Type ~/ to browse folders by path")
        hint.font = .systemFont(ofSize: 12.5)
        hint.textColor = Theme.textSecondary
        orientation = .vertical
        spacing = 5
        for v in [mark, headline, hint] { addArrangedSubview(v) }
        setCustomSpacing(14, after: mark)
    }

    func configure(query: String) {
        headline.stringValue = "Nothing matches “\(query)”"
    }
}
