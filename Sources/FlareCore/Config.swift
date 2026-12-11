import Foundation

public struct FolderRoot: Equatable, Sendable {
    public let path: String
    public let maxDepth: Int

    public init(path: String, maxDepth: Int) {
        self.path = path
        self.maxDepth = maxDepth
    }
}

public struct AppHotkey: Equatable, Sendable {
    public let shortcut: String
    public let app: String
    public let toggle: Bool

    public init(shortcut: String, app: String, toggle: Bool = true) {
        self.shortcut = shortcut
        self.app = app
        self.toggle = toggle
    }
}

public struct FlareConfig: Equatable, Sendable {
    public var launcherHotkey: String
    public var terminal: String
    public var editor: String
    public var zoxideBoost: Bool
    public var showMenuBarIcon: Bool
    public var pinnedFolders: [String]
    public var folderRoots: [FolderRoot]
    public var ignoreNames: Set<String>
    public var ignorePaths: [String]
    public var appHotkeys: [AppHotkey]

    public static let configDirectoryURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/flare", isDirectory: true)
    }()

    public static let configFileURL: URL = {
        configDirectoryURL.appendingPathComponent("config.toml", isDirectory: false)
    }()

    public static let stateDirectoryURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/state/flare", isDirectory: true)
    }()

    public static func `default`(home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> FlareConfig {
        FlareConfig(
            launcherHotkey: "cmd+space",
            terminal: "Ghostty",
            editor: "Visual Studio Code",
            zoxideBoost: true,
            showMenuBarIcon: true,
            pinnedFolders: [
                home,
                "\(home)/Desktop",
                "\(home)/Documents",
                "\(home)/Downloads",
                "/Applications",
                "\(home)/Pictures",
                "\(home)/Movies",
                "\(home)/source",
                "\(home)/.wt/trees",
            ],
            folderRoots: [
                FolderRoot(path: home, maxDepth: 2),
                FolderRoot(path: "\(home)/source", maxDepth: 3),
                FolderRoot(path: "\(home)/.wt/trees", maxDepth: 2),
            ],
            ignoreNames: [
                "buck-out", "target", "node_modules", ".git", ".hg", ".svn",
                "__pycache__", ".venv", "venv", ".tox", "dist", ".next", ".nuxt",
                ".turbo", ".cache", ".cargo", ".rustup", ".claude", ".codex",
                ".gemini", ".agents", ".npm", ".bun", ".nvm", ".yarn", ".gradle",
                ".m2", ".android", ".docker", ".dotnet", ".nuget", ".cocoapods",
                ".swiftpm", ".elan", ".gem", ".hex", ".mix", ".composer",
                ".homebrew", ".terraform.d", ".vscode", ".vscode-shared", ".expo",
                ".local", ".Trash", "Library", "DerivedData", ".build", ".swiftpm",
                ".idea", ".worktrees", ".handoff", "Pods", "xcuserdata",
            ],
            ignorePaths: [
                "\(home)/.gemini",
                "\(home)/.claude",
                "\(home)/.codex",
                "\(home)/.cache",
                "\(home)/.cargo",
                "\(home)/.rustup",
                "\(home)/Library",
            ],
            appHotkeys: [
                AppHotkey(shortcut: "hyper+a", app: "Amux", toggle: true),
                AppHotkey(shortcut: "hyper+s", app: "Ghostty", toggle: true),
                AppHotkey(shortcut: "hyper+f", app: "Google Chrome", toggle: true),
            ]
        )
    }

    public static let defaultTOML: String = """
    # Flare configuration (~/.config/flare/config.toml)
    # Changes reload automatically on save.

    launcher_hotkey = "cmd+space"
    terminal = "Ghostty"
    editor = "Visual Studio Code"
    zoxide_boost = true
    show_menu_bar_icon = true

    [folders]
    # Always-indexed core folders (guaranteed top-level visibility)
    pinned = [
      "~",
      "~/Desktop",
      "~/Documents",
      "~/Downloads",
      "/Applications",
      "~/Pictures",
      "~/Movies",
      "~/source",
      "~/.wt/trees",
    ]

    # Walked roots with optional ":depth" suffix (default depth = 3)
    roots = [
      "~:2",
      "~/source:3",
      "~/.wt/trees:2",
    ]

    # Directory names skipped during scanning and zoxide import
    ignore = [
      "buck-out", "target", "node_modules", ".git", ".hg", ".svn",
      "__pycache__", ".venv", "venv", "dist", ".next", ".turbo",
      ".cache", ".cargo", ".rustup", ".claude", ".codex", ".gemini",
      ".agents", ".npm", ".bun", ".nvm", ".yarn", ".gradle", ".m2",
      ".android", ".docker", ".dotnet", ".nuget", ".cocoapods",
      ".swiftpm", ".local", ".Trash", "Library", "DerivedData",
      ".build", ".idea", ".worktrees", ".handoff", "Pods",
    ]

    [hotkeys]
    # Pressing a hotkey focuses/launches the app; pressing it again while focused hides it.
    # Use { app = "Name", toggle = false } to disable hide-on-second-press.
    "hyper+a" = "Amux"
    "hyper+s" = "Ghostty"
    # "hyper+d" = ""
    "hyper+f" = "Google Chrome"
    """

    public static func ensureDefaultExists(at url: URL = configFileURL) {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) { return }
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? defaultTOML.write(to: url, atomically: true, encoding: .utf8)
    }

    public static func load(
        from url: URL = configFileURL,
        home: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> FlareConfig {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return .default(home: home)
        }
        return parse(toml: text, home: home)
    }

    public static func expandPath(_ raw: String, home: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let expanded: String
        if trimmed == "~" {
            expanded = home
        } else if trimmed.hasPrefix("~/") {
            expanded = home + String(trimmed.dropFirst())
        } else {
            expanded = trimmed
        }
        if expanded == "/" { return "/" }
        return expanded.hasSuffix("/") ? String(expanded.dropLast()) : expanded
    }

    /// Minimal, forgiving TOML parser tailored to Flare's config structure.
    public static func parse(
        toml: String,
        home: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> FlareConfig {
        var config = FlareConfig.default(home: home)
        var parsedHotkeys: [AppHotkey] = []
        var sawHotkeysSection = false
        var section = ""

        // Join multi-line arrays cleanly before parsing key = value lines.
        let logicalLines = joinMultilineStatements(toml)

        for line in logicalLines {
            let trimmed = stripComment(line).trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }

            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                section = String(trimmed.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if section == "hotkeys" {
                    sawHotkeysSection = true
                }
                continue
            }

            guard let eqIdx = findAssignmentEquals(trimmed) else { continue }
            let rawKey = String(trimmed[..<eqIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let key = unquote(rawKey)
            let rawValue = String(trimmed[trimmed.index(after: eqIdx)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)

            switch section {
            case "":
                switch key {
                case "launcher_hotkey":
                    let v = unquote(rawValue)
                    if !v.isEmpty { config.launcherHotkey = v }
                case "terminal":
                    let v = unquote(rawValue)
                    if !v.isEmpty { config.terminal = v }
                case "editor":
                    let v = unquote(rawValue)
                    if !v.isEmpty { config.editor = v }
                case "zoxide_boost":
                    if let b = parseBool(rawValue) { config.zoxideBoost = b }
                case "show_menu_bar_icon":
                    if let b = parseBool(rawValue) { config.showMenuBarIcon = b }
                default:
                    break
                }

            case "folders":
                switch key {
                case "pinned":
                    let items = parseStringArray(rawValue).map { expandPath($0, home: home) }
                    config.pinnedFolders = items
                case "roots":
                    let items = parseStringArray(rawValue)
                    config.folderRoots = items.compactMap { parseRootSpec($0, home: home) }
                case "ignore":
                    let items = parseStringArray(rawValue)
                    config.ignoreNames = Set(items)
                case "ignore_paths":
                    let items = parseStringArray(rawValue).map { expandPath($0, home: home) }
                    config.ignorePaths = items
                default:
                    break
                }

            case "hotkeys":
                if rawValue.hasPrefix("{") && rawValue.hasSuffix("}") {
                    let fields = parseInlineTable(rawValue)
                    if let app = fields["app"], !app.isEmpty {
                        let toggle = fields["toggle"].flatMap(parseBool) ?? true
                        parsedHotkeys.append(AppHotkey(shortcut: key.lowercased(), app: app, toggle: toggle))
                    }
                } else {
                    let app = unquote(rawValue)
                    if !app.isEmpty {
                        parsedHotkeys.append(AppHotkey(shortcut: key.lowercased(), app: app, toggle: true))
                    }
                }

            default:
                break
            }
        }

        if sawHotkeysSection {
            config.appHotkeys = parsedHotkeys
        }
        return config
    }

    // MARK: - TOML Helpers

    private static func joinMultilineStatements(_ input: String) -> [String] {
        var result: [String] = []
        var buffer = ""
        var bracketDepth = 0

        for rawLine in input.components(separatedBy: .newlines) {
            let clean = stripComment(rawLine)
            if bracketDepth > 0 {
                buffer += " " + clean
            } else {
                buffer = clean
            }

            var inQuote = false
            var escaped = false
            for ch in clean {
                if escaped { escaped = false; continue }
                if ch == "\\" && inQuote { escaped = true; continue }
                if ch == "\"" { inQuote.toggle(); continue }
                if !inQuote {
                    if ch == "[" { bracketDepth += 1 }
                    else if ch == "]" { bracketDepth = max(0, bracketDepth - 1) }
                }
            }

            if bracketDepth == 0 {
                result.append(buffer)
                buffer = ""
            }
        }
        if !buffer.isEmpty {
            result.append(buffer)
        }
        return result
    }

    private static func stripComment(_ line: String) -> String {
        var inQuote = false
        var escaped = false
        for idx in line.indices {
            let ch = line[idx]
            if escaped { escaped = false; continue }
            if ch == "\\" && inQuote { escaped = true; continue }
            if ch == "\"" { inQuote.toggle(); continue }
            if ch == "#" && !inQuote {
                return String(line[..<idx])
            }
        }
        return line
    }

    private static func findAssignmentEquals(_ line: String) -> String.Index? {
        var inQuote = false
        var escaped = false
        for idx in line.indices {
            let ch = line[idx]
            if escaped { escaped = false; continue }
            if ch == "\\" && inQuote { escaped = true; continue }
            if ch == "\"" { inQuote.toggle(); continue }
            if ch == "=" && !inQuote { return idx }
        }
        return nil
    }

    private static func unquote(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") {
            let inner = String(trimmed.dropFirst().dropLast())
            return inner
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if trimmed.count >= 2 && trimmed.hasPrefix("'") && trimmed.hasSuffix("'") {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }

    private static func parseBool(_ value: String) -> Bool? {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }

    private static func parseStringArray(_ value: String) -> [String] {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("[") && trimmed.hasSuffix("]") else { return [] }
        let inner = String(trimmed.dropFirst().dropLast())
        var items: [String] = []
        var current = ""
        var inQuote = false
        var quoteChar: Character = "\""
        var escaped = false

        for ch in inner {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" && inQuote && quoteChar == "\"" {
                current.append(ch)
                escaped = true
                continue
            }
            if (ch == "\"" || ch == "'") && (!inQuote || ch == quoteChar) {
                inQuote.toggle()
                quoteChar = ch
                current.append(ch)
                continue
            }
            if ch == "," && !inQuote {
                let item = unquote(current)
                if !item.isEmpty { items.append(item) }
                current = ""
            } else {
                current.append(ch)
            }
        }
        let tail = unquote(current)
        if !tail.isEmpty { items.append(tail) }
        return items
    }

    private static func parseInlineTable(_ value: String) -> [String: String] {
        let inner = String(value.dropFirst().dropLast())
        var result: [String: String] = [:]
        var current = ""
        var inQuote = false
        var escaped = false
        var parts: [String] = []

        for ch in inner {
            if escaped { current.append(ch); escaped = false; continue }
            if ch == "\\" && inQuote { current.append(ch); escaped = true; continue }
            if ch == "\"" { inQuote.toggle(); current.append(ch); continue }
            if ch == "," && !inQuote {
                parts.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { parts.append(current) }

        for part in parts {
            guard let eq = findAssignmentEquals(part) else { continue }
            let k = unquote(String(part[..<eq])).lowercased()
            let v = unquote(String(part[part.index(after: eq)...]))
            result[k] = v
        }
        return result
    }

    private static func parseRootSpec(_ spec: String, home: String) -> FolderRoot? {
        // Support "~/source:3" or bare "~/source" (default depth 3).
        if let lastColon = spec.lastIndex(of: ":") {
            let after = String(spec[spec.index(after: lastColon)...])
            if let depth = Int(after), depth >= 0 {
                let pathPart = String(spec[..<lastColon])
                return FolderRoot(path: expandPath(pathPart, home: home), maxDepth: depth)
            }
        }
        return FolderRoot(path: expandPath(spec, home: home), maxDepth: 3)
    }
}
