import Foundation

public struct SearchContext: Sendable {
    public let runningBundleIDs: Set<String>
    public let isDarkMode: Bool
    public let now: Date
    public let home: String
    public let zoxideBoostEnabled: Bool

    public init(
        runningBundleIDs: Set<String> = [],
        isDarkMode: Bool = true,
        now: Date = Date(),
        home: String = FileManager.default.homeDirectoryForCurrentUser.path,
        zoxideBoostEnabled: Bool = true
    ) {
        self.runningBundleIDs = runningBundleIDs
        self.isDarkMode = isDarkMode
        self.now = now
        self.home = home
        self.zoxideBoostEnabled = zoxideBoostEnabled
    }
}

public enum SearchEngine {
    /// Runs root search across indexed items (Apps, Directories, System Settings, Actions),
    /// or switches seamlessly to live filesystem completion when `query` starts with `/` or `~/`.
    public static func search(
        query rawQuery: String,
        items: [SearchItem],
        frecency: FrecencyStore,
        context: SearchContext = SearchContext(),
        limit: Int = 30
    ) -> [SearchResult] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        // Live path mode whenever query starts with "~/" or "/" or equals "~".
        if trimmed == "~" || trimmed.hasPrefix("~/") || trimmed.hasPrefix("/") {
            return livePathSearch(query: trimmed, home: context.home, limit: limit)
        }

        // Empty query: surface top frecency items + pinned defaults + running apps.
        if trimmed.isEmpty {
            return defaultResults(items: items, frecency: frecency, context: context, limit: limit)
        }

        let queryLower = trimmed.lowercased()
        let tokens = queryLower.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var scored: [SearchResult] = []
        scored.reserveCapacity(min(items.count, 64))

        for item in items {
            guard let (baseScore, matchedIndices) = scoreItem(
                item: item,
                queryLower: queryLower,
                tokens: tokens
            ) else {
                continue
            }

            var total = baseScore

            // Own GUI frecency (log-scaled so it breaks ties & floats favorites cleanly
            // without letting a weak substring beat an exact basename match).
            let rawFrecency = frecency.frecency(for: item.id, now: context.now)
            if rawFrecency > 0 {
                total += min(220.0, log2(1.0 + rawFrecency) * 40.0)
            }

            // Optional filtered, log-scaled zoxide boost for directories.
            let zBoost: Double
            if context.zoxideBoostEnabled, item.kind == .directory, let path = item.path {
                zBoost = frecency.zoxideBoost(forPath: path)
                total += zBoost
            } else {
                zBoost = 0.0
            }

            // Structural prominence by kind so pinned core folders (/Applications, ~/Documents),
            // apps, and Settings panes beat generic unvisited nested folders (like .../src/app).
            switch item.kind {
            case .directory:
                if item.isPinned {
                    total += 220.0
                } else if let path = item.path {
                    let abbrev = PathFormatting.abbreviateHome(path, home: context.home)
                    // Depth relative to ~ or / (e.g. "~/source/amux" -> 3 parts, "~/source/herdr/src/app" -> 5 parts).
                    let segments = abbrev.split(separator: "/").count
                    let extraDepth = max(0, segments - 2)
                    let isUnvisited = (rawFrecency == 0 && zBoost == 0)
                    let perLevelPenalty: Double = isUnvisited ? 38.0 : 10.0
                    total -= Double(extraDepth) * perLevelPenalty
                }
            case .app:
                total += 160.0
            case .settingsPane, .action:
                total += 120.0
            }

            let isRunning = item.bundleIdentifier.map { context.runningBundleIDs.contains($0) } ?? false
            if isRunning {
                total += 25.0
            }

            let badge = badgeFor(item: item, isDarkMode: context.isDarkMode)
            scored.append(SearchResult(
                item: item,
                score: total,
                matchedTitleIndices: matchedIndices,
                isRunning: isRunning,
                badgeText: badge
            ))
        }

        scored.sort { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.001 {
                return lhs.score > rhs.score
            }
            if lhs.item.title.count != rhs.item.title.count {
                return lhs.item.title.count < rhs.item.title.count
            }
            return lhs.item.titleLower < rhs.item.titleLower
        }

