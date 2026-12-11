import AppKit
import FlareCore
import Foundation

@MainActor
public final class ActionExecutor {
    public init() {}

    public func isDarkModeActive() -> Bool {
        let appearance = NSApp.effectiveAppearance
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    public func executePrimary(item: SearchItem, config: FlareConfig) {
        switch item.kind {
        case .app:
            guard let path = item.path else { return }
            openOrActivateApp(atPath: path, bundleID: item.bundleIdentifier)

        case .directory:
            guard let path = item.path else { return }
            NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))

        case .settingsPane:
            guard let urlStr = item.settingsURL, let url = URL(string: urlStr) else { return }
            NSWorkspace.shared.open(url)

        case .action:
            guard let action = item.systemAction else { return }
            executeSystemAction(action)
        }
    }

    /// Cmd+Enter: Directory -> new Ghostty tab (plus `zoxide add`), App -> Reveal in Finder.
    public func executeSecondary(item: SearchItem, config: FlareConfig) {
        switch item.kind {
        case .directory:
            guard let path = item.path else { return }
            openDirectoryInTerminal(path: path, terminal: config.terminal)
            if config.zoxideBoost {
                recordInZoxide(path: path)
            }

        case .app:
            guard let path = item.path else { return }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])

        case .settingsPane, .action:
            executePrimary(item: item, config: config)
        }
    }

    /// Opt+Enter: Open directory in configured editor.
    public func executeEditor(item: SearchItem, config: FlareConfig) {
        guard item.kind == .directory, let path = item.path else { return }
        if config.editor.lowercased() == "nvim" || config.editor.lowercased() == "neovim" {
            openDirectoryInGhostty(path: path, command: "nvim .")
        } else if let appURL = resolveAppURL(named: config.editor, indexedApps: []) {
            let openConfig = NSWorkspace.OpenConfiguration()
            openConfig.activates = true
            NSWorkspace.shared.open([URL(fileURLWithPath: path)], withApplicationAt: appURL, configuration: openConfig)
        } else {
            runDetached("/usr/bin/open", arguments: ["-a", config.editor, path])
        }
    }

    public func copyPath(item: SearchItem) {
        let value = item.path ?? item.settingsURL ?? item.title
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
    }

    public func quitApp(item: SearchItem) {
        guard item.kind == .app else { return }
        if let bid = item.bundleIdentifier,
           let running = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first {
            running.terminate()
        }
    }

    /// Hyper-key app toggle: if target app is frontmost and `toggle == true`, hide it;
    /// otherwise unhide/activate or launch it.
    public func toggleApp(named nameOrBundleID: String, toggle: Bool, indexedApps: [SearchItem]) {
        let target = findAppTarget(named: nameOrBundleID, indexedApps: indexedApps)

        // Check currently running instances first.
        let running: NSRunningApplication? = {
            if let bid = target.bundleID,
               let match = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first {
                return match
            }
            let needle = nameOrBundleID.lowercased()
            return NSWorkspace.shared.runningApplications.first { app in
                (app.localizedName?.lowercased() == needle)
                    || (app.bundleIdentifier?.lowercased() == needle)
            }
        }()

        if let running {
            if toggle,
               let front = NSWorkspace.shared.frontmostApplication,
               front.processIdentifier == running.processIdentifier {
                running.hide()
                return
            }

            if running.isHidden {
                running.unhide()
            }

            // Using openApplication when we know the URL also cleanly reopens a window
            // if the app was running with zero open windows (e.g. Chrome/Ghostty).
            if let url = target.url ?? running.bundleURL {
                let openConfig = NSWorkspace.OpenConfiguration()
                openConfig.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: openConfig) { _, _ in }
            } else {
                running.activate()
            }
            return
        }

        // App is not running yet -> launch it.
        if let url = target.url {
            let openConfig = NSWorkspace.OpenConfiguration()
            openConfig.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: openConfig) { _, _ in }
        } else {
            runDetached("/usr/bin/open", arguments: ["-a", nameOrBundleID])
        }
    }

    // MARK: - Private Helpers

    private func openOrActivateApp(atPath path: String, bundleID: String?) {
        let url = URL(fileURLWithPath: path)
        if let bid = bundleID,
           let running = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first,
           running.isHidden {
            running.unhide()
        }
        let openConfig = NSWorkspace.OpenConfiguration()
        openConfig.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: openConfig) { _, _ in }
    }

    private func openDirectoryInTerminal(path: String, terminal: String) {
        if terminal.lowercased() == "ghostty" {
            openDirectoryInGhostty(path: path, command: nil)
        } else {
            runDetached("/usr/bin/open", arguments: ["-a", terminal, path])
        }
    }

    /// Uses Ghostty 1.4+'s native AppleScript dictionary (Ghostty.sdef) to open
    /// a real new tab in the front window (or a new window if none exists) at `path`.
    private func openDirectoryInGhostty(path: String, command: String?) {
        let script: String
        if let command {
            script = """
            on run argv
              set targetDir to item 1 of argv
              set targetCmd to item 2 of argv
              tell application "Ghostty"
                activate
                set cfg to new surface configuration
                set initial working directory of cfg to targetDir
                set command of cfg to targetCmd
                if (count of windows) > 0 then
                  new tab in front window with configuration cfg
                else
                  new window with configuration cfg
                end if
              end tell
            end run
            """
            runDetached("/usr/bin/osascript", arguments: ["-e", script, "--", path, command])
        } else {
            script = """
            on run argv
              set targetDir to item 1 of argv
              tell application "Ghostty"
                activate
                set cfg to new surface configuration
                set initial working directory of cfg to targetDir
                if (count of windows) > 0 then
                  new tab in front window with configuration cfg
                else
                  new window with configuration cfg
                end if
              end tell
            end run
            """
            runDetached("/usr/bin/osascript", arguments: ["-e", script, "--", path])
        }
    }

    private func executeSystemAction(_ action: SystemActionKind) {
        let expr: String
        switch action {
        case .setLightMode:
            expr = "tell application \"System Events\" to tell appearance preferences to set dark mode to false"
        case .setDarkMode:
            expr = "tell application \"System Events\" to tell appearance preferences to set dark mode to true"
        case .toggleAppearance:
            expr = "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
        }
        runDetached("/usr/bin/osascript", arguments: ["-e", expr])
    }

    private func recordInZoxide(path: String) {
        let zoxideBin = "/opt/homebrew/bin/zoxide"
        guard FileManager.default.isExecutableFile(atPath: zoxideBin) else { return }
        runDetached(zoxideBin, arguments: ["add", path])
    }

    private func findAppTarget(named nameOrBundleID: String, indexedApps: [SearchItem]) -> (url: URL?, bundleID: String?) {
        let needle = nameOrBundleID.lowercased()
        let stripped = needle.hasSuffix(".app") ? String(needle.dropLast(4)) : needle

        // 1. Direct path
        if nameOrBundleID.hasPrefix("/"), FileManager.default.fileExists(atPath: nameOrBundleID) {
            let url = URL(fileURLWithPath: nameOrBundleID)
            let bid = Bundle(url: url)?.bundleIdentifier
            return (url, bid)
        }

        // 2. Indexed apps match (title, bundle ID, or filename)
        if let matched = indexedApps.first(where: { item in
            item.titleLower == stripped
                || item.bundleIdentifier?.lowercased() == needle
                || (item.path.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent.lowercased() == stripped } ?? false)
        }) {
            return (matched.path.map { URL(fileURLWithPath: $0) }, matched.bundleIdentifier)
        }

        // 3. Fallback standard filesystem check
        if let url = resolveAppURL(named: nameOrBundleID, indexedApps: indexedApps) {
            return (url, Bundle(url: url)?.bundleIdentifier)
        }
        return (nil, nil)
    }

    private func resolveAppURL(named name: String, indexedApps: [SearchItem]) -> URL? {
        if let app = indexedApps.first(where: { $0.titleLower == name.lowercased() }), let p = app.path {
            return URL(fileURLWithPath: p)
        }
        let appName = name.hasSuffix(".app") ? name : "\(name).app"
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/Applications/\(appName)",
            "/System/Applications/\(appName)",
            "/System/Applications/Utilities/\(appName)",
            "\(home)/Applications/\(appName)",
        ]
        for candidate in candidates where FileManager.default.fileExists(atPath: candidate) {
            return URL(fileURLWithPath: candidate)
        }
        return nil
    }

    private func runDetached(_ executable: String, arguments: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
    }
}
