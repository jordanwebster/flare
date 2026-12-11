import AppKit
import Carbon
import FlareCore

// MARK: - Key-Handling Search Field

@MainActor
final class FlareSearchField: NSTextField {
    var onMoveSelection: ((Int) -> Void)?
    var onCommitPrimary: (() -> Void)?
    var onCommitSecondary: (() -> Void)?
    var onCommitEditor: (() -> Void)?
    var onTabComplete: (() -> Void)?
    var onEscape: (() -> Void)?
    var onCopyPath: (() -> Void)?
    var onQuitApp: (() -> Void)?
    var onQuickJump: ((Int) -> Void)?
    var onPopPathSegment: (() -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let keyCode = event.keyCode

        // Cmd+Enter -> Ghostty tab / Reveal in Finder
        if flags == .command && (keyCode == UInt16(kVK_Return) || keyCode == UInt16(kVK_ANSI_KeypadEnter)) {
            onCommitSecondary?()
            return true
        }
        // Opt+Enter -> Open in Editor
        if flags == .option && (keyCode == UInt16(kVK_Return) || keyCode == UInt16(kVK_ANSI_KeypadEnter)) {
            onCommitEditor?()
            return true
        }
        // Cmd+Q or Cmd+Backspace -> Quit running app
        if flags == .command && (keyCode == UInt16(kVK_ANSI_Q) || keyCode == UInt16(kVK_Delete)) {
            onQuitApp?()
            return true
        }
        // Cmd+C when no text is selected -> copy selected item path
        if flags == .command && keyCode == UInt16(kVK_ANSI_C) {
            if let editor = currentEditor(), editor.selectedRange.length > 0 {
                return super.performKeyEquivalent(with: event)
            }
            onCopyPath?()
            return true
        }
        // Cmd+1..Cmd+9 -> instant jump to row
        if flags == .command, let chars = event.charactersIgnoringModifiers, let digit = Int(chars), (1...9).contains(digit) {
            onQuickJump?(digit - 1)
            return true
        }
        // Emacs-style Ctrl+N/P/J/K navigation & Ctrl+U/W editing
        if flags == .control {
            switch keyCode {
            case UInt16(kVK_ANSI_N), UInt16(kVK_ANSI_J):
                onMoveSelection?(1)
                return true
            case UInt16(kVK_ANSI_P), UInt16(kVK_ANSI_K):
                onMoveSelection?(-1)
                return true
            case UInt16(kVK_ANSI_U):
                stringValue = ""
                delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: self))
                return true
            case UInt16(kVK_ANSI_W):
                deleteLastWord()
                return true
            default:
                break
            }
        }

        return super.performKeyEquivalent(with: event)
    }

    private func deleteLastWord() {
        var text = stringValue
        while text.last?.isWhitespace == true { text.removeLast() }
        while let last = text.last, !last.isWhitespace && last != "/" { text.removeLast() }
        stringValue = text
        if let editor = currentEditor() {
            editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        }
        delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: self))
    }
}

// MARK: - Result Row View

@MainActor
final class ResultRowView: NSView {
    private let highlightLayer = CALayer()
    private let iconView = NSImageView()
    private let runningDot = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let kindBadge = NSTextField(labelWithString: "")
    private let activePill = NSView()
    private let activeLabel = NSTextField(labelWithString: "")
    private let shortcutLabel = NSTextField(labelWithString: "")

