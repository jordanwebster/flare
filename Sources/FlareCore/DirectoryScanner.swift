import Foundation

public enum DirectoryScanner {
    /// Scans standard macOS application folders without touching Spotlight / mds.
    public static func scanApplications(
        home: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> [SearchItem] {
        let searchDirs = [
            "/Applications",
            "/System/Applications",
            "/System/Applications/Utilities",
            "\(home)/Applications",
        ]

        let fm = FileManager.default
        var seenPaths = Set<String>()
        var items: [SearchItem] = []

        func addApp(at url: URL) {
            let path = url.standardizedFileURL.path
            guard seenPaths.insert(path).inserted else { return }

            let infoPlistURL = url.appendingPathComponent("Contents/Info.plist")
            var bundleID: String? = nil
            var displayName: String? = nil
            if let dict = NSDictionary(contentsOf: infoPlistURL) as? [String: Any] {
                bundleID = dict["CFBundleIdentifier"] as? String
                displayName = (dict["CFBundleDisplayName"] as? String)
                    ?? (dict["CFBundleName"] as? String)
            }

            let fileBase = url.deletingPathExtension().lastPathComponent
            let title = (displayName?.isEmpty == false ? displayName! : fileBase)

            var keywords: [String] = []
            if fileBase.lowercased() != title.lowercased() {
                keywords.append(fileBase)
            }
            if let bid = bundleID {
                keywords.append(bid)
            }

            items.append(SearchItem(
                id: "app:\(path)",
                kind: .app,
                title: title,
                subtitle: PathFormatting.abbreviateHome(path, home: home),
                path: path,
                bundleIdentifier: bundleID,
                keywords: keywords
            ))
        }

        for dir in searchDirs {
            guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for name in entries {
                let full = dir == "/" ? "/\(name)" : "\(dir)/\(name)"
                let url = URL(fileURLWithPath: full)
                if name.hasSuffix(".app") {
                    addApp(at: url)
                } else if !name.hasPrefix(".") {
                    // Check one subfolder level (e.g. /Applications/Utilities, Chrome Apps.localized).
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue,
                       let subEntries = try? fm.contentsOfDirectory(atPath: full) {
                        for sub in subEntries where sub.hasSuffix(".app") {
                            addApp(at: URL(fileURLWithPath: "\(full)/\(sub)"))
                        }
                    }
                }
            }
        }

        // Always include Finder (lives in CoreServices, not /Applications).
        let finderPath = "/System/Library/CoreServices/Finder.app"
        if fm.fileExists(atPath: finderPath) {
            addApp(at: URL(fileURLWithPath: finderPath))
        }

        return items
    }

    /// Scans pinned folders, configured folder roots (bounded depth, skipping build/cache junk),
    /// and merges any filtered paths from zoxide that exist on disk.
    public static func scanDirectories(
        config: FlareConfig,
        zoxidePaths: [String] = [],
        home: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> [SearchItem] {
        let fm = FileManager.default
        var seen = Set<String>()
        var items: [SearchItem] = []

        func addDir(_ rawPath: String, pinned: Bool) {
            let path = rawPath == "/" ? "/" : (rawPath.hasSuffix("/") ? String(rawPath.dropLast()) : rawPath)
            guard !seen.contains(path) else { return }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return }
            seen.insert(path)

            let title: String
            if path == home {
                title = "Home"
            } else if path == "/" {
                title = "/"
            } else {
                title = URL(fileURLWithPath: path).lastPathComponent
            }

            var keywords: [String] = []
            if path == home {
                keywords = ["~", "home", URL(fileURLWithPath: home).lastPathComponent]
            } else if path == "/Applications" {
                keywords = ["apps", "applications folder"]
            }

            items.append(SearchItem(
                id: "dir:\(path)",
                kind: .directory,
                title: title,
                subtitle: PathFormatting.abbreviateHome(path, home: home),
                path: path,
                keywords: keywords,
                isPinned: pinned
            ))
        }

        // 1. Pinned core folders first (ensures ~/Documents, /Applications, ~/Downloads, etc. are marked pinned).
        for pinned in config.pinnedFolders {
            addDir(pinned, pinned: true)
        }

        // 2. Bounded BFS walk over configured roots.
        for root in config.folderRoots {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: root.path, isDirectory: &isDir), isDir.boolValue else { continue }
            addDir(root.path, pinned: false)

            guard root.maxDepth > 0 else { continue }
            var queue: [(path: String, depth: Int)] = [(root.path, 0)]
            var qIdx = 0

            while qIdx < queue.count {
                let current = queue[qIdx]
                qIdx += 1
                if current.depth >= root.maxDepth { continue }

                guard let children = try? fm.contentsOfDirectory(atPath: current.path) else { continue }
                for name in children {
                    // Skip hidden dirs (explicit hidden roots like ~/.wt/trees are entered directly above)
                    // and skip bundles (.app, .xcodeproj, .xcworkspace, .framework, .bundle, .photoslibrary).
                    if name.hasPrefix(".") { continue }
                    if config.ignoreNames.contains(name) { continue }
                    if isPackageBundleName(name) { continue }

                    let childPath = current.path == "/" ? "/\(name)" : "\(current.path)/\(name)"
                    if config.ignorePaths.contains(where: { childPath == $0 || childPath.hasPrefix($0 + "/") }) {
                        continue
                    }

                    // Avoid following symlinks during walk to prevent cycles or duplicate indexing.
                    guard let attrs = try? fm.attributesOfItem(atPath: childPath),
                          let type = attrs[.type] as? FileAttributeType,
                          type == .typeDirectory else {
                        continue
                    }

                    addDir(childPath, pinned: false)
                    if current.depth + 1 < root.maxDepth {
                        queue.append((childPath, current.depth + 1))
                    }
                }
            }
        }

        // 3. Include filtered paths known to zoxide (even if deeper than root.maxDepth).
        for zPath in zoxidePaths {
            if FrecencyStore.shouldIgnore(path: zPath, ignoreNames: config.ignoreNames, ignorePaths: config.ignorePaths) {
                continue
            }
            addDir(zPath, pinned: false)
        }

        return items
    }

    private static func isPackageBundleName(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasSuffix(".app")
            || lower.hasSuffix(".xcodeproj")
            || lower.hasSuffix(".xcworkspace")
            || lower.hasSuffix(".framework")
            || lower.hasSuffix(".bundle")
            || lower.hasSuffix(".plugin")
            || lower.hasSuffix(".kext")
            || lower.hasSuffix(".appex")
            || lower.hasSuffix(".photoslibrary")
            || lower.hasSuffix(".localized")
    }
}
