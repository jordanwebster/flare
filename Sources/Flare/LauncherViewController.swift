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
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let kindLabel = NSTextField(labelWithString: "")
    private let shortcutCaps = KeycapsView()
    private var isRunning = false

    var isSelected: Bool = false {
        didSet { needsDisplay = true }
    }

    /// While ⌘ is held, the kind label gives way to the row's ⌘-number shortcut.
    var showsShortcut: Bool = false {
        didSet {
            let visible = showsShortcut && !shortcutCaps.keys.isEmpty
            shortcutCaps.isHidden = !visible
            kindLabel.isHidden = visible
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupViews()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    private func setupViews() {
        iconView.imageScaling = .scaleProportionallyUpOrDown
        titleLabel.font = .systemFont(ofSize: 14, weight: .medium)
        detailLabel.font = .systemFont(ofSize: 12.5)
        detailLabel.textColor = Theme.textSecondary
        kindLabel.font = .systemFont(ofSize: 12)
        kindLabel.textColor = Theme.textTertiary

        titleLabel.lineBreakMode = .byTruncatingTail
        detailLabel.lineBreakMode = .byTruncatingMiddle
        for label in [titleLabel, detailLabel] {
            label.maximumNumberOfLines = 1
            label.cell?.usesSingleLineMode = true
        }
        // Long names win space over their location; the location truncates first.
        titleLabel.setContentCompressionResistancePriority(.init(740), for: .horizontal)
        detailLabel.setContentCompressionResistancePriority(.init(250), for: .horizontal)
        kindLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        for v in [iconView, titleLabel, detailLabel, kindLabel, shortcutCaps] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.gutter),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: Theme.iconSize),
            iconView.heightAnchor.constraint(equalToConstant: Theme.iconSize),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: Theme.iconGap),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            detailLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 8),
            detailLabel.firstBaselineAnchor.constraint(equalTo: titleLabel.firstBaselineAnchor),
            detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: kindLabel.leadingAnchor, constant: -16),

            kindLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.gutter),
            kindLabel.firstBaselineAnchor.constraint(equalTo: titleLabel.firstBaselineAnchor),

            shortcutCaps.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.gutter),
            shortcutCaps.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func draw(_ dirtyRect: NSRect) {
        if isSelected {
            Theme.selection.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 1), xRadius: 10, yRadius: 10).fill()
        }
        if isRunning {
            // Same cue as the Dock: a dot beneath the icon of an open app.
            Theme.textSecondary.setFill()
            let midX = Theme.gutter + Theme.iconSize / 2
            NSBezierPath(ovalIn: NSRect(x: midX - 1.5, y: 3.5, width: 3, height: 3)).fill()
        }
    }

    func configure(with result: SearchResult, rowIndex: Int, selected: Bool, showsLocation: Bool, showsKind: Bool, showsShortcut: Bool) {
        iconView.image = IconCache.shared.icon(for: result.item)
        isRunning = result.isRunning
        titleLabel.attributedStringValue = highlightedTitle(result.item.title, indices: result.matchedTitleIndices)
        detailLabel.stringValue = showsLocation ? detail(for: result.item) : ""

        if let badge = result.badgeText {
            kindLabel.stringValue = badge
            kindLabel.textColor = Theme.accent
        } else if !showsKind {
            kindLabel.stringValue = ""
        } else {
            kindLabel.textColor = Theme.textTertiary
            switch result.item.kind {
            case .app: kindLabel.stringValue = "App"
            case .directory: kindLabel.stringValue = "Folder"
            case .settingsPane: kindLabel.stringValue = "Settings"
            case .action: kindLabel.stringValue = "Action"
            }
        }

        shortcutCaps.keys = rowIndex < 9 ? ["⌘", "\(rowIndex + 1)"] : []
        self.showsShortcut = showsShortcut
        isSelected = selected
    }

    /// Only what the title and kind don't already say: where a folder lives, what an action does.
    private func detail(for item: SearchItem) -> String {
        switch item.kind {
        case .app, .settingsPane:
            return ""
        case .action:
            return item.subtitle
        case .directory:
            guard let path = item.path else { return "" }
            let parent = PathFormatting.abbreviateHome((path as NSString).deletingLastPathComponent)
            // "~" or "/" alone tells you nothing the name doesn't.
            return ["~", "/", "/Users"].contains(parent) ? "" : parent
        }
    }

    private func highlightedTitle(_ rawTitle: String, indices: [Int]) -> NSAttributedString {
        // File names may legally contain newlines; swap one-for-one so match indices stay valid.
        let chars = rawTitle.map { $0.isNewline ? " " : $0 }
        let title = NSMutableAttributedString()
        let matched = Set(indices)
        for (i, ch) in chars.enumerated() {
            let hit = matched.contains(i)
            title.append(NSAttributedString(string: String(ch), attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: hit ? .semibold : .medium),
                .foregroundColor: hit ? Theme.accent : Theme.textPrimary,
            ]))
        }
        return title
    }
}