    var isSelected: Bool = false {
        didSet { updateHighlight() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupViews()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    private func setupViews() {
        highlightLayer.cornerRadius = 9
        layer?.addSublayer(highlightLayer)

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        runningDot.wantsLayer = true
        runningDot.layer?.cornerRadius = 3
        runningDot.layer?.backgroundColor = NSColor(calibratedRed: 0.98, green: 0.65, blue: 0.20, alpha: 1.0).cgColor
        runningDot.translatesAutoresizingMaskIntoConstraints = false
        runningDot.isHidden = true
        addSubview(runningDot)

        titleLabel.font = .systemFont(ofSize: 14, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subtitleLabel)

        activePill.wantsLayer = true
        activePill.layer?.cornerRadius = 5
        activePill.layer?.backgroundColor = NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.16, alpha: 0.18).cgColor
        activePill.translatesAutoresizingMaskIntoConstraints = false
        activePill.isHidden = true
        addSubview(activePill)

        activeLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
        activeLabel.textColor = NSColor(calibratedRed: 0.96, green: 0.66, blue: 0.22, alpha: 1.0)
        activeLabel.translatesAutoresizingMaskIntoConstraints = false
        activePill.addSubview(activeLabel)

        kindBadge.font = .systemFont(ofSize: 11, weight: .regular)
        kindBadge.textColor = .tertiaryLabelColor
        kindBadge.alignment = .right
        kindBadge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(kindBadge)

        shortcutLabel.font = .monospacedSystemFont(ofSize: 10.5, weight: .medium)
        shortcutLabel.textColor = .tertiaryLabelColor
        shortcutLabel.alignment = .right
        shortcutLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(shortcutLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28),

            runningDot.widthAnchor.constraint(equalToConstant: 6),
            runningDot.heightAnchor.constraint(equalToConstant: 6),
            runningDot.trailingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 1),
            runningDot.bottomAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 1),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: activePill.leadingAnchor, constant: -8),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 1),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: kindBadge.leadingAnchor, constant: -10),

            shortcutLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            shortcutLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            shortcutLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 22),

            kindBadge.trailingAnchor.constraint(equalTo: shortcutLabel.leadingAnchor, constant: -8),
            kindBadge.centerYAnchor.constraint(equalTo: centerYAnchor),

            activePill.trailingAnchor.constraint(equalTo: kindBadge.leadingAnchor, constant: -8),
            activePill.centerYAnchor.constraint(equalTo: centerYAnchor),
            activeLabel.leadingAnchor.constraint(equalTo: activePill.leadingAnchor, constant: 6),
            activeLabel.trailingAnchor.constraint(equalTo: activePill.trailingAnchor, constant: -6),
            activeLabel.topAnchor.constraint(equalTo: activePill.topAnchor, constant: 2),
            activeLabel.bottomAnchor.constraint(equalTo: activePill.bottomAnchor, constant: -2),
        ])
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlightLayer.frame = bounds.insetBy(dx: 8, dy: 2)
        CATransaction.commit()
    }

    func configure(with result: SearchResult, rowIndex: Int, selected: Bool) {
        iconView.image = IconCache.shared.icon(for: result.item)
        runningDot.isHidden = !result.isRunning

        titleLabel.attributedStringValue = highlightedTitle(
            result.item.title,
            indices: result.matchedTitleIndices
        )
        subtitleLabel.stringValue = result.item.subtitle

        if let badge = result.badgeText {
            activeLabel.stringValue = badge
            activePill.isHidden = false
        } else {
            activePill.isHidden = true
        }

        switch result.item.kind {
        case .app: kindBadge.stringValue = "App"
        case .directory: kindBadge.stringValue = "Folder"
        case .settingsPane: kindBadge.stringValue = "Settings"
        case .action: kindBadge.stringValue = "Action"
        }

        shortcutLabel.stringValue = rowIndex < 9 ? "⌘\(rowIndex + 1)" : ""
        isSelected = selected
    }

    private func updateHighlight() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if isSelected {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            if isDark {
                highlightLayer.backgroundColor = NSColor.white.withAlphaComponent(0.11).cgColor
                highlightLayer.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
            } else {
                highlightLayer.backgroundColor = NSColor.black.withAlphaComponent(0.07).cgColor
                highlightLayer.borderColor = NSColor.black.withAlphaComponent(0.06).cgColor
            }
            highlightLayer.borderWidth = 0.5
        } else {
            highlightLayer.backgroundColor = NSColor.clear.cgColor
            highlightLayer.borderWidth = 0
        }
        CATransaction.commit()
    }

    private func highlightedTitle(_ title: String, indices: [Int]) -> NSAttributedString {
        let attr = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ]
        )
        guard !indices.isEmpty else { return attr }

        let accent = NSColor(calibratedRed: 0.98, green: 0.64, blue: 0.20, alpha: 1.0)
        let boldFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
        let chars = Array(title)

        // Map character indices safely to UTF-16 NSRanges.
        var utf16Offset = 0
        var offsets: [Int] = []
        offsets.reserveCapacity(chars.count)
        for ch in chars {
            offsets.append(utf16Offset)
            utf16Offset += String(ch).utf16.count
        }

        for idx in indices where idx >= 0 && idx < chars.count {
            let len = String(chars[idx]).utf16.count
            let range = NSRange(location: offsets[idx], length: len)
            attr.addAttributes([
                .foregroundColor: accent,
                .font: boldFont,
            ], range: range)
        }
        return attr
    }
}