        if scored.count > limit {
            return Array(scored.prefix(limit))
        }
        return scored
    }

    // MARK: - Scoring

    private static func scoreItem(
        item: SearchItem,
        queryLower: String,
        tokens: [String]
    ) -> (Double, [Int])? {
        var bestScore: Double = -1.0
        var bestTitleIndices: [Int] = []

        // 1. Direct whole-query match against title (highest priority: "documents", "applications", "light mode", "ghostty").
        if let m = FuzzyMatcher.match(query: queryLower, target: item.title, targetLower: item.titleLower) {
            bestScore = m.score
            bestTitleIndices = m.indices
        }

        // 2. Keyword match (for System Settings panes & actions: "light mode" -> Appearance, "night shift" -> Displays).
        for kw in item.keywordsLower {
            if kw == queryLower {
                // Strong keyword match, intentionally below exact title match (1000)
                // so "light mode" ranks Light Mode (Action) #1 and Appearance (Settings) #2!
                let kwScore = 520.0
                if kwScore > bestScore {
                    bestScore = kwScore
                    bestTitleIndices = []
                }
            } else if kw.hasPrefix(queryLower) {
                let kwScore = 430.0 + (Double(queryLower.count) / Double(max(1, kw.count))) * 60.0
                if kwScore > bestScore {
                    bestScore = kwScore
                    bestTitleIndices = []
                }
            } else if let m = FuzzyMatcher.match(query: queryLower, target: kw, targetLower: kw) {
                let kwScore = min(400.0, m.score * 0.65)
                if kwScore > bestScore {
                    bestScore = kwScore
                    bestTitleIndices = []
                }
            }
        }

        // 3. Multi-token zoxide-style matching (e.g. "amux notes", "src amux", "wt brisk").
        if tokens.count > 1 {
            if let multi = scoreMultiToken(item: item, tokens: tokens) {
                if multi.score > bestScore {
                    bestScore = multi.score
                    bestTitleIndices = multi.indices
                }
            }
        } else if item.kind == .directory, let path = item.path {
            // Single-token path match (only if title didn't already strongly match).
            // Allows typing a parent+child fragment or abbreviated path segment.
            let abbrev = PathFormatting.abbreviateHome(path)
            if let m = FuzzyMatcher.match(query: queryLower, target: abbrev, targetLower: abbrev.lowercased()) {
                let pathScore = min(380.0, m.score * 0.52)
                if pathScore > bestScore {
                    bestScore = pathScore
                    bestTitleIndices = []
                }
            }
        }

        guard bestScore >= 0 else { return nil }
        return (bestScore, bestTitleIndices)
    }

    private static func scoreMultiToken(item: SearchItem, tokens: [String]) -> FuzzyMatch? {
        let searchPath = item.path.map { PathFormatting.abbreviateHome($0) } ?? ""
        let searchPathLower = searchPath.lowercased()
        let combinedKeywords = item.keywordsLower.joined(separator: " ")

        var total = 0.0
        var titleIndicesSet = Set<Int>()
        var lastPathPos: String.Index? = nil
        var inOrderMatches = 0

        for (idx, token) in tokens.enumerated() {
            let isLastToken = (idx == tokens.count - 1)
            var tokenBest = -1.0

            // Match token against title (heaviest weight, especially for final token!).
            if let tm = FuzzyMatcher.match(query: token, target: item.title, targetLower: item.titleLower) {
                let weight = isLastToken ? 1.0 : 0.75
                let s = tm.score * weight
                if s > tokenBest {
                    tokenBest = s
                    titleIndicesSet.formUnion(tm.indices)
                }
            }

            // Match token against path (for directories like "source amux" or "amux cr").
            if !searchPathLower.isEmpty {
                if let range = searchPathLower.range(of: token) {
                    var s = 260.0
                    if let prev = lastPathPos, range.lowerBound >= prev {
                        s += 45.0
                        inOrderMatches += 1
                    }
                    lastPathPos = range.upperBound
                    if s > tokenBest { tokenBest = s }
                } else if let pm = FuzzyMatcher.match(query: token, target: searchPath, targetLower: searchPathLower) {
                    let s = min(240.0, pm.score * 0.45)
                    if s > tokenBest { tokenBest = s }
                }
            }

            // Match token against keywords.
            if !combinedKeywords.isEmpty {
                for kw in item.keywordsLower {
                    if kw == token || kw.hasPrefix(token) {
                        let s = 240.0
                        if s > tokenBest { tokenBest = s }
                        break
                    } else if let km = FuzzyMatcher.match(query: token, target: kw, targetLower: kw) {
                        let s = min(200.0, km.score * 0.45)
                        if s > tokenBest { tokenBest = s }
                    }
                }
            }

            // All tokens must match!
            guard tokenBest >= 0 else { return nil }
            total += tokenBest
        }

        // Normalize average across tokens + reward ordered path matching.
        let avg = (total / Double(tokens.count)) + Double(inOrderMatches) * 20.0
        return FuzzyMatch(score: avg, indices: titleIndicesSet.sorted())
    }

    // MARK: - Default (Empty Query) Results

    private static func defaultResults(
        items: [SearchItem],
        frecency: FrecencyStore,
        context: SearchContext,
        limit: Int
    ) -> [SearchResult] {
        var scored: [SearchResult] = []
        for item in items {
            let f = frecency.frecency(for: item.id, now: context.now)
            let z = (context.zoxideBoostEnabled && item.kind == .directory && item.path != nil)
                ? frecency.zoxideBoost(forPath: item.path!)
                : 0.0
            let isRunning = item.bundleIdentifier.map { context.runningBundleIDs.contains($0) } ?? false

            // On empty query, show things you actually use + pinned core folders + running apps.
            guard f > 0 || z > 0 || item.isPinned || isRunning else { continue }

            var score = f * 50.0 + z * 2.0
            if item.isPinned { score += 40.0 }
            if isRunning { score += 25.0 }

            scored.append(SearchResult(
                item: item,
                score: score,
                matchedTitleIndices: [],
                isRunning: isRunning,
                badgeText: badgeFor(item: item, isDarkMode: context.isDarkMode)
            ))
        }

        scored.sort { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.001 { return lhs.score > rhs.score }
            return lhs.item.titleLower < rhs.item.titleLower
        }
        return Array(scored.prefix(min(limit, 12)))
    }

    // MARK: - Live Filesystem Path Completion

    public static func livePathSearch(
        query: String,
        home: String = FileManager.default.homeDirectoryForCurrentUser.path,
        limit: Int = 30
    ) -> [SearchResult] {
        let expanded: String
        if query == "~" {
            expanded = home + "/"
        } else if query.hasPrefix("~/") {
            expanded = home + String(query.dropFirst())
        } else {
            expanded = query
        }

        let parentDir: String
        let filter: String
        if expanded.hasSuffix("/") {
            parentDir = expanded == "/" ? "/" : String(expanded.dropLast())
            filter = ""
        } else {
            let url = URL(fileURLWithPath: expanded)
            parentDir = url.deletingLastPathComponent().path
            filter = url.lastPathComponent
        }

        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: parentDir) else {
            return []
        }

        let showHidden = filter.hasPrefix(".")
        var results: [SearchResult] = []

        // Include the parent directory itself as #1 when user typed a trailing slash (so Enter opens it!).
        if filter.isEmpty {
            let parentURL = URL(fileURLWithPath: parentDir)
            let parentTitle = parentDir == home ? "~" : (parentDir == "/" ? "/" : parentURL.lastPathComponent)
            let item = SearchItem(
                id: "dir:\(parentDir)",
                kind: .directory,
                title: parentTitle,
                subtitle: PathFormatting.abbreviateHome(parentDir, home: home),
                path: parentDir
            )
            results.append(SearchResult(item: item, score: 2000.0, badgeText: "Current"))
        }

        for name in names {
            if name.hasPrefix(".") && !showHidden { continue }
            let fullPath = parentDir == "/" ? "/\(name)" : "\(parentDir)/\(name)"
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: fullPath, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            // Skip .app bundles in path mode unless user is browsing /Applications (actually .app is useful as a folder? Skip .app as dir since apps are indexed separately, except if explicitly matching).
            if name.hasSuffix(".app") { continue }

            let matchScore: Double
            let indices: [Int]
            if filter.isEmpty {
                matchScore = 100.0
                indices = []
            } else if let m = FuzzyMatcher.match(query: filter, target: name) {
                matchScore = m.score
                indices = m.indices
            } else {
                continue
            }

            let item = SearchItem(
                id: "dir:\(fullPath)",
                kind: .directory,
                title: name,
                subtitle: PathFormatting.abbreviateHome(fullPath, home: home),
                path: fullPath
            )
            results.append(SearchResult(item: item, score: matchScore, matchedTitleIndices: indices))
        }

        results.sort { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.001 { return lhs.score > rhs.score }
            return lhs.item.titleLower < rhs.item.titleLower
        }
        return Array(results.prefix(limit))
    }

    private static func badgeFor(item: SearchItem, isDarkMode: Bool) -> String? {
        switch item.systemAction {
        case .setDarkMode:
            return isDarkMode ? "Active" : nil
        case .setLightMode:
            return !isDarkMode ? "Active" : nil
        default:
            return nil
        }
    }
}