/// Never takes keyboard focus, so typing, arrows, and Return keep working after a click.
@MainActor
final class ResultsTableView: NSTableView {
    override var acceptsFirstResponder: Bool { false }
}

// MARK: - Launcher View Controller

@MainActor
public final class LauncherViewController: NSViewController, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    public var onDismiss: (() -> Void)?

    private let indexController: IndexController
    private let executor: ActionExecutor

    private let effectView = NSVisualEffectView()
    private let glassView = GlassView()
    private let leadingIcon = NSImageView()
    private let searchField = FlareSearchField()
    private let scrollView = NSScrollView()
    private let tableView = ResultsTableView()
    private let emptyView = EmptyStateView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let hintStack = NSStackView()

    private enum Row {
        case section(title: String, detail: String)
        case result(Int)
    }

    /// Results in display order; `rows` interleaves them with section headers.
    private var results: [SearchResult] = []
    private var rows: [Row] = []
    private var selectedRow: Int = 0
    private var isPathMode = false
    private var isHome = true
    private var showsShortcuts = false
    private var toastResetWork: DispatchWorkItem?

    private let maxListHeight = Theme.sectionHeight * 2 + Theme.rowHeight * 9
    private let emptyHeight: CGFloat = 176
    private let listBottomInset: CGFloat = 8
    private let suggestionCount = 5
    private let resultLimit = 30

    public init(indexController: IndexController, executor: ActionExecutor) {
        self.indexController = indexController
        self.executor = executor
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    public override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: Theme.panelWidth, height: 420))
        root.wantsLayer = true
        self.view = root
        buildUI()
    }

    private func buildUI() {
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = Theme.cornerRadius
        effectView.layer?.masksToBounds = true

        leadingIcon.imageScaling = .scaleProportionallyUpOrDown

        let queryFont = NSFont.systemFont(ofSize: 20, weight: .regular)
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.font = queryFont
        searchField.textColor = Theme.textPrimary
        searchField.placeholderAttributedString = NSAttributedString(
            string: "Search apps, folders, and settings",
            attributes: [.font: queryFont, .foregroundColor: Theme.textTertiary]
        )
        searchField.delegate = self
        wireSearchFieldCallbacks()

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("result"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        // The automatic style insets rows, which breaks alignment with the search field
        // and adds height that clips the last row.
        tableView.style = .plain
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = .zero
        tableView.selectionHighlightStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(tableSingleClick)
        tableView.doubleAction = #selector(tableDoubleClick)

        scrollView.documentView = tableView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        emptyView.isHidden = true

        statusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = Theme.textTertiary
        statusLabel.lineBreakMode = .byTruncatingMiddle
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        hintStack.orientation = .horizontal
        hintStack.spacing = 18

        effectView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(effectView)
        for v in [glassView, leadingIcon, searchField, scrollView, emptyView, statusLabel, hintStack] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }

        NSLayoutConstraint.activate([
            effectView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            effectView.topAnchor.constraint(equalTo: view.topAnchor),
            effectView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            glassView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            glassView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            glassView.topAnchor.constraint(equalTo: effectView.topAnchor),
            glassView.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),

            leadingIcon.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: Theme.gutter),
            leadingIcon.centerYAnchor.constraint(equalTo: effectView.topAnchor, constant: Theme.headerHeight / 2),
            leadingIcon.widthAnchor.constraint(equalToConstant: Theme.iconSize),
            leadingIcon.heightAnchor.constraint(equalToConstant: Theme.iconSize),

            searchField.leadingAnchor.constraint(equalTo: leadingIcon.trailingAnchor, constant: Theme.iconGap),
            searchField.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -Theme.gutter),
            searchField.centerYAnchor.constraint(equalTo: leadingIcon.centerYAnchor),

            scrollView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: effectView.topAnchor, constant: Theme.headerHeight + 1),
            scrollView.bottomAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -Theme.footerHeight - listBottomInset),

            emptyView.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyView.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyView.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -80),

            statusLabel.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: Theme.gutter),
            statusLabel.centerYAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -Theme.footerHeight / 2),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: hintStack.leadingAnchor, constant: -16),

            hintStack.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -Theme.gutter + 2),
            hintStack.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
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
        showsShortcuts = false
        runSearch()
        view.window?.makeFirstResponder(searchField)
        (searchField.currentEditor() as? NSTextView)?.insertionPointColor = Theme.ember
    }

    public func preferredPanelHeight() -> CGFloat {
        var listHeight = results.isEmpty ? emptyHeight : 0
        for index in rows.indices {
            let next = listHeight + tableView(tableView, heightOfRow: index)
            if next > maxListHeight { break }
            listHeight = next
        }
        return Theme.headerHeight + 1 + listHeight + listBottomInset + Theme.footerHeight
    }

    /// Reveals row numbers while ⌘ is held.
    public override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        setShortcutsVisible(event.modifierFlags.contains(.command))
    }

    private func setShortcutsVisible(_ visible: Bool) {
        guard visible != showsShortcuts else { return }
        showsShortcuts = visible
        tableView.enumerateAvailableRowViews { rowView, _ in
            (rowView.view(atColumn: 0) as? ResultRowView)?.showsShortcut = visible
        }
    }

    public func refreshResultsIfVisible() {
        guard view.window?.isVisible == true else { return }
        runSearch()
    }

    // MARK: - Search

    private func runSearch() {
        let query = searchField.stringValue
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        isPathMode = trimmed == "~" || trimmed.hasPrefix("~/") || trimmed.hasPrefix("/")
        isHome = trimmed.isEmpty
        updateLeadingIcon()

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

        let found = SearchEngine.search(
            query: query,
            items: indexController.items,
            frecency: indexController.frecency,
            context: context,
            limit: resultLimit
        )

        buildRows(from: found, query: trimmed)

        selectedRow = results.isEmpty ? -1 : 0
        emptyView.isHidden = !results.isEmpty
        scrollView.isHidden = results.isEmpty
        if results.isEmpty { emptyView.configure(query: trimmed) }
        tableView.reloadData()
        if !rows.isEmpty { tableView.scrollRowToVisible(0) }
        updateFooter()

        if let panel = view.window as? LauncherPanel {
            panel.resizeKeepingTopEdge(height: preferredPanelHeight())
        }
    }

    private func buildRows(from found: [SearchResult], query: String) {
        guard !found.isEmpty else {
            results = []
            rows = []
            return
        }
        if !query.isEmpty {
            let title: String
            if isPathMode {
                let folder = query == "~" ? "~" : String(query[..<query.lastIndex(of: "/")!])
                title = "In \(folder.isEmpty ? "/" : folder)"
            } else {
                title = "Results"
            }
            results = found
            // The engine stops at the limit, so a full page means "at least this many".
            let count = found.count < resultLimit ? "\(found.count)" : "\(resultLimit)+"
            rows = [.section(title: title, detail: count)] + found.indices.map(Row.result)
            return
        }

        // Home: what you use most stays in ranked order, the rest is grouped by kind.
        // An appearance action that is already in effect would do nothing, so it isn't suggested.
        let useful = found.filter { $0.badgeText == nil }
        let rest = useful.dropFirst(suggestionCount)
        let groups: [(String, [SearchResult])] = [
            ("Suggestions", Array(useful.prefix(suggestionCount))),
            ("Open Apps", rest.filter { $0.item.kind == .app && $0.isRunning }),
            ("Apps", rest.filter { $0.item.kind == .app && !$0.isRunning }),
            ("Folders", rest.filter { $0.item.kind == .directory }),
            ("Settings & Actions", rest.filter { $0.item.kind == .settingsPane || $0.item.kind == .action }),
        ]
        results = []
        rows = []
        for (title, members) in groups where !members.isEmpty {
            rows.append(.section(title: title, detail: ""))
            for member in members {
                rows.append(.result(results.count))
                results.append(member)
            }
        }
    }

    private func updateLeadingIcon() {
        if isPathMode {
            leadingIcon.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Browsing folders")?
                .withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
            leadingIcon.contentTintColor = Theme.accent
        } else {
            leadingIcon.image = FlareMark.gradientImage(size: Theme.iconSize)
            leadingIcon.contentTintColor = nil
        }
    }

    private func updateFooter() {
        if toastResetWork == nil { statusLabel.stringValue = "" }

        var hints: [(String, [String])]
        if results.indices.contains(selectedRow) {
            let current = results[selectedRow]
            switch current.item.kind {
            case .directory:
                hints = [
                    ("Open", ["↵"]),
                    (indexController.config.terminal, ["⌘", "↵"]),
                    ("Editor", ["⌥", "↵"]),
                    ("Browse", ["⇥"]),
                    ("Copy Path", ["⌘", "C"]),
                ]
            case .app:
                hints = [(current.isRunning ? "Switch To" : "Open", ["↵"]), ("Show in Finder", ["⌘", "↵"])]
                if current.isRunning { hints.append(("Quit", ["⌘", "Q"])) }
            case .settingsPane:
                hints = [("Open Settings", ["↵"])]
            case .action:
                hints = [("Apply", ["↵"])]
            }
        } else {
            hints = [("Close", ["esc"])]
        }

        hintStack.setViews(
            hints.enumerated().map { ActionHintView(title: $1.0, keys: $1.1, primary: $0 == 0) },
            in: .trailing
        )
    }

    private func showToast(_ message: String) {
        toastResetWork?.cancel()
        statusLabel.stringValue = message
        let work = DispatchWorkItem { [weak self] in
            self?.toastResetWork = nil
            self?.updateFooter()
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
        // Reaching the first result also brings its section title back into view.
        tableView.scrollRowToVisible(selectedRow == 0 ? 0 : tableRow(forResult: selectedRow))
        updateFooter()
    }

    private func tableRow(forResult index: Int) -> Int {
        rows.firstIndex { if case .result(index) = $0 { true } else { false } } ?? -1
    }

    private func refreshSelectionVisuals(oldRow: Int, newRow: Int) {
        for index in [oldRow, newRow] {
            let row = tableRow(forResult: index)
            guard row >= 0 else { continue }
            let rowView = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? ResultRowView
            rowView?.isSelected = index == newRow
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
        rows.count
    }

    public func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if case .section = rows[row] { Theme.sectionHeight } else { Theme.rowHeight }
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .section(let title, let detail):
            let id = NSUserInterfaceItemIdentifier("FlareSection")
            let header = (tableView.makeView(withIdentifier: id, owner: nil) as? SectionHeaderView) ?? SectionHeaderView()
            header.identifier = id
            header.configure(title: title, detail: detail)
            return header
        case .result(let index):
            let id = NSUserInterfaceItemIdentifier("FlareRow")
            let rowView = (tableView.makeView(withIdentifier: id, owner: nil) as? ResultRowView) ?? ResultRowView()
            rowView.identifier = id
            rowView.configure(
                with: results[index],
                rowIndex: index,
                selected: index == selectedRow,
                showsLocation: !isPathMode,
                showsKind: !isPathMode && !(isHome && index >= suggestionCount),
                showsShortcut: showsShortcuts
            )
            return rowView
        }
    }

    private func clickedResult() -> Int? {
        guard rows.indices.contains(tableView.clickedRow),
              case .result(let index) = rows[tableView.clickedRow] else { return nil }
        return index
    }

    @objc private func tableSingleClick() {
        guard let clicked = clickedResult() else { return }
        let old = selectedRow
        selectedRow = clicked
        refreshSelectionVisuals(oldRow: old, newRow: selectedRow)
        updateFooter()
    }

    @objc private func tableDoubleClick() {
        guard let clicked = clickedResult() else { return }
        selectedRow = clicked
        commitSelection(mode: .primary)
    }
}