// MARK: - Launcher View Controller

@MainActor
public final class LauncherViewController: NSViewController, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    public var onDismiss: (() -> Void)?

    private let indexController: IndexController
    private let executor: ActionExecutor

    private let effectView = NSVisualEffectView()
    private let leadingIcon = NSImageView()
    private let searchField = FlareSearchField()
    private let topDivider = NSView()
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "No matching apps, folders, or settings")
    private let bottomDivider = NSView()
    private let footerLeft = NSTextField(labelWithString: "")
    private let footerRight = NSTextField(labelWithString: "")

    private var results: [SearchResult] = []
    private var selectedRow: Int = 0
    private var toastResetWork: DispatchWorkItem?

    private let headerHeight: CGFloat = 58
    private let rowHeight: CGFloat = 46
    private let footerHeight: CGFloat = 32
    private let maxVisibleRows: Int = 9

    public init(indexController: IndexController, executor: ActionExecutor) {
        self.indexController = indexController
        self.executor = executor
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 680, height: 420))
        root.wantsLayer = true
        self.view = root
        buildUI()
    }

    private func buildUI() {
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 15
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 1
        effectView.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        effectView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(effectView)

        // Search icon
        leadingIcon.translatesAutoresizingMaskIntoConstraints = false
        leadingIcon.imageScaling = .scaleProportionallyUpOrDown
        updateLeadingIcon(isPathMode: false)
        effectView.addSubview(leadingIcon)

        // Search field
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.font = .systemFont(ofSize: 21, weight: .regular)
        searchField.textColor = .labelColor
        searchField.placeholderAttributedString = NSAttributedString(
            string: "Jump to apps, folders, or settings…",
            attributes: [
                .font: NSFont.systemFont(ofSize: 21, weight: .regular),
                .foregroundColor: NSColor.placeholderTextColor,
            ]
        )
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(searchField)

        wireSearchFieldCallbacks()

        // Dividers
        for div in [topDivider, bottomDivider] {
            div.wantsLayer = true
            div.layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.22).cgColor
            div.translatesAutoresizingMaskIntoConstraints = false
            effectView.addSubview(div)
        }

        // TableView inside ScrollView
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("result"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = .zero
        tableView.selectionHighlightStyle = .none
        tableView.rowHeight = rowHeight
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(tableSingleClick)
        tableView.doubleAction = #selector(tableDoubleClick)

        scrollView.documentView = tableView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(scrollView)

        emptyLabel.font = .systemFont(ofSize: 13.5, weight: .regular)
        emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(emptyLabel)

        // Footer
        footerLeft.font = .systemFont(ofSize: 11.5, weight: .regular)
        footerLeft.textColor = .tertiaryLabelColor
        footerLeft.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(footerLeft)

        footerRight.font = .systemFont(ofSize: 11.5, weight: .medium)
        footerRight.textColor = .secondaryLabelColor
        footerRight.alignment = .right
        footerRight.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(footerRight)

        NSLayoutConstraint.activate([
            effectView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            effectView.topAnchor.constraint(equalTo: view.topAnchor),
            effectView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            leadingIcon.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 18),
            leadingIcon.centerYAnchor.constraint(equalTo: effectView.topAnchor, constant: headerHeight / 2.0),
            leadingIcon.widthAnchor.constraint(equalToConstant: 20),
            leadingIcon.heightAnchor.constraint(equalToConstant: 20),

            searchField.leadingAnchor.constraint(equalTo: leadingIcon.trailingAnchor, constant: 12),
            searchField.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -18),
            searchField.centerYAnchor.constraint(equalTo: leadingIcon.centerYAnchor),

            topDivider.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            topDivider.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            topDivider.topAnchor.constraint(equalTo: effectView.topAnchor, constant: headerHeight),
            topDivider.heightAnchor.constraint(equalToConstant: 1),

            bottomDivider.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            bottomDivider.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            bottomDivider.bottomAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -footerHeight),
            bottomDivider.heightAnchor.constraint(equalToConstant: 1),

            scrollView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topDivider.bottomAnchor, constant: 4),
            scrollView.bottomAnchor.constraint(equalTo: bottomDivider.topAnchor, constant: -4),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),

            footerLeft.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 16),
            footerLeft.centerYAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -footerHeight / 2.0),

            footerRight.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -16),
            footerRight.centerYAnchor.constraint(equalTo: footerLeft.centerYAnchor),
        ])
    }

    private func wireSearchFieldCallbacks() {
        searchField.onMoveSelection = { [weak self] delta in
            self?.moveSelection(by: delta)
        }
        searchField.onCommitPrimary = { [weak self] in
            self?.commitSelection(mode: .primary)
        }
        searchField.onCommitSecondary = { [weak self] in
            self?.commitSelection(mode: .secondary)
        }
        searchField.onCommitEditor = { [weak self] in
            self?.commitSelection(mode: .editor)
        }
        searchField.onTabComplete = { [weak self] in
            self?.drillIntoSelectedDirectory()
        }
        searchField.onEscape = { [weak self] in
            self?.onDismiss?()
        }
        searchField.onCopyPath = { [weak self] in
            self?.copySelectedPath()
        }
        searchField.onQuitApp = { [weak self] in
            self?.quitSelectedApp()
        }
        searchField.onQuickJump = { [weak self] idx in
            guard let self, idx >= 0, idx < self.results.count else { return }
            self.selectedRow = idx
            self.commitSelection(mode: .primary)
        }
    }

    // MARK: - Lifecycle

    public func prepareForShow() {
        searchField.stringValue = ""
        selectedRow = 0
        runSearch()
        view.window?.makeFirstResponder(searchField)
    }

    public func preferredPanelHeight() -> CGFloat {
        let visibleCount = max(1, min(results.count, maxVisibleRows))
        return headerHeight + 1 + 8 + (CGFloat(visibleCount) * rowHeight) + 1 + footerHeight
    }

    public func refreshResultsIfVisible() {
        guard view.window?.isVisible == true else { return }
        runSearch()
    }

    // MARK: - Search

    private func runSearch() {
        let query = searchField.stringValue
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPathMode = trimmed == "~" || trimmed.hasPrefix("~/") || trimmed.hasPrefix("/")
        updateLeadingIcon(isPathMode: isPathMode)

        let running = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .compactMap { $0.bundleIdentifier }
        )

        let context = SearchContext(
            runningBundleIDs: running,
            isDarkMode: executor.isDarkModeActive(),
            zoxideBoostEnabled: indexController.config.zoxideBoost
        )

        results = SearchEngine.search(
            query: query,
            items: indexController.items,
            frecency: indexController.frecency,
            context: context,
            limit: 30
        )

        selectedRow = results.isEmpty ? -1 : 0
        emptyLabel.isHidden = !results.isEmpty
        tableView.reloadData()
        if selectedRow >= 0 {
            tableView.scrollRowToVisible(selectedRow)
        }
        updateFooter(isPathMode: isPathMode)

        if let panel = view.window as? LauncherPanel {
            panel.resizeKeepingTopEdge(height: preferredPanelHeight())
        }
    }

    private func updateLeadingIcon(isPathMode: Bool) {
        let name = isPathMode ? "folder.fill" : "flame.fill"
        let tint = isPathMode
            ? NSColor.systemBlue
            : NSColor(calibratedRed: 0.98, green: 0.58, blue: 0.16, alpha: 1.0)
        let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        if let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) {
            leadingIcon.image = sym
            leadingIcon.contentTintColor = tint
        }
    }

    private func updateFooter(isPathMode: Bool) {
        if toastResetWork == nil {
            if isPathMode {
                footerLeft.stringValue = "Path mode · \(results.count) folder\(results.count == 1 ? "" : "s")"
            } else if searchField.stringValue.isEmpty {
                footerLeft.stringValue = "Quick jump"
            } else {
                footerLeft.stringValue = "\(results.count) result\(results.count == 1 ? "" : "s")"
            }
        }

        guard selectedRow >= 0, selectedRow < results.count else {
            footerRight.stringValue = "⎋ Close"
            return
        }

        let current = results[selectedRow]
        switch current.item.kind {
        case .directory:
            footerRight.stringValue = "↵ Finder   ⌘↵ \(indexController.config.terminal)   ⇥ Browse   ⌘C Copy"
        case .app:
            if current.isRunning {
                footerRight.stringValue = "↵ Focus   ⌘↵ Reveal   ⌘Q Quit"
            } else {
                footerRight.stringValue = "↵ Open   ⌘↵ Reveal"
            }
        case .settingsPane:
            footerRight.stringValue = "↵ Open Settings"
        case .action:
            footerRight.stringValue = "↵ Apply"
        }
    }

    private func showToast(_ message: String) {
        toastResetWork?.cancel()
        footerLeft.stringValue = message
        let work = DispatchWorkItem { [weak self] in
            self?.toastResetWork = nil
            self?.updateFooter(isPathMode: false)
        }
        toastResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    // MARK: - Selection & Actions

    private enum CommitMode {
        case primary
        case secondary
        case editor
    }

    private func moveSelection(by delta: Int) {
        guard !results.isEmpty else { return }
        let old = selectedRow
        selectedRow = (selectedRow + delta + results.count) % results.count
        refreshSelectionVisuals(oldRow: old, newRow: selectedRow)
        tableView.scrollRowToVisible(selectedRow)
        let trimmed = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        updateFooter(isPathMode: trimmed == "~" || trimmed.hasPrefix("~/") || trimmed.hasPrefix("/"))
    }

    private func refreshSelectionVisuals(oldRow: Int, newRow: Int) {
        if oldRow >= 0, let rowView = tableView.view(atColumn: 0, row: oldRow, makeIfNecessary: false) as? ResultRowView {
            rowView.isSelected = false
        }
        if newRow >= 0, let rowView = tableView.view(atColumn: 0, row: newRow, makeIfNecessary: false) as? ResultRowView {
            rowView.isSelected = true
        }
    }

    private func commitSelection(mode: CommitMode) {
        guard selectedRow >= 0, selectedRow < results.count else { return }
        let item = results[selectedRow].item
        indexController.frecency.recordVisit(itemID: item.id)
        onDismiss?()

        switch mode {
        case .primary:
            executor.executePrimary(item: item, config: indexController.config)
        case .secondary:
            executor.executeSecondary(item: item, config: indexController.config)
        case .editor:
            executor.executeEditor(item: item, config: indexController.config)
        }
    }

    private func drillIntoSelectedDirectory() {
        guard selectedRow >= 0, selectedRow < results.count else { return }
        let item = results[selectedRow].item
        guard item.kind == .directory, let path = item.path else { return }
        let abbrev = PathFormatting.abbreviateHome(path)
        let next = abbrev.hasSuffix("/") ? abbrev : abbrev + "/"
        searchField.stringValue = next
        if let editor = searchField.currentEditor() {
            editor.selectedRange = NSRange(location: (next as NSString).length, length: 0)
        }
        runSearch()
    }

    private func popPathSegmentIfApplicable() -> Bool {
        let text = searchField.stringValue
        guard (text.hasPrefix("~/") || text.hasPrefix("/")), text.hasSuffix("/"), text.count > 2 else {
            return false
        }
        let withoutTrailing = String(text.dropLast())
        if let lastSlash = withoutTrailing.lastIndex(of: "/") {
            let parent = String(withoutTrailing[...lastSlash])
            searchField.stringValue = parent
            if let editor = searchField.currentEditor() {
                editor.selectedRange = NSRange(location: (parent as NSString).length, length: 0)
            }
            runSearch()
            return true
        }
        return false
    }

    private func copySelectedPath() {
        guard selectedRow >= 0, selectedRow < results.count else { return }
        let item = results[selectedRow].item
        executor.copyPath(item: item)
        showToast("Copied \(item.subtitle)")
    }

    private func quitSelectedApp() {
        guard selectedRow >= 0, selectedRow < results.count else { return }
        let current = results[selectedRow]
        guard current.item.kind == .app, current.isRunning else { return }
        executor.quitApp(item: current.item)
        showToast("Quitting \(current.item.title)…")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.runSearch()
        }
    }

    // MARK: - NSTextFieldDelegate

    public func controlTextDidChange(_ obj: Notification) {
        runSearch()
    }

    public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
            return true
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
            return true
        case #selector(NSResponder.insertNewline(_:)):
            let flags = NSApp.currentEvent?.modifierFlags.intersection(.deviceIndependentFlagsMask) ?? []
            if flags.contains(.command) {
                commitSelection(mode: .secondary)
            } else if flags.contains(.option) {
                commitSelection(mode: .editor)
            } else {
                commitSelection(mode: .primary)
            }
            return true
        case #selector(NSResponder.insertTab(_:)):
            drillIntoSelectedDirectory()
            return true
        case #selector(NSResponder.moveRight(_:)):
            // Right arrow at end of input drills into highlighted directory.
            if textView.selectedRange().location == (searchField.stringValue as NSString).length,
               selectedRow >= 0, selectedRow < results.count,
               results[selectedRow].item.kind == .directory {
                drillIntoSelectedDirectory()
                return true
            }
            return false
        case #selector(NSResponder.deleteBackward(_:)):
            if textView.selectedRange().length == 0,
               textView.selectedRange().location == (searchField.stringValue as NSString).length,
               popPathSegmentIfApplicable() {
                return true
            }
            return false
        case #selector(NSResponder.cancelOperation(_:)):
            onDismiss?()
            return true
        default:
            return false
        }
    }

    // MARK: - NSTableViewDataSource & Delegate

    public func numberOfRows(in tableView: NSTableView) -> Int {
        results.count
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("FlareRow")
        let rowView = (tableView.makeView(withIdentifier: id, owner: nil) as? ResultRowView)
            ?? ResultRowView(frame: NSRect(x: 0, y: 0, width: 680, height: rowHeight))
        rowView.identifier = id
        rowView.configure(with: results[row], rowIndex: row, selected: row == selectedRow)
        return rowView
    }

    @objc private func tableSingleClick() {
        let clicked = tableView.clickedRow
        guard clicked >= 0, clicked < results.count else { return }
        let old = selectedRow
        selectedRow = clicked
        refreshSelectionVisuals(oldRow: old, newRow: selectedRow)
        updateFooter(isPathMode: false)
    }

    @objc private func tableDoubleClick() {
        let clicked = tableView.clickedRow
        guard clicked >= 0, clicked < results.count else { return }
        selectedRow = clicked
        commitSelection(mode: .primary)
    }
}
