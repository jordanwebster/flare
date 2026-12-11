import Darwin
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
            for (name, isDir) in listImmediateEntries(at: dir) {
                let full = dir == "/" ? "/\(name)" : "\(dir)/\(name)"
                if name.hasSuffix(".app") {
                    addApp(at: URL(fileURLWithPath: full))
                } else if isDir && !name.hasPrefix(".") {
                    for (sub, _) in listImmediateEntries(at: full) where sub.hasSuffix(".app") {
                        addApp(at: URL(fileURLWithPath: "\(full)/\(sub)"))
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
    /// Uses POSIX opendir/readdir + d_type (zero getxattr/listxattr overhead).
    public static func scanDirectories(
        config: FlareConfig,
        zoxidePaths: [String] = [],
        home: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> [SearchItem] {
        var seen = Set<String>()
        var items: [SearchItem] = []

        func addDir(_ rawPath: String, pinned: Bool, verifiedDir: Bool = false) {
            let path = rawPath == "/" ? "/" : (rawPath.hasSuffix("/") ? String(rawPath.dropLast()) : rawPath)
            guard !seen.contains(path) else { return }
            if !verifiedDir {
                var st = stat()
                guard stat(path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return }
            }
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

        // 2. Bounded BFS walk over configured roots using fast POSIX readdir.
        for root in config.folderRoots {
            var st = stat()
            guard stat(root.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { continue }
            addDir(root.path, pinned: false, verifiedDir: true)

            guard root.maxDepth > 0 else { continue }
            var queue: [(path: String, depth: Int)] = [(root.path, 0)]
            var qIdx = 0

            while qIdx < queue.count {
                let current = queue[qIdx]
                qIdx += 1
                if current.depth >= root.maxDepth { continue }

                for childName in listImmediateSubdirectories(at: current.path) {
                    if childName.hasPrefix(".") { continue }
                    if config.ignoreNames.contains(childName) { continue }
                    if isPackageBundleName(childName) { continue }

                    let childPath = current.path == "/" ? "/\(childName)" : "\(current.path)/\(childName)"
                    if config.ignorePaths.contains(where: { childPath == $0 || childPath.hasPrefix($0 + "/") }) {
                        continue
                    }

                    addDir(childPath, pinned: false, verifiedDir: true)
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

    /// Fast POSIX directory listing returning ONLY real non-symlink subdirectories using d_type.
    private static func listImmediateSubdirectories(at dirPath: String) -> [String] {
        guard let dir = opendir(dirPath) else { return [] }
        defer { closedir(dir) }

        var subdirs: [String] = []
        while let entry = readdir(dir) {
            let dType = Int32(entry.pointee.d_type)
            // Fast path: skip non-directories and symlinks with zero extra syscalls.
            if dType != DT_DIR && dType != DT_UNKNOWN { continue }

            let name: String = withUnsafePointer(to: &entry.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXNAMLEN) + 1) { cStr in
                    String(cString: cStr)
                }
            }
            if name == "." || name == ".." { continue }

            if dType == DT_UNKNOWN {
                let full = dirPath == "/" ? "/\(name)" : "\(dirPath)/\(name)"
                var st = stat()
                guard lstat(full, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { continue }
            }
            subdirs.append(name)
        }
        return subdirs
    }

    private static func listImmediateEntries(at dirPath: String) -> [(name: String, isDir: Bool)] {
        guard let dir = opendir(dirPath) else { return [] }
        defer { closedir(dir) }

        var entries: [(String, Bool)] = []
        while let entry = readdir(dir) {
            let name: String = withUnsafePointer(to: &entry.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXNAMLEN) + 1) { cStr in
                    String(cString: cStr)
                }
            }
            if name == "." || name == ".." { continue }
            let dType = Int32(entry.pointee.d_type)
            var isDir = (dType == DT_DIR)
            if dType == DT_UNKNOWN || dType == DT_LNK {
                let full = dirPath == "/" ? "/\(name)" : "\(dirPath)/\(name)"
                var st = stat()
                isDir = (stat(full, &st) == 0) && ((st.st_mode & S_IFMT) == S_IFDIR)
            }
            entries.append((name, isDir))
        }
        return entries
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
