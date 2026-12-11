import AppKit

@MainActor
public final class LauncherPanel: NSPanel {
    public var onResignKey: (() -> Void)?

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)) + 1)
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.isMovableByWindowBackground = false
        self.hidesOnDeactivate = false
        self.animationBehavior = .none
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    public override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    /// Centers horizontally on the screen currently containing the mouse pointer,
    /// anchored in the comfortable upper-third band.
    public func positionOnActiveScreen(height: CGFloat) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = screen?.visibleFrame else { return }

        let width = Theme.panelWidth
        let x = visibleFrame.origin.x + (visibleFrame.width - width) / 2.0
        // Anchor top edge at ~22% down from the top of the screen so growing/shrinking
        // results expand downward without the search bar jumping around!
        let topAnchor = visibleFrame.origin.y + visibleFrame.height * 0.78
        let y = max(visibleFrame.origin.y + 40, topAnchor - height)
        setFrame(NSRect(x: round(x), y: round(y), width: width, height: height), display: true)
    }

    /// Resizes panel height while keeping the top edge anchored in place.
    public func resizeKeepingTopEdge(height: CGFloat) {
        let current = frame
        let top = current.origin.y + current.height
        let newY = top - height
        setFrame(NSRect(x: current.origin.x, y: round(newY), width: current.width, height: height), display: true)
        invalidateShadow()
    }
}
